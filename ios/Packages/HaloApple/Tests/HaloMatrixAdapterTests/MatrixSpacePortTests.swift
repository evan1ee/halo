import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixSpacePort")
struct MatrixSpacePortTests {
    @Test("parseHierarchy maps root m.space.child edges, room types, join rules, memberships, and next_batch")
    func parseHierarchy() throws {
        let spaceID = try RoomID("!space:example.org")
        let subID = try RoomID("!sub:example.org")
        let roomID = try RoomID("!room:example.org")
        let json = """
        {
          "rooms": [
            {
              "room_id": "!space:example.org",
              "room_type": "m.space",
              "name": "Engineering",
              "children_state": [
                {
                  "type": "m.space.child",
                  "state_key": "!room:example.org",
                  "content": {"via": ["example.org"], "suggested": true, "order": "01"}
                },
                {
                  "type": "m.space.child",
                  "state_key": "!sub:example.org",
                  "content": {"via": ["example.org"], "order": "02"}
                }
              ]
            },
            {
              "room_id": "!sub:example.org",
              "room_type": "m.space",
              "name": "iOS",
              "join_rule": "restricted",
              "num_joined_members": 12,
              "children_state": [{"type": "m.space.child", "state_key": "!leaf:example.org", "content": {"via": ["example.org"]}}]
            },
            {
              "room_id": "!room:example.org",
              "name": "General",
              "topic": "Daily chat",
              "canonical_alias": "#general:example.org",
              "join_rule": "knock",
              "num_joined_members": 42
            }
          ],
          "next_batch": "page-2"
        }
        """

        let page = try MatrixSpacePort.parseHierarchy(
            spaceID: spaceID,
            data: Data(json.utf8),
            memberships: [roomID: .joined]
        )
        #expect(page.spaceID == spaceID)
        #expect(page.nextBatch == "page-2")
        #expect(page.items.count == 2)

        let general = page.items[0]
        #expect(general.id == roomID)
        #expect(general.isSpace == false)
        #expect(general.isSuggested == true)
        #expect(general.order == "01")
        #expect(general.joinRule == .knock)
        #expect(general.membership == .joined)
        #expect(general.memberCount == 42)
        #expect(general.via == ["example.org"])

        let sub = page.items[1]
        #expect(sub.id == subID)
        #expect(sub.isSpace == true)
        #expect(sub.joinRule == .restricted)
        #expect(sub.membership == .unknown)
        #expect(sub.childrenCount == 1)
    }

    @Test("parseHierarchy rejects malformed JSON")
    func malformedJSON() throws {
        let spaceID = try RoomID("!space:example.org")
        #expect(throws: HaloError.internal(code: "SPACE_HIERARCHY_JSON")) {
            _ = try MatrixSpacePort.parseHierarchy(spaceID: spaceID, data: Data("{}".utf8), memberships: [:])
        }
    }

    @Test("putSpaceChild writes m.space.child with via, suggested, and optional order")
    func putSpaceChild() async throws {
        let recorded = Mutex<[URLRequest]>([])
        let api = ClientServerAPI { request in
            recorded.withLock { $0.append(request) }
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
                throw URLError(.badURL)
            }
            return (Data("{}".utf8), response)
        }
        let access = ClientServerAPI.Access(
            session: {
                MatrixRustSDK.Session(
                    accessToken: "tok", refreshToken: nil, userId: "@alice:example.org",
                    deviceId: "DEV", homeserverUrl: "https://hs.example", oauthData: nil, slidingSyncVersion: .unstable
                )
            },
            refresh: {}
        )
        let spaceID = try RoomID("!space:example.org")
        let childID = try RoomID("!child:example.org")

        try await MatrixSpacePort.putSpaceChild(
            access: access, api: api, spaceID: spaceID, childID: childID,
            via: ["example.org"], suggested: true, order: "02"
        )
        let requests = recorded.withLock { $0 }
        #expect(requests.count == 1)
        #expect(requests[0].httpMethod == "PUT")
        #expect(requests[0].url?.path == "/_matrix/client/v3/rooms/!space:example.org/state/m.space.child/!child:example.org")
        let body = try #require(requests[0].httpBody.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body["via"] as? [String] == ["example.org"])
        #expect(body["suggested"] as? Bool == true)
        #expect(body["order"] as? String == "02")
    }
}
