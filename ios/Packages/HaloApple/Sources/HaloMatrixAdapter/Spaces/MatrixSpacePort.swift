import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `SpacePort` over the SDK's `SpaceService` and `GET /_matrix/client/v1/rooms/{roomId}/hierarchy` via `ClientServerAPI`.
public final class MatrixSpacePort: SpacePort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public init(session: MatrixSessionPort) {
        self.session = session
        self.api = ClientServerAPI()
    }

    init(session: MatrixSessionPort, fetch: @escaping ClientServerAPI.Fetch) {
        self.session = session
        self.api = ClientServerAPI(fetch: fetch)
    }

    public func spaces() async throws(HaloError) -> [SpaceSummary] {
        let client = try await session.signedInClient()
        let service = await client.spaceService()
        let topLevel = await service.topLevelJoinedSpaces()
        let filters = await service.spaceFilters()
        let editable = await service.editableSpaces()

        let topLevelIDs = Set(topLevel.map(\.roomId))
        let editableIDs = Set(editable.map(\.roomId))
        let allRooms = client.rooms()
        let knownSpaceIDs = Set(allRooms.filter { $0.isSpace() }.map { $0.id() })

        var byID: [RoomID: SpaceSummary] = [:]

        for filter in filters {
            let spaceRoom = filter.spaceRoom
            guard let id = try? RoomID(spaceRoom.roomId) else { continue }
            var childRoomIDs: Set<RoomID> = []
            var subSpaceIDs: Set<RoomID> = []
            for rawDescendant in filter.descendants {
                guard let childID = try? RoomID(rawDescendant) else { continue }
                if knownSpaceIDs.contains(rawDescendant) {
                    subSpaceIDs.insert(childID)
                } else {
                    childRoomIDs.insert(childID)
                }
            }
            byID[id] = SpaceSummary(
                id: id,
                name: spaceRoom.displayName,
                topic: spaceRoom.topic,
                avatar: MatrixRoomListPort.avatar(spaceRoom.avatarUrl),
                canonicalAlias: spaceRoom.canonicalAlias,
                membership: Self.membership(spaceRoom.state ?? .joined),
                memberCount: Int(spaceRoom.numJoinedMembers),
                childRoomIDs: childRoomIDs,
                subSpaceIDs: subSpaceIDs,
                isTopLevel: topLevelIDs.contains(spaceRoom.roomId) || filter.level == 0,
                canManageChildren: editableIDs.contains(spaceRoom.roomId)
            )
        }

        for spaceRoom in topLevel {
            guard let id = try? RoomID(spaceRoom.roomId), byID[id] == nil else { continue }
            byID[id] = SpaceSummary(
                id: id,
                name: spaceRoom.displayName,
                topic: spaceRoom.topic,
                avatar: MatrixRoomListPort.avatar(spaceRoom.avatarUrl),
                canonicalAlias: spaceRoom.canonicalAlias,
                membership: Self.membership(spaceRoom.state ?? .joined),
                memberCount: Int(spaceRoom.numJoinedMembers),
                isTopLevel: true,
                canManageChildren: editableIDs.contains(spaceRoom.roomId)
            )
        }

        // Include joined spaces not yet indexed by SpaceService filters and all pending space invites.
        for room in allRooms where room.isSpace() {
            let roomMembership = room.membership()
            guard roomMembership == .joined || roomMembership == .invited,
                  let id = try? RoomID(room.id()) else { continue }
            if roomMembership == .joined, byID[id] != nil { continue }
            let info = try? await room.roomInfo()  // best-effort: fallback to basic display name if roomInfo unavailable
            let inviter: String?
            if roomMembership == .invited {
                let member = try? await room.inviter()  // best-effort: inviter label is optional display context
                inviter = member?.displayName ?? member?.userId
            } else {
                inviter = nil
            }
            byID[id] = SpaceSummary(
                id: id,
                name: info?.displayName ?? room.id(),
                topic: info?.topic,
                avatar: MatrixRoomListPort.avatar(info?.avatarUrl),
                canonicalAlias: info?.canonicalAlias,
                membership: Self.membership(roomMembership),
                memberCount: Int(info?.joinedMembersCount ?? 0),
                isTopLevel: roomMembership == .joined ? topLevelIDs.contains(room.id()) : false,
                canManageChildren: editableIDs.contains(room.id()),
                inviter: inviter
            )
        }

        return Array(byID.values).sorted { lhs, rhs in
            let order = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            return order == .orderedSame ? lhs.id.rawValue < rhs.id.rawValue : order == .orderedAscending
        }
    }

    public func hierarchy(
        spaceID: RoomID,
        from nextBatch: String?,
        limit: Int,
        suggestedOnly: Bool
    ) async throws(HaloError) -> SpaceHierarchyPage {
        let client = try await session.signedInClient()
        var query = [
            URLQueryItem(name: "limit", value: String(max(1, limit))),
            URLQueryItem(name: "max_depth", value: "1"),
        ]
        if let nextBatch, !nextBatch.isEmpty {
            query.append(URLQueryItem(name: "from", value: nextBatch))
        }
        if suggestedOnly {
            query.append(URLQueryItem(name: "suggested_only", value: "true"))
        }
        let path = "rooms/\(ClientServerAPI.escape(spaceID.rawValue))/hierarchy"
        let response = try await api.send(.get, .init(client), path, query: query, version: "v1")
        guard response.status == 200 else {
            throw ClientServerAPI.error(status: response.status, code: "SPACE_HIERARCHY_HTTP")
        }
        var memberships: [RoomID: SpaceMembership] = [:]
        for room in client.rooms() {
            guard let id = try? RoomID(room.id()) else { continue }
            memberships[id] = Self.membership(room.membership())
        }
        return try Self.parseHierarchy(spaceID: spaceID, data: response.data, memberships: memberships)
    }

    public func acceptInvite(to spaceID: RoomID) async throws(HaloError) {
        let room = try await session.room(spaceID)
        do { try await room.join() } catch { throw ErrorMapper.map(error) }
    }

    public func declineInvite(to spaceID: RoomID) async throws(HaloError) {
        let room = try await session.room(spaceID)
        do { try await room.leave() } catch { throw ErrorMapper.map(error) }
    }

    public func leaveSpace(_ spaceID: RoomID) async throws(HaloError) {
        let room = try await session.room(spaceID)
        do { try await room.leave() } catch { throw ErrorMapper.map(error) }
    }

    // MARK: Parsing

    static func parseHierarchy(
        spaceID: RoomID,
        data: Data,
        memberships: [RoomID: SpaceMembership]
    ) throws(HaloError) -> SpaceHierarchyPage {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawRooms = json["rooms"] as? [[String: Any]] else {
            throw .internal(code: "SPACE_HIERARCHY_JSON")
        }

        struct ChildEdge {
            let suggested: Bool
            let order: String?
            let via: [String]
        }

        var edges: [String: ChildEdge] = [:]
        if let root = rawRooms.first(where: { ($0["room_id"] as? String) == spaceID.rawValue }),
           let childrenState = root["children_state"] as? [[String: Any]] {
            for event in childrenState where (event["type"] as? String) == "m.space.child" {
                guard let stateKey = event["state_key"] as? String,
                      let content = event["content"] as? [String: Any] else { continue }
                let via = content["via"] as? [String] ?? []
                guard !via.isEmpty else { continue }
                edges[stateKey] = ChildEdge(
                    suggested: (content["suggested"] as? Bool) ?? false,
                    order: content["order"] as? String,
                    via: via
                )
            }
        }

        var items: [SpaceHierarchyItem] = []
        for entry in rawRooms {
            guard let rawID = entry["room_id"] as? String,
                  rawID != spaceID.rawValue,
                  let id = try? RoomID(rawID) else { continue }
            let edge = edges[rawID]
            let name = (entry["name"] as? String) ?? (entry["canonical_alias"] as? String) ?? rawID
            let roomType = entry["room_type"] as? String
            let childrenCount = (entry["children_state"] as? [[String: Any]])?.count ?? 0
            items.append(SpaceHierarchyItem(
                id: id,
                name: name,
                topic: entry["topic"] as? String,
                avatar: MatrixRoomListPort.avatar(entry["avatar_url"] as? String),
                canonicalAlias: entry["canonical_alias"] as? String,
                isSpace: roomType == "m.space",
                isSuggested: edge?.suggested ?? false,
                membership: memberships[id] ?? .unknown,
                memberCount: entry["num_joined_members"] as? Int ?? 0,
                joinRule: Self.joinRule(entry["join_rule"] as? String),
                via: edge?.via ?? [],
                childrenCount: childrenCount,
                order: edge?.order
            ))
        }

        let nextBatch = json["next_batch"] as? String
        return SpaceHierarchyPage(
            spaceID: spaceID,
            items: SpacePolicy.sortHierarchyItems(items),
            nextBatch: nextBatch
        )
    }

    static func membership(_ value: MatrixRustSDK.Membership) -> SpaceMembership {
        switch value {
        case .joined: .joined
        case .invited: .invited
        case .knocked: .knocked
        case .left: .left
        case .banned: .banned
        }
    }

    static func joinRule(_ raw: String?) -> SpaceJoinRule {
        switch raw {
        case "public": .public
        case "knock": .knock
        case "invite": .invite
        case "restricted": .restricted
        case "knock_restricted": .knockRestricted
        case "private": .private
        default: .unknown
        }
    }
}
