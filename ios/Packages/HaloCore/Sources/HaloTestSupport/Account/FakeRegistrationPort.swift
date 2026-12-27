import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// Configurable in-memory `RegistrationPort` for unit tests.
public final class FakeRegistrationPort: RegistrationPort {
    private struct State {
        var probeResult: RegistrationProbe = .disabled
        var probeError: HaloError?
        var usernameAvailable: Bool = true
        var usernameError: HaloError?
        var tokenValid: Bool = true
        var tokenError: HaloError?
        var emailToken = EmailValidationToken(sid: "sid-1", clientSecret: "secret-1", sendAttempt: 1)
        var emailError: HaloError?
        var stepResults: [RegistrationStepResult] = []
        var stepError: HaloError?
        var submittedRequests: [RegistrationRequest] = []
        var checkedUsernames: [String] = []
        var checkedTokens: [String] = []
        var requestedEmails: [(email: String, clientSecret: String, sendAttempt: Int)] = []
    }

    private let state = Mutex(State())

    public init() {}

    public func setProbeResult(_ result: RegistrationProbe) {
        state.withLock { $0.probeResult = result; $0.probeError = nil }
    }

    public func setProbeError(_ error: HaloError?) {
        state.withLock { $0.probeError = error }
    }

    public func setUsernameAvailable(_ available: Bool, error: HaloError? = nil) {
        state.withLock { $0.usernameAvailable = available; $0.usernameError = error }
    }

    public func setTokenValid(_ valid: Bool, error: HaloError? = nil) {
        state.withLock { $0.tokenValid = valid; $0.tokenError = error }
    }

    public func setEmailToken(_ token: EmailValidationToken, error: HaloError? = nil) {
        state.withLock { $0.emailToken = token; $0.emailError = error }
    }

    public func enqueueStepResult(_ result: RegistrationStepResult) {
        state.withLock { $0.stepResults.append(result) }
    }

    public func setStepError(_ error: HaloError?) {
        state.withLock { $0.stepError = error }
    }

    public var submittedRequests: [RegistrationRequest] { state.withLock { $0.submittedRequests } }
    public var checkedUsernames: [String] { state.withLock { $0.checkedUsernames } }
    public var checkedTokens: [String] { state.withLock { $0.checkedTokens } }
    public var requestedEmails: [(email: String, clientSecret: String, sendAttempt: Int)] { state.withLock { $0.requestedEmails } }

    public func probe(on server: ServerDetails) async throws(HaloError) -> RegistrationProbe {
        let (result, error) = state.withLock { ($0.probeResult, $0.probeError) }
        if let error { throw error }
        return result
    }

    public func isUsernameAvailable(_ username: String, on server: ServerDetails) async throws(HaloError) -> Bool {
        let (available, error) = state.withLock { state -> (Bool, HaloError?) in
            state.checkedUsernames.append(username)
            return (state.usernameAvailable, state.usernameError)
        }
        if let error { throw error }
        return available
    }

    public func isRegistrationTokenValid(_ token: String, on server: ServerDetails) async throws(HaloError) -> Bool {
        let (valid, error) = state.withLock { state -> (Bool, HaloError?) in
            state.checkedTokens.append(token)
            return (state.tokenValid, state.tokenError)
        }
        if let error { throw error }
        return valid
    }

    public func requestEmailToken(
        email: String,
        clientSecret: String,
        sendAttempt: Int,
        on server: ServerDetails
    ) async throws(HaloError) -> EmailValidationToken {
        let (token, error) = state.withLock { state -> (EmailValidationToken, HaloError?) in
            state.requestedEmails.append((email: email, clientSecret: clientSecret, sendAttempt: sendAttempt))
            return (state.emailToken, state.emailError)
        }
        if let error { throw error }
        return token
    }

    public func submitStage(_ request: RegistrationRequest, on server: ServerDetails) async throws(HaloError) -> RegistrationStepResult {
        let (result, error) = state.withLock { state -> (RegistrationStepResult?, HaloError?) in
            state.submittedRequests.append(request)
            if let error = state.stepError {
                state.stepError = nil
                return (nil, error)
            }
            let next = state.stepResults.isEmpty ? nil : state.stepResults.removeFirst()
            return (next, nil)
        }
        if let error { throw error }
        if let result { return result }
        let host = server.homeserverURL.host() ?? "example.org"
        return .completed(StoredSession(
            userID: try UserID("@\(request.username):\(host)"),
            deviceID: try DeviceID("REGDEV1"),
            payload: Data("reg-token".utf8)
        ))
    }
}
