import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

public final class MatrixChatCreationPort: ChatCreationPort {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func searchUsers(_ term: String, limit: Int) async throws(HaloError) -> [UserSummary] {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let client = try await session.signedInClient()
        let own = try await session.ownUserID()
        do {
            let found = try await client.searchUsers(searchTerm: trimmed, limit: UInt64(limit))
            return found.results.compactMap { profile in
                guard profile.userId != own, let id = try? UserID(profile.userId) else { return nil }
                return UserSummary(id: id, displayName: profile.displayName, avatar: MatrixRoomListPort.avatar(profile.avatarUrl))
            }
        } catch { throw ErrorMapper.map(error) }
    }

    public func recentPeople(limit: Int) async throws(HaloError) -> [UserSummary] {
        let client = try await session.signedInClient()
        let own = try await session.ownUserID()
        var found: [(person: UserSummary, active: Date)] = []
        for room in client.rooms() where room.membership() == .joined {
            guard let info = try? await room.roomInfo(), info.isDirect, info.successorRoom == nil else { continue }  // best-effort: a chat that can't be read is left out
            // A direct chat with more than one other person names a group, not somebody to write to.
            let others = await Self.others(in: room, heroes: info.heroes, own: own)
            guard others.count == 1, let person = others.first else { continue }
            let active = MatrixRoomListPort.latestEvent(await room.latestEvent())?.timestamp ?? .distantPast
            found.append((person, active))
        }
        var seen: Set<UserID> = []
        return Array(found.sorted { $0.active > $1.active }.map(\.person).filter { seen.insert($0.id).inserted }.prefix(limit))
    }

    /// Who else is in the chat or invited to it. The room summary's heroes stay empty under classic sync (like its member
    /// count), so the members this device already knows are the fallback.
    private static func others(in room: Room, heroes: [RoomHero], own: String) async -> [UserSummary] {
        func summary(_ id: String, _ name: String?, _ avatar: String?) -> UserSummary? {
            guard id != own, let id = try? UserID(id) else { return nil }  // best-effort: a malformed ID can't be written to
            return UserSummary(id: id, displayName: name, avatar: MatrixRoomListPort.avatar(avatar))
        }
        let named = heroes.compactMap { summary($0.userId, $0.displayName, $0.avatarUrl) }
        if !named.isEmpty { return named }
        guard let members = try? await room.membersNoSync() else { return [] }  // best-effort: the chat is left out of the list
        var found: [UserSummary] = []
        while let chunk = members.nextChunk(chunkSize: 100) {
            for member in chunk where member.membership == .join || member.membership == .invite {
                if let person = summary(member.userId, member.displayName, member.avatarUrl) { found.append(person) }
            }
            if found.count > 1 { break }
        }
        return found
    }

    public func startDirectChat(with user: UserID) async throws(HaloError) -> RoomID {
        let client = try await session.signedInClient()
        do {
            if let existing = try client.getDmRoom(userId: user.rawValue) { return try RoomID(existing.id()) }
            let id = try await client.createRoom(request: CreateRoomParameters(name: nil, isEncrypted: true, isDirect: true, visibility: .private, preset: .trustedPrivateChat, invite: [user.rawValue]))
            return try RoomID(id)
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }

    /// Account data key storing the user's private encrypted Saved Messages room.
    public static let savedRoomAccountDataType = "one.mbm.halo.saved_room"

    public func createRoom(name: String, invite: [UserID]) async throws(HaloError) -> RoomID {
        try await createRoom(RoomCreationOptions(name: name, invite: invite))
    }

    public func createRoom(_ options: RoomCreationOptions) async throws(HaloError) -> RoomID {
        let params = try Self.parameters(for: options)
        let client = try await session.signedInClient()
        do {
            let id = try await client.createRoom(request: params)
            return try RoomID(id)
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }

    static func parameters(for options: RoomCreationOptions) throws(HaloError) -> CreateRoomParameters {
        let name = options.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw .invalidInput("ROOM_NAME") }
        let topic = options.topic?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTopic = topic?.isEmpty == false ? topic : nil
        let localAlias: String?
        let visibility: RoomVisibility
        let preset: RoomPreset
        switch options.visibility {
        case .privateRoom:
            localAlias = nil
            visibility = .private
            preset = .privateChat
        case .publicRoom:
            localAlias = try RoomCreationOptions.validatedLocalAlias(options.localAlias)
            visibility = .public
            preset = .publicChat
        }
        return CreateRoomParameters(
            name: name,
            topic: cleanTopic,
            isEncrypted: options.isEncrypted,
            isDirect: false,
            visibility: visibility,
            preset: preset,
            invite: options.invite.map(\.rawValue),
            canonicalAlias: localAlias
        )
    }

    public func openOrCreateSavedRoom() async throws(HaloError) -> RoomID {
        let client = try await session.signedInClient()
        do {
            func roomID(_ content: [String: Any]?) -> RoomID? { (content?["room_id"] as? String).flatMap { try? RoomID($0) } }
            // What this device knows; works offline.
            if let raw = try await client.accountData(eventType: Self.savedRoomAccountDataType),
               let known = roomID((try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any]),
               (try? client.getRoom(roomId: known.rawValue))?.membership() == .joined {
                return known
            }
            // Before making a room: the one the account has recorded, if it is still in it. Without an answer from the
            // server nothing is made; it could be a second one.
            let accountData = ServerAccountData(client)
            if let recorded = roomID(try await accountData.content(Self.savedRoomAccountDataType)), try await isJoined(recorded, client) {
                for _ in 0..<30 {  // sync may not have delivered the room yet
                    if (try? client.getRoom(roomId: recorded.rawValue))?.membership() == .joined { return recorded }
                    try await Task.sleep(for: .seconds(1))
                }
                throw HaloError.network(retryable: true)
            }
            let created = try await client.createRoom(request: CreateRoomParameters(
                name: "Saved Messages", isEncrypted: true, visibility: .private, preset: .privateChat, invite: []))  // l10n:exempt: room name stored on the server
            try await accountData.update(Self.savedRoomAccountDataType) { current in
                var content = current ?? [:]
                content["room_id"] = created
                content["version"] = 1
                return content
            }
            return try RoomID(created)
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }

    /// Whether the account is in the room, asked from the server.
    private func isJoined(_ room: RoomID, _ client: Client) async throws -> Bool {
        struct Joined: Decodable { let joined_rooms: [String] }
        guard let data = try await ClientServerAPI(fetch: ClientServerAPI.urlSessionFetch).get(client, "joined_rooms") else { return false }
        return try JSONDecoder().decode(Joined.self, from: data).joined_rooms.contains(room.rawValue)
    }

    public func joinRoom(_ idOrAlias: String) async throws(HaloError) -> RoomID {
        let trimmed = idOrAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("#") || trimmed.hasPrefix("!")),
              let colon = trimmed.firstIndex(of: ":"),
              trimmed.distance(from: trimmed.startIndex, to: colon) > 1
        else {
            throw .invalidInput("ROOM_ADDRESS")
        }
        let server = String(trimmed[trimmed.index(after: colon)...])
        guard !server.isEmpty else { throw .invalidInput("ROOM_ADDRESS") }
        let client = try await session.signedInClient()
        do {
            let room = try await client.joinRoomByIdOrAlias(roomIdOrAlias: trimmed, serverNames: [server])
            return try RoomID(room.id())
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }
}
