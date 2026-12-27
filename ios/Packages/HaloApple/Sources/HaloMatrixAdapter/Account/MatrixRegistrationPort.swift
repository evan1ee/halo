import Foundation
import HaloDomain
import HaloFoundation

/// `RegistrationPort` over Matrix Client-Server registration endpoints using `ClientServerAPI`.
/// Usernames, passwords, emails, registration tokens, and access tokens are never logged.
public final class MatrixRegistrationPort: RegistrationPort {
    private let api: ClientServerAPI
    private let allowsLocalHTTP: Bool

    public init(allowsLocalHTTP: Bool) {
        self.api = ClientServerAPI()
        self.allowsLocalHTTP = allowsLocalHTTP
    }

    init(allowsLocalHTTP: Bool, fetch: @escaping ClientServerAPI.Fetch) {
        self.api = ClientServerAPI(fetch: fetch)
        self.allowsLocalHTTP = allowsLocalHTTP
    }

    public func probe(on server: ServerDetails) async throws(HaloError) -> RegistrationProbe {
        var fallbackURL: URL?

        if server.supportsOIDC {
            let metadataResponse = try await api.sendUnauthenticated(
                .get, homeserver: server.homeserverURL, "auth_metadata", version: "v1"
            )
            if metadataResponse.status == 200, let json = metadataResponse.json {
                let prompts = json["prompt_values_supported"] as? [String] ?? []
                if prompts.contains("create") {
                    return .oidcCreateAccount
                }
                if let accountURI = json["account_management_uri"] as? String {
                    fallbackURL = AccountPageAddress.url(accountURI, allowsLocalHTTP: allowsLocalHTTP)
                }
            }
            if !server.supportsPassword {
                if let fallbackURL {
                    return .externalBrowser(fallbackURL)
                }
                return .disabled
            }
        }

        guard server.supportsPassword else {
            return .disabled
        }

        let response = try await api.sendUnauthenticated(
            .post,
            homeserver: server.homeserverURL,
            "register",
            query: [URLQueryItem(name: "kind", value: "user")],
            body: ["inhibit_login": true]
        )

        switch response.status {
        case 401:
            guard let json = response.json, let challenge = parseChallenge(from: json) else {
                throw .internal(code: "REGISTER_CHALLENGE")
            }
            if RegistrationFlowPolicy.selectFlow(from: challenge.flows, completed: challenge.completed) != nil {
                return .passwordUIAA(challenge)
            }
            if !challenge.flows.isEmpty {
                return .requiresUnsupportedStage(
                    stages: RegistrationFlowPolicy.unsupportedStageNames(from: challenge.flows),
                    fallbackURL: fallbackURL
                )
            }
            return .disabled
        case 403:
            return .disabled
        case 400:
            let errcode = response.json?["errcode"] as? String
            if errcode == "M_FORBIDDEN" || errcode == "M_UNRECOGNIZED" {
                return .disabled
            }
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_PROBE_HTTP")
        default:
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_PROBE_HTTP")
        }
    }

    public func isUsernameAvailable(_ username: String, on server: ServerDetails) async throws(HaloError) -> Bool {
        let response = try await api.sendUnauthenticated(
            .get,
            homeserver: server.homeserverURL,
            "register/available",
            query: [URLQueryItem(name: "username", value: username)]
        )
        switch response.status {
        case 200:
            return (response.json?["available"] as? Bool) ?? true
        case 400:
            switch response.json?["errcode"] as? String {
            case "M_USER_IN_USE": return false
            case "M_INVALID_USERNAME", "M_EXCLUSIVE": throw .invalidInput("USERNAME_INVALID")
            default: throw ClientServerAPI.error(status: response.status, code: "REGISTER_AVAILABLE_HTTP")
            }
        default:
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_AVAILABLE_HTTP")
        }
    }

    public func isRegistrationTokenValid(_ token: String, on server: ServerDetails) async throws(HaloError) -> Bool {
        let response = try await api.sendUnauthenticated(
            .get,
            homeserver: server.homeserverURL,
            "register/m.login.registration_token/validity",
            query: [URLQueryItem(name: "token", value: token)],
            version: "v1"
        )
        switch response.status {
        case 200:
            return (response.json?["valid"] as? Bool) ?? false
        case 404:
            throw .unsupported("NO_REGISTRATION_TOKEN")
        default:
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_TOKEN_HTTP")
        }
    }

    public func requestEmailToken(
        email: String,
        clientSecret: String,
        sendAttempt: Int,
        on server: ServerDetails
    ) async throws(HaloError) -> EmailValidationToken {
        let response = try await api.sendUnauthenticated(
            .post,
            homeserver: server.homeserverURL,
            "register/email/requestToken",
            body: [
                "client_secret": clientSecret,
                "email": email,
                "send_attempt": sendAttempt,
            ]
        )
        switch response.status {
        case 200:
            guard let sid = response.json?["sid"] as? String, !sid.isEmpty else {
                throw .internal(code: "REGISTER_EMAIL_SID")
            }
            return EmailValidationToken(sid: sid, clientSecret: clientSecret, sendAttempt: sendAttempt)
        case 400:
            switch response.json?["errcode"] as? String {
            case "M_THREEPID_IN_USE": throw .invalidInput("EMAIL_IN_USE")
            case "M_INVALID_EMAIL": throw .invalidInput("EMAIL_INVALID")
            default: throw ClientServerAPI.error(status: response.status, code: "REGISTER_EMAIL_HTTP")
            }
        default:
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_EMAIL_HTTP")
        }
    }

    public func submitStage(_ request: RegistrationRequest, on server: ServerDetails) async throws(HaloError) -> RegistrationStepResult {
        var auth: [String: Any] = [
            "session": request.session,
            "type": stageType(request.stageAuth),
        ]
        switch request.stageAuth {
        case .dummy, .terms:
            break
        case .registrationToken(let token):
            auth["token"] = token
        case .emailIdentity(let sid, let clientSecret):
            auth["threepid_creds"] = [
                "sid": sid,
                "client_secret": clientSecret,
            ] as [String: Any]
        }

        let body: [String: Any] = [
            "username": request.username,
            "password": request.password,
            "initial_device_display_name": request.deviceDisplayName,
            "auth": auth,
        ]

        let response = try await api.sendUnauthenticated(
            .post,
            homeserver: server.homeserverURL,
            "register",
            query: [URLQueryItem(name: "kind", value: "user")],
            body: body
        )

        switch response.status {
        case 200:
            guard let json = response.json,
                  let userID = json["user_id"] as? String,
                  let accessToken = json["access_token"] as? String,
                  let deviceID = json["device_id"] as? String else {
                throw .internal(code: "REGISTER_RESPONSE")
            }
            let session = try MatrixSessionPort.makeRegisteredSession(
                accessToken: accessToken,
                refreshToken: json["refresh_token"] as? String,
                userID: userID,
                deviceID: deviceID,
                homeserverURL: server.homeserverURL
            )
            return .completed(session)
        case 401:
            let errcode = response.json?["errcode"] as? String
            if case .registrationToken = request.stageAuth,
               errcode == "M_UNAUTHORIZED" || errcode == "M_FORBIDDEN" {
                throw .invalidInput("REGISTRATION_TOKEN")
            }
            if case .emailIdentity = request.stageAuth, errcode == "M_UNAUTHORIZED" {
                throw .invalidInput("EMAIL_NOT_VERIFIED")
            }
            guard let json = response.json, let challenge = parseChallenge(from: json) else {
                throw ClientServerAPI.error(status: response.status, code: "REGISTER_STAGE_HTTP")
            }
            return .needsStage(challenge)
        case 400:
            throw Self.mapRegisterBadRequest(response.json?["errcode"] as? String)
        case 403:
            throw .forbidden
        default:
            throw ClientServerAPI.error(status: response.status, code: "REGISTER_STAGE_HTTP")
        }
    }

    // MARK: Parsing

    private func stageType(_ auth: RegistrationStageAuth) -> String {
        switch auth {
        case .dummy: RegistrationStage.dummy.stageType
        case .registrationToken: RegistrationStage.registrationToken.stageType
        case .terms: RegistrationStage.terms.stageType
        case .emailIdentity: RegistrationStage.emailIdentity.stageType
        }
    }

    private func parseChallenge(from json: [String: Any]) -> RegistrationChallenge? {
        guard let session = json["session"] as? String, !session.isEmpty else { return nil }
        let completed = (json["completed"] as? [String] ?? []).map(RegistrationStage.init(stageType:))
        let terms = parseTerms(from: json["params"] as? [String: Any])
        let hasValidTerms = !terms.isEmpty
        let rawFlows = json["flows"] as? [[String: Any]] ?? []
        let flows = rawFlows.map { flowDict in
            let stages = (flowDict["stages"] as? [String] ?? []).map { rawStage -> RegistrationStage in
                let parsed = RegistrationStage(stageType: rawStage)
                if parsed == .terms, !hasValidTerms {
                    return .unsupported(rawStage)
                }
                return parsed
            }
            return RegistrationFlow(stages: stages)
        }
        return RegistrationChallenge(session: session, flows: flows, completed: completed, terms: terms)
    }

    private func parseTerms(from params: [String: Any]?) -> [RegistrationTermDocument] {
        guard let termsParams = params?["m.login.terms"] as? [String: Any],
              let policies = termsParams["policies"] as? [String: Any] else { return [] }
        var documents: [RegistrationTermDocument] = []
        for id in policies.keys.sorted() {
            guard let policy = policies[id] as? [String: Any],
                  let version = policy["version"] as? String else { continue }
            let localized = (policy["en"] as? [String: Any])
                ?? policies[id].flatMap { _ in
                    policy.compactMap { key, value -> [String: Any]? in
                        key == "version" ? nil : (value as? [String: Any])
                    }.first
                }
            guard let entry = localized,
                  let name = entry["name"] as? String,
                  let urlText = entry["url"] as? String,
                  let safeURL = AccountPageAddress.url(urlText, allowsLocalHTTP: allowsLocalHTTP) else { continue }
            documents.append(RegistrationTermDocument(id: id, name: name, version: version, url: safeURL))
        }
        return documents
    }

    private static func mapRegisterBadRequest(_ errcode: String?) -> HaloError {
        switch errcode {
        case "M_USER_IN_USE": .invalidInput("USERNAME_TAKEN")
        case "M_INVALID_USERNAME", "M_EXCLUSIVE": .invalidInput("USERNAME_INVALID")
        case "M_WEAK_PASSWORD", "M_PASSWORD_TOO_SHORT", "M_PASSWORD_NO_DIGIT", "M_PASSWORD_NO_UPPERCASE",
             "M_PASSWORD_NO_LOWERCASE", "M_PASSWORD_NO_SYMBOL", "M_PASSWORD_IN_DICTIONARY":
            .invalidInput("NEW_PASSWORD")
        default: .internal(code: "REGISTER_HTTP")
        }
    }
}
