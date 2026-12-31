import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// A server that answers requests in order and remembers them.
final class ScriptedServer: Sendable {
    private struct State {
        var answers: [(Int, String)]
        var requests: [URLRequest] = []
    }
    private let state: Mutex<State>

    init(_ answers: [(Int, String)]) { state = Mutex(State(answers: answers)) }

    var roomState: ServerRoomState {
        get throws {
            ServerRoomState(
                api: ClientServerAPI { request in
                    let (status, body) = self.state.withLock { state in
                        state.requests.append(request)
                        return state.answers.isEmpty ? (500, "{}") : state.answers.removeFirst()
                    }
                    guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
                        throw URLError(.badURL)
                    }
                    return (Data(body.utf8), response)
                },
                access: .init(
                    session: {
                        Session(accessToken: "token", refreshToken: nil, userId: "@ann:hs.example", deviceId: "DEVICE", homeserverUrl: "https://hs.example",
                                oauthData: nil, slidingSyncVersion: .unstable)
                    }, refresh: {}),
                room: try RoomID("!r:hs.example"))
        }
    }

    /// Method and path after the version, like `PUT rooms/…`.
    var calls: [String] {
        state.withLock { $0.requests.map { "\($0.httpMethod ?? "") \($0.url?.absoluteString.components(separatedBy: "/v3/").last ?? "")" } }
    }
    var bodies: [[String: Any]] {
        state.withLock { $0.requests.compactMap(\.httpBody) }.compactMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }
}

@Suite("Room state changed from the server's copy")
struct ServerRoomStateTests {
    private static let notFound = (404, #"{"errcode":"M_NOT_FOUND"}"#)

    @Test("a role change keeps every other field, known or not")
    func powerLevels() async throws {
        let server = ScriptedServer([
            (200, #"{"users":{"@ann:hs.example":100,"@bob:hs.example":50},"events":{"m.room.name":50},"notifications":{"room":20},"org.example.new":{"a":1}}"#),
            (200, #"{"event_id":"$1"}"#),
        ])
        try await server.roomState.setPowerLevel(100, for: UserID("@bob:hs.example"), replacing: 50)
        #expect(server.calls == ["GET rooms/%21r%3Ahs.example/state/m.room.power_levels/", "PUT rooms/%21r%3Ahs.example/state/m.room.power_levels/"])
        let body = try #require(server.bodies.first)
        #expect(body["users"] as? [String: Int] == ["@ann:hs.example": 100, "@bob:hs.example": 100])
        #expect(body["events"] as? [String: Int] == ["m.room.name": 50] && body["notifications"] as? [String: Int] == ["room": 20])
        #expect(body["org.example.new"] as? [String: Int] == ["a": 1])
    }

    @Test("going back to the default level removes the entry; levels written as text are understood")
    func defaults() throws {
        let content: [String: Any] = ["users_default": "10", "users": ["@bob:hs.example": "50"]]
        let changed = try ServerRoomState.powerLevels(content, setting: 10, for: UserID("@bob:hs.example"), replacing: 50)
        #expect((changed["users"] as? [String: Any])?.isEmpty == true)
        let raised = try ServerRoomState.powerLevels(content, setting: 50, for: UserID("@eve:hs.example"), replacing: 10)
        #expect((raised["users"] as? [String: Any])?["@eve:hs.example"] as? Int64 == 50)
    }

    @Test("nothing is written when the role changed meanwhile, or the power levels can't be read or don't exist", arguments: [
        ((200, #"{"users":{"@bob:hs.example":0}}"#), HaloError.invalidInput("CHANGED_MEANWHILE")),
        ((403, "{}"), .forbidden), ((500, "{}"), .network(retryable: true)), (notFound, .notFound),
    ])
    func refused(answer: (Int, String), expected: HaloError) async throws {
        let server = ScriptedServer([answer])
        await #expect(throws: expected) { try await server.roomState.setPowerLevel(100, for: UserID("@bob:hs.example"), replacing: 50) }
        #expect(server.calls.count == 1)
    }

    @Test("the server's refusal of the change is passed on")
    func refusedWrite() async throws {
        let server = ScriptedServer([(200, "{}"), (403, #"{"errcode":"M_FORBIDDEN"}"#)])
        await #expect(throws: HaloError.forbidden) { try await server.roomState.setPowerLevel(50, for: UserID("@bob:hs.example"), replacing: 0) }
    }
}
