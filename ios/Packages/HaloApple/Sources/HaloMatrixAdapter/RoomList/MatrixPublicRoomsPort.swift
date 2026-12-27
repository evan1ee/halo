import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `PublicRoomsPort` over `POST /_matrix/client/v3/publicRooms`.
public final class MatrixPublicRoomsPort: PublicRoomsPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public convenience init(session: MatrixSessionPort) {
        self.init(session: session, api: ClientServerAPI())
    }

    init(session: MatrixSessionPort, api: ClientServerAPI) {
        self.session = session
        self.api = api
    }

    public func listPublicRooms(_ query: PublicRoomsQuery) async throws(HaloError) -> PublicRoomsPage {
        let client = try await session.signedInClient()
        return try await Self.list(query, api: api, access: .init(client))
    }

    static func list(_ query: PublicRoomsQuery, api: ClientServerAPI, access: ClientServerAPI.Access) async throws(HaloError) -> PublicRoomsPage {
        let server = try PublicRoomsQuery.validatedServer(query.server)
        var body: [String: Any] = ["limit": max(1, min(query.limit, 100))]
        if let since = query.since, !since.isEmpty {
            body["since"] = since
        }
        let term = query.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            body["filter"] = ["generic_search_term": term]
        }
        let queryItems = server.map { [URLQueryItem(name: "server", value: $0)] } ?? []
        let response = try await api.send(.post, access, "publicRooms", query: queryItems, body: body)
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "PUBLIC_ROOMS_HTTP") }
        return try parse(response.data)
    }

    static func parse(_ data: Data) throws(HaloError) -> PublicRoomsPage {
        struct Response: Decodable {
            struct Entry: Decodable {
                let room_id: String
                let name: String?
                let topic: String?
                let canonical_alias: String?
                let num_joined_members: Int?
                let avatar_url: String?
                let join_rule: String?
                let world_readable: Bool?
                let guest_can_join: Bool?
                let room_type: String?
            }
            let chunk: [Entry]
            let next_batch: String?
            let total_room_count_estimate: Int?
        }

        let decoded: Response
        do { decoded = try JSONDecoder().decode(Response.self, from: data) } catch { throw .internal(code: "PUBLIC_ROOMS_DECODE") }

        let rooms = decoded.chunk.compactMap { entry -> PublicRoomSummary? in
            guard entry.room_type != "m.space", let id = try? RoomID(entry.room_id) else { return nil }
            return PublicRoomSummary(
                id: id,
                name: entry.name.flatMap { $0.isEmpty ? nil : $0 },
                topic: entry.topic.flatMap { $0.isEmpty ? nil : $0 },
                canonicalAlias: entry.canonical_alias.flatMap { $0.isEmpty ? nil : $0 },
                memberCount: max(0, entry.num_joined_members ?? 0),
                avatar: MatrixRoomListPort.avatar(entry.avatar_url),
                joinRule: mapJoinRule(entry.join_rule),
                worldReadable: entry.world_readable ?? false,
                guestCanJoin: entry.guest_can_join ?? false,
                roomType: entry.room_type
            )
        }
        return PublicRoomsPage(
            rooms: rooms,
            nextBatch: decoded.next_batch.flatMap { $0.isEmpty ? nil : $0 },
            totalEstimate: decoded.total_room_count_estimate
        )
    }

    private static func mapJoinRule(_ raw: String?) -> RoomJoinRule {
        switch raw {
        case nil, "public": .anyone
        case "knock": .askToJoin
        case "invite": .inviteOnly
        case "restricted": .members(of: [], canAsk: false)
        case "knock_restricted": .members(of: [], canAsk: true)
        default: .unknown(raw)
        }
    }
}
