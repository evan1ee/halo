import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("Public rooms, directory listing, and room creation parameters")
struct PublicRoomsPortTests {
    private final class MockServer: Sendable {
        let state: Mutex<(answers: [(Int, String)], requests: [URLRequest])>

        init(_ answers: [(Int, String)]) {
            state = Mutex((answers: answers, requests: []))
        }

        var api: ClientServerAPI {
            ClientServerAPI { request in
                let (status, body) = self.state.withLock { state in
                    state.requests.append(request)
                    return state.answers.isEmpty ? (500, "{}") : state.answers.removeFirst()
                }
                guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
                    throw URLError(.badURL)
                }
                return (Data(body.utf8), response)
            }
        }

        var access: ClientServerAPI.Access {
            .init(
                session: {
                    MatrixRustSDK.Session(
                        accessToken: "tok", refreshToken: nil, userId: "@ann:hs.example",
                        deviceId: "DEV", homeserverUrl: "https://hs.example", oauthData: nil, slidingSyncVersion: .unstable)
                },
                refresh: {}
            )
        }

        var requests: [URLRequest] { state.withLock { $0.requests } }
    }

    @Test("publicRooms sends search term, server query param, pagination, excludes m.space, and maps join rules")
    func listAndParse() async throws {
        let payload = """
        {
          "chunk": [
            {
              "room_id": "!gen:matrix.org",
              "name": "General",
              "topic": "Welcome",
              "canonical_alias": "#general:matrix.org",
              "num_joined_members": 42,
              "avatar_url": "mxc://matrix.org/abc",
              "join_rule": "public",
              "world_readable": true,
              "guest_can_join": false
            },
            {
              "room_id": "!knock:matrix.org",
              "name": "Apply",
              "num_joined_members": 5,
              "join_rule": "knock"
            },
            {
              "room_id": "!space:matrix.org",
              "name": "A Space",
              "room_type": "m.space",
              "num_joined_members": 100
            },
            {
              "room_id": "invalid-room-id",
              "name": "Broken"
            }
          ],
          "next_batch": "page2",
          "total_room_count_estimate": 10
        }
        """
        let server = MockServer([(200, payload), (403, "{}"), (500, "{}")])
        let page = try await MatrixPublicRoomsPort.list(
            PublicRoomsQuery(searchTerm: "  swift  ", server: "matrix.org", since: "page1", limit: 15),
            api: server.api,
            access: server.access
        )
        let req = try #require(server.requests.first)
        #expect(req.httpMethod == "POST")
        #expect(req.url?.absoluteString == "https://hs.example/_matrix/client/v3/publicRooms?server=matrix.org")
        let body = try #require(req.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body["limit"] as? Int == 15)
        #expect(body["since"] as? String == "page1")
        #expect((body["filter"] as? [String: Any])?["generic_search_term"] as? String == "swift")

        #expect(page.rooms.count == 2)
        #expect(page.rooms[0].title == "General")
        #expect(page.rooms[0].canonicalAlias == "#general:matrix.org")
        #expect(page.rooms[0].memberCount == 42)
        #expect(page.rooms[0].joinRule == .anyone)
        #expect(page.rooms[0].worldReadable)
        #expect(page.rooms[1].joinRule == .askToJoin)
        #expect(page.nextBatch == "page2")
        #expect(page.totalEstimate == 10)

        await #expect(throws: HaloError.forbidden) {
            try await MatrixPublicRoomsPort.list(PublicRoomsQuery(), api: server.api, access: server.access)
        }
        await #expect(throws: HaloError.network(retryable: true)) {
            try await MatrixPublicRoomsPort.list(PublicRoomsQuery(), api: server.api, access: server.access)
        }

        let beforeInvalid = server.requests.count
        await #expect(throws: HaloError.invalidInput("SERVER_NAME")) {
            try await MatrixPublicRoomsPort.list(PublicRoomsQuery(server: "bad/server"), api: server.api, access: server.access)
        }
        #expect(server.requests.count == beforeInvalid)
    }

    @Test("ServerRoomState reads and updates room directory visibility")
    func directoryVisibility() async throws {
        let server = MockServer([
            (200, #"{"visibility":"public"}"#),
            (200, "{}"),
            (200, #"{"visibility":"unknown_value"}"#),
            (403, "{}"),
        ])
        let state = ServerRoomState(api: server.api, access: server.access, room: try RoomID("!r:hs.example"))
        #expect(try await state.directoryVisibility() == .listed)
        try await state.setDirectoryVisibility(.unlisted)
        #expect(server.requests[0].httpMethod == "GET")
        #expect(server.requests[0].url?.absoluteString == "https://hs.example/_matrix/client/v3/directory/list/room/%21r%3Ahs.example")
        #expect(server.requests[1].httpMethod == "PUT")
        let body = try #require(server.requests[1].httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body["visibility"] as? String == "private")

        await #expect(throws: HaloError.internal(code: "ROOM_DIRECTORY_MALFORMED")) {
            try await state.directoryVisibility()
        }
        await #expect(throws: HaloError.forbidden) {
            try await state.setDirectoryVisibility(.listed)
        }
    }

    @Test("MatrixChatCreationPort.parameters maps visibility, encryption, and optional public alias")
    func creationParameters() throws {
        let bob = try UserID("@bob:hs.example")
        let priv = try MatrixChatCreationPort.parameters(for: RoomCreationOptions(
            name: "  Team  ", invite: [bob], visibility: .privateRoom, isEncrypted: true, localAlias: "ignored"
        ))
        #expect(priv.name == "Team" && priv.isEncrypted && priv.visibility == .private && priv.preset == .privateChat)
        #expect(priv.canonicalAlias == nil && priv.invite == ["@bob:hs.example"])

        let pub = try MatrixChatCreationPort.parameters(for: RoomCreationOptions(
            name: "Town Hall", visibility: .publicRoom, isEncrypted: false, localAlias: "#town-hall"
        ))
        #expect(!pub.isEncrypted && pub.visibility == .public && pub.preset == .publicChat && pub.canonicalAlias == "town-hall")

        let pubEnc = try MatrixChatCreationPort.parameters(for: RoomCreationOptions(
            name: "Private Public", visibility: .publicRoom, isEncrypted: true, localAlias: ""
        ))
        #expect(pubEnc.isEncrypted && pubEnc.visibility == .public && pubEnc.canonicalAlias == nil)

        #expect(throws: HaloError.invalidInput("ROOM_NAME")) {
            try MatrixChatCreationPort.parameters(for: RoomCreationOptions(name: "   "))
        }
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) {
            try MatrixChatCreationPort.parameters(for: RoomCreationOptions(name: "Room", visibility: .publicRoom, localAlias: "bad:alias"))
        }
    }
}
