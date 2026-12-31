import Foundation
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("ClientServerAPI")
struct ClientServerAPITests {
    /// Answers requests in order. A refresh replaces the access token.
    private final class Server: Sendable {
        struct State {
            var answers: [(Int, String)]
            var requests: [URLRequest] = []
            var refreshes = 0
        }

        let state: Mutex<State>
        let homeserver: String

        init(_ answers: [(Int, String)], homeserver: String = "https://hs.example") {
            state = Mutex(State(answers: answers))
            self.homeserver = homeserver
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
                    MatrixRustSDK.Session(accessToken: "token\(self.state.withLock { $0.refreshes })", refreshToken: nil, userId: "@ann:hs.example",
                                          deviceId: "DEVICE", homeserverUrl: self.homeserver, oauthData: nil, slidingSyncVersion: .unstable)
                },
                refresh: { self.state.withLock { $0.refreshes += 1 } })
        }

        var tokens: [String?] { state.withLock { $0.requests.map { $0.value(forHTTPHeaderField: "Authorization") } } }
        var bodies: [[String: Any]?] {
            state.withLock { $0.requests.map { $0.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } } }
        }
    }

    private static let expired = (401, #"{"errcode":"M_UNKNOWN_TOKEN","soft_logout":true}"#)
    private static let challenge = (401, #"{"session":"s1","flows":[{"stages":["m.login.password"]}]}"#)
    private static let wrongPassword = (401, #"{"session":"s1","errcode":"M_FORBIDDEN"}"#)

    @Test("an expired token is refreshed and the same request is repeated once with the new one")
    func refresh() async throws {
        let server = Server([Self.expired, (200, "{}")])
        let response = try await server.api.send(.put, server.access, "pushrules/global/content/a%2Fb", body: ["pattern": "a/b"])
        #expect(response.status == 200)
        #expect(server.tokens == ["Bearer token0", "Bearer token1"])
        let requests = server.state.withLock { $0.requests }
        #expect(requests.map(\.httpMethod) == ["PUT", "PUT"])
        #expect(requests.map { $0.url?.absoluteString } == Array(repeating: "https://hs.example/_matrix/client/v3/pushrules/global/content/a%2Fb", count: 2))
        #expect(server.bodies.allSatisfy { $0?["pattern"] as? String == "a/b" })
    }

    @Test("a token that stays refused is tried twice, not for ever")
    func refused() async throws {
        let server = Server([Self.expired, Self.expired, (200, "{}")])
        let response = try await server.api.send(.get, server.access, "devices")
        #expect(ClientServerAPI.error(status: response.status, code: "X") == .unauthorized(soft: false))
        #expect(server.tokens.count == 2)
    }

    @Test("a password challenge is answered without a refresh")
    func password() async throws {
        let server = Server([Self.challenge, (200, "{}")])
        try await server.api.postWithPassword(server.access, "delete_devices", body: ["devices": ["OLD"]], password: "secret")
        #expect(server.tokens == ["Bearer token0", "Bearer token0"])
        let bodies = server.bodies
        #expect(bodies[0]?["auth"] == nil)
        let auth = bodies[1]?["auth"] as? [String: Any]
        #expect(auth?["session"] as? String == "s1" && auth?["password"] as? String == "secret")
        #expect((auth?["identifier"] as? [String: Any])?["user"] as? String == "@ann:hs.example")
        #expect(bodies[1]?["devices"] as? [String] == ["OLD"])
    }

    @Test("a wrong password is sent once")
    func wrongPassword() async throws {
        let server = Server([Self.challenge, Self.wrongPassword])
        await #expect(throws: HaloError.invalidInput("CURRENT_PASSWORD")) {
            try await server.api.postWithPassword(server.access, "account/password", body: [:], password: "wrong")
        }
        #expect(server.tokens.count == 2)
        #expect(server.state.withLock { $0.refreshes } == 0)
    }

    @Test("an expired token is not taken for a wrong password")
    func expiredBeforePassword() async throws {
        let recovered = Server([Self.expired, Self.challenge, (200, "{}")])
        try await recovered.api.postWithPassword(recovered.access, "account/password", body: [:], password: "right")
        #expect(recovered.tokens == ["Bearer token0", "Bearer token1", "Bearer token1"])
        let refused = Server([Self.expired, Self.expired])
        await #expect(throws: HaloError.unauthorized(soft: false)) {
            try await refused.api.postWithPassword(refused.access, "account/password", body: [:], password: "right")
        }
    }

    @Test("the server's address may have a path; only http and https are used")
    func addresses() throws {
        func url(_ homeserver: String) throws -> String {
            try ClientServerAPI.url(homeserver: homeserver, version: "v1", path: "a%2Fb", query: [URLQueryItem(name: "from", value: "x")]).absoluteString
        }
        #expect(try url("https://hs.example") == "https://hs.example/_matrix/client/v1/a%2Fb?from=x")
        #expect(try url("https://hs.example/") == "https://hs.example/_matrix/client/v1/a%2Fb?from=x")
        #expect(try url("http://localhost:8008/matrix/") == "http://localhost:8008/matrix/_matrix/client/v1/a%2Fb?from=x")
        #expect(throws: URLError.self) { try url("file:///etc") }
        #expect(try ClientServerAPI.url(homeserver: "https://hs.example", version: nil, path: "versions", query: []).absoluteString
            == "https://hs.example/_matrix/client/versions")
    }
}
