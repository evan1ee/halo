import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// An in-memory homeserver directory and account table implementing `SessionPort`.
public final class FakeSessionPort: SessionPort {
    public struct Account: Sendable {
        public let localpart: String
        public let password: String
        public init(localpart: String, password: String) {
            self.localpart = localpart
            self.password = password
        }
    }

    private struct State {
        var servers: [String: ServerDetails] = [:]
        var accounts: [String: Account] = [:]
        var revokedTokens: Set<Data> = []
        var softLoggedOutTokens: Set<Data> = []
        var issuedTokens = 0
        var nextError: [String: HaloError] = [:]
        var loginDetailsDelay: Duration?
        var loginDetailsIgnoresCancellation = false
        var continuations: [UUID: AsyncStream<SessionEvent>.Continuation] = [:]
        var calls: [String] = []
        var restoreDelay: Duration?
        var logoutDelay: Duration?
        var restoreGates: [CheckedContinuation<Void, Never>] = []
        var waitForRestoreGate = false
        var pendingOAuthServer: ServerDetails?
        var qr: QRAttempt?
    }

    private struct QRAttempt {
        let onStep: @Sendable (QRSignInStep) -> Void
        let end: CheckedContinuation<Result<StoredSession, HaloError>, Never>
    }

    private let state = Mutex(State())

    public init() {}

    // MARK: Scripting

    /// Makes `server` (a server name, URL or user ID) resolve to `details`.
    public func addServer(_ server: String, _ details: ServerDetails) { state.withLock { $0.servers[server] = details } }
    public func addAccount(_ account: Account) { state.withLock { $0.accounts[account.localpart] = account } }
    /// The next call of `method` (`loginDetails`, `loginPassword`, `restore`, `logout`) throws `error`.
    public func failNext(_ method: String, with error: HaloError) { state.withLock { $0.nextError[method] = error } }
    /// The server rejects this session from now on, as after "sign out all other devices".
    public func revoke(_ session: StoredSession, soft: Bool) {
        state.withLock { state in
            if soft { _ = state.softLoggedOutTokens.insert(session.payload) } else { _ = state.revokedTokens.insert(session.payload) }
        }
    }
    /// Delivers an SDK-originated event to every `sessionUpdates()` subscriber.
    public func send(_ event: SessionEvent) {
        for continuation in state.withLock({ Array($0.continuations.values) }) { continuation.yield(event) }
    }
    /// The port methods called so far, in order.
    public var calls: [String] { state.withLock { $0.calls } }

    // MARK: SessionPort

    /// `loginDetails` takes this long before it answers (a host that is slow or never answers). The SDK's lookup doesn't stop
    /// when its Swift task is cancelled: `ignoringCancellation` behaves like it.
    public func delayLoginDetails(by delay: Duration, ignoringCancellation: Bool = false) {
        state.withLock { $0.loginDetailsDelay = delay; $0.loginDetailsIgnoresCancellation = ignoringCancellation }
    }

    /// `restore` takes this long before it answers (an unreachable homeserver).
    public func delayRestore(by delay: Duration) { state.withLock { $0.restoreDelay = delay } }

    /// `logout` takes this long before it answers (a phone that is offline: the SDK keeps retrying).
    public func delayLogout(by delay: Duration) { state.withLock { $0.logoutDelay = delay } }

    /// Holds `restore` until `releaseRestore()` is called (deterministic testing of late-completing restores).
    public func holdRestore() { state.withLock { $0.waitForRestoreGate = true } }
    public func releaseRestore() {
        let gates = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.waitForRestoreGate = false
            defer { state.restoreGates.removeAll() }
            return state.restoreGates
        }
        for gate in gates { gate.resume() }
    }

    public func loginDetails(server: String) async throws(HaloError) -> ServerDetails {
        try begin("loginDetails")
        let (delay, ignoresCancellation) = state.withLock { ($0.loginDetailsDelay, $0.loginDetailsIgnoresCancellation) }
        if let delay {
            if ignoresCancellation {
                await Task { try? await Task.sleep(for: delay) }.value  // an unstructured task: cancelling the caller doesn't reach it
            } else {
                try? await Task.sleep(for: delay)
            }
        }
        guard let details = state.withLock({ $0.servers[server] }) else { throw .notFound }
        return details
    }

    public func loginPassword(_ credentials: PasswordCredentials, on server: ServerDetails) async throws(HaloError) -> StoredSession {
        try begin("loginPassword")
        guard server.supportsPassword else { throw .unsupported("NO_PASSWORD_LOGIN") }
        let token: Data? = state.withLock { state in
            guard state.accounts[credentials.username]?.password == credentials.password else { return nil }
            state.issuedTokens += 1
            return Data("token-\(state.issuedTokens)".utf8)
        }
        guard let token else { throw .unauthorized(soft: false) }
        let host = server.homeserverURL.host() ?? "localhost"
        return StoredSession(
            userID: try UserID("@\(credentials.username):\(host)"),
            deviceID: try DeviceID("FAKEDEVICE\(token.count)"),
            payload: token
        )
    }

    public func oauthURL(on server: ServerDetails) async throws(HaloError) -> URL {
        try await oauthURL(on: server, createAccount: false)
    }

    public func oauthURL(on server: ServerDetails, createAccount: Bool) async throws(HaloError) -> URL {
        try begin(createAccount ? "oauthRegistrationURL" : "oauthURL")
        guard server.supportsOIDC else { throw .unsupported(createAccount ? "NO_OIDC_REGISTRATION" : "NO_OIDC_LOGIN") }
        state.withLock { $0.pendingOAuthServer = server }
        let prompt = createAccount ? "&prompt=create" : ""
        guard let url = URL(string: "\(server.homeserverURL.absoluteString)/oauth/authorize?client_id=halo\(prompt)") else {
            throw .internal(code: "OAUTH_URL")
        }
        return url
    }

    public func completeOAuth(callbackURL: URL) async throws(HaloError) -> StoredSession {
        try begin("completeOAuth")
        let (server, token) = state.withLock { state -> (ServerDetails?, Data) in
            let s = state.pendingOAuthServer
            state.pendingOAuthServer = nil
            state.issuedTokens += 1
            return (s, Data("oauth-token-\(state.issuedTokens)".utf8))
        }
        guard let server else { throw .invalidInput("NO_PENDING_OAUTH") }
        guard callbackURL.absoluteString.contains("code=") else { throw .unauthorized(soft: false) }
        let host = server.homeserverURL.host() ?? "localhost"
        let user = state.withLock { $0.accounts.keys.sorted().first } ?? "oidcuser"
        return StoredSession(
            userID: try UserID("@\(user):\(host)"),
            deviceID: try DeviceID("OIDCDEVICE\(token.count)"),
            payload: token
        )
    }

    public func abortOAuth() async {
        state.withLock {
            $0.calls.append("abortOAuth")
            $0.pendingOAuthServer = nil
        }
    }

    public func restore(_ session: StoredSession) async throws(HaloError) {
        try begin("restore")
        if let delay = state.withLock({ $0.restoreDelay }) { try? await Task.sleep(for: delay) }
        if state.withLock({ $0.waitForRestoreGate }) {
            await withCheckedContinuation { continuation in
                let shouldResumeNow = state.withLock { state -> Bool in
                    if state.waitForRestoreGate {
                        state.restoreGates.append(continuation)
                        return false
                    }
                    return true
                }
                if shouldResumeNow { continuation.resume() }
            }
        }
        let (revoked, soft) = state.withLock { ($0.revokedTokens.contains(session.payload), $0.softLoggedOutTokens.contains(session.payload)) }
        if revoked { throw .unauthorized(soft: false) }
        if soft { throw .unauthorized(soft: true) }
    }

    public func logout() async throws(HaloError) {
        try begin("logout")
        if let delay = state.withLock({ $0.logoutDelay }) {
            await Task { try? await Task.sleep(for: delay) }.value  // like the SDK's request, cancelling the caller doesn't end it
        }
    }

    // MARK: QR sign-in: the test plays the other device

    public func signInWithQR(
        _ method: QRSignInMethod, on server: ServerDetails?, onStep: @escaping @Sendable (QRSignInStep) -> Void
    ) async throws(HaloError) -> StoredSession {
        try begin("signInWithQR")
        return try await withCheckedContinuation { end in
            state.withLock { $0.qr = QRAttempt(onStep: onStep, end: end) }
        }.get()
    }

    /// Whether an attempt waits for the other device.
    public var isWaitingForQR: Bool { state.withLock { $0.qr != nil } }
    public func reportQR(_ step: QRSignInStep) { state.withLock { $0.qr }?.onStep(step) }
    /// Ends the attempt: signed in, or failed.
    public func endQR(_ result: Result<StoredSession, HaloError>) {
        let attempt = state.withLock { state in
            defer { state.qr = nil }
            return state.qr
        }
        attempt?.end.resume(returning: result)
    }

    public func submitQRSignInDigits(_ digits: UInt8) async throws(HaloError) { try begin("submitQRSignInDigits(\(digits))") }

    public func cancelQRSignIn() async {
        state.withLock { $0.calls.append("cancelQRSignIn") }
        endQR(.failure(.cancelled))
    }

    public func purgeLocalSession() async {
        state.withLock { $0.calls.append("purgeLocalSession") }
    }

    public func sessionUpdates() -> AsyncStream<SessionEvent> {
        let (stream, continuation) = AsyncStream<SessionEvent>.makeStream()
        let id = UUID()
        state.withLock { $0.continuations[id] = continuation }
        continuation.onTermination = { [weak self] _ in self?.state.withLock { _ = $0.continuations.removeValue(forKey: id) } }
        return stream
    }

    private func begin(_ method: String) throws(HaloError) {
        let error: HaloError? = state.withLock { state in
            state.calls.append(method)
            return state.nextError.removeValue(forKey: method)
        }
        if let error { throw error }
    }
}
