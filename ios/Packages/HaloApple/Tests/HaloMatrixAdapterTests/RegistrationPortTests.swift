import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixRegistrationPort")
struct RegistrationPortTests {
    private final class Server: Sendable {
        struct State {
            var answers: [(Int, String)]
            var requests: [URLRequest] = []
        }

        let state: Mutex<State>
        init(_ answers: [(Int, String)]) { state = Mutex(State(answers: answers)) }

        var port: MatrixRegistrationPort {
            MatrixRegistrationPort(allowsLocalHTTP: false) { request in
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
    }

    private let passwordServer = ServerDetails(
        homeserverURL: URL(string: "https://hs.example")!,
        supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true
    )
    private let oidcServer = ServerDetails(
        homeserverURL: URL(string: "https://oidc.example")!,
        supportsPassword: false, supportsOIDC: true, supportsNativeSlidingSync: true
    )

    @Test("probe detects OIDC prompt=create and falls back to account_management_uri when unsupported")
    func oidcProbe() async throws {
        let createServer = Server([(200, #"{"prompt_values_supported":["create","login"]}"#)])
        #expect(try await createServer.port.probe(on: oidcServer) == .oidcCreateAccount)

        let externalServer = Server([(200, #"{"prompt_values_supported":["login"],"account_management_uri":"https://auth.example/account"}"#)])
        #expect(try await externalServer.port.probe(on: oidcServer) == .externalBrowser(URL(string: "https://auth.example/account")!))

        let unsafeURLServer = Server([(200, #"{"prompt_values_supported":["login"],"account_management_uri":"http://insecure.example/account"}"#)])
        #expect(try await unsafeURLServer.port.probe(on: oidcServer) == .disabled)
    }

    @Test("probe detects CAPTCHA as unsupported and never returns a bypassable flow")
    func captchaUnsupported() async throws {
        let server = Server([(401, #"{"session":"s1","flows":[{"stages":["m.login.recaptcha","m.login.dummy"]}]}"#)])
        let result = try await server.port.probe(on: passwordServer)
        #expect(result == .requiresUnsupportedStage(stages: ["m.login.recaptcha"], fallbackURL: nil))
    }

    @Test("probe parses supported dummy, token, and HTTPS terms flows; rejects HTTP terms")
    func uiaaFlows() async throws {
        let json = """
        {
          "session": "s1",
          "flows": [{"stages": ["m.login.terms", "m.login.registration_token"]}],
          "params": {
            "m.login.terms": {
              "policies": {
                "privacy": {
                  "version": "1.0",
                  "en": {"name": "Privacy", "url": "https://hs.example/privacy"}
                }
              }
            }
          }
        }
        """
        let server = Server([(401, json)])
        let probe = try await server.port.probe(on: passwordServer)
        guard case .passwordUIAA(let challenge) = probe else {
            Issue.record("Expected passwordUIAA, got \(probe)")
            return
        }
        #expect(challenge.session == "s1")
        #expect(challenge.terms.count == 1)
        #expect(challenge.terms[0].url == URL(string: "https://hs.example/privacy"))

        let insecureTerms = Server([(401, """
        {"session":"s2","flows":[{"stages":["m.login.terms"]}],"params":{"m.login.terms":{"policies":{"p":{"version":"1","en":{"name":"P","url":"http://bad.example/p"}}}}}}
        """)])
        let insecureProbe = try await insecureTerms.port.probe(on: passwordServer)
        #expect(insecureProbe == .requiresUnsupportedStage(stages: ["m.login.terms"], fallbackURL: nil))
    }

    @Test("username availability, token validity, and email token endpoints map responses")
    func helperEndpoints() async throws {
        let available = Server([(200, #"{"available":true}"#), (400, #"{"errcode":"M_USER_IN_USE"}"#)])
        #expect(try await available.port.isUsernameAvailable("alice", on: passwordServer) == true)
        #expect(try await available.port.isUsernameAvailable("bob", on: passwordServer) == false)

        let token = Server([(200, #"{"valid":true}"#), (200, #"{"valid":false}"#)])
        #expect(try await token.port.isRegistrationTokenValid("GOOD", on: passwordServer) == true)
        #expect(try await token.port.isRegistrationTokenValid("BAD", on: passwordServer) == false)

        let email = Server([(200, #"{"sid":"sid-99"}"#)])
        let validation = try await email.port.requestEmailToken(email: "a@example.org", clientSecret: "cs", sendAttempt: 1, on: passwordServer)
        #expect(validation.sid == "sid-99")
    }

    @Test("submitStage handles multi-step challenge, bad token, and final completion")
    func submitStage() async throws {
        let server = Server([
            (401, #"{"session":"s1","completed":["m.login.terms"],"flows":[{"stages":["m.login.terms","m.login.registration_token"]}]}"#),
            (401, #"{"session":"s1","errcode":"M_UNAUTHORIZED"}"#),
            (200, #"{"user_id":"@alice:hs.example","access_token":"tok","device_id":"DEV1"}"#),
        ])
        let port = server.port
        let step1 = try await port.submitStage(
            RegistrationRequest(username: "alice", password: "password123", deviceDisplayName: "Halo", session: "s1", stageAuth: .terms),
            on: passwordServer
        )
        guard case .needsStage(let next) = step1 else {
            Issue.record("Expected needsStage")
            return
        }
        #expect(next.completed == [.terms])

        await #expect(throws: HaloError.invalidInput("REGISTRATION_TOKEN")) {
            _ = try await port.submitStage(
                RegistrationRequest(username: "alice", password: "password123", deviceDisplayName: "Halo", session: "s1", stageAuth: .registrationToken("wrong")),
                on: passwordServer
            )
        }

        let finalStep = try await port.submitStage(
            RegistrationRequest(username: "alice", password: "password123", deviceDisplayName: "Halo", session: "s1", stageAuth: .registrationToken("right")),
            on: passwordServer
        )
        guard case .completed(let session) = finalStep else {
            Issue.record("Expected completed session")
            return
        }
        #expect(session.userID.rawValue == "@alice:hs.example")
        #expect(session.deviceID.rawValue == "DEV1")
        #expect(server.state.withLock { $0.requests }.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil })
    }
}
