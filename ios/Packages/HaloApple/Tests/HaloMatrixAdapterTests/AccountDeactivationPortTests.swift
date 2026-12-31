import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixAccountDeactivationPort")
struct AccountDeactivationPortTests {
    private final class Server: Sendable {
        struct State {
            var answers: [(Int, String)]
            var requests: [URLRequest] = []
        }

        let state: Mutex<State>
        init(_ answers: [(Int, String)]) { state = Mutex(State(answers: answers)) }

        var api: ClientServerAPI {
            ClientServerAPI { request in
                let (status, body) = self.state.withLock { state in
                    state.requests.append(request)
                    return state.answers.isEmpty ? (500, "{}") : state.answers.removeFirst()
                }
                guard let url = request.url,
                      let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
                    throw URLError(.badURL)
                }
                return (Data(body.utf8), response)
            }
        }

        var access: ClientServerAPI.Access {
            .init(
                session: {
                    MatrixRustSDK.Session(
                        accessToken: "tok", refreshToken: nil, userId: "@alice:hs.example",
                        deviceId: "DEV", homeserverUrl: "https://hs.example", oauthData: nil, slidingSyncVersion: .unstable
                    )
                },
                refresh: {}
            )
        }
    }

    @Test("deactivation sends erase flag through UIAA password challenge")
    func successWithErase() async throws {
        let server = Server([
            (401, #"{"session":"s1","flows":[{"stages":["m.login.password"]}]}"#),
            (200, #"{"id_server_unbind_result":"no-support"}"#),
        ])
        try await MatrixAccountDeactivationPort.deactivate(access: server.access, api: server.api, password: "secret", erase: true)
        let requests = server.state.withLock { $0.requests }
        #expect(requests.count == 2)
        #expect(requests[0].url?.path == "/_matrix/client/v3/account/deactivate")
        let body1 = try #require(requests[1].httpBody.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body1["erase"] as? Bool == true)
        let auth = try #require(body1["auth"] as? [String: Any])
        #expect(auth["password"] as? String == "secret")
    }

    @Test("wrong password maps to CURRENT_PASSWORD")
    func wrongPassword() async {
        let server = Server([
            (401, #"{"session":"s1","flows":[{"stages":["m.login.password"]}]}"#),
            (401, #"{"session":"s1","errcode":"M_FORBIDDEN"}"#),
        ])
        await #expect(throws: HaloError.invalidInput("CURRENT_PASSWORD")) {
            try await MatrixAccountDeactivationPort.deactivate(access: server.access, api: server.api, password: "bad", erase: false)
        }
    }

    @Test("expired token maps to unauthorized")
    func expiredToken() async {
        let server = Server([
            (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#),
            (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#),
        ])
        await #expect(throws: HaloError.unauthorized(soft: false)) {
            try await MatrixAccountDeactivationPort.deactivate(access: server.access, api: server.api, password: "secret", erase: false)
        }
    }
}
