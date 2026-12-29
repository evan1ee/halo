import Foundation
import HaloDomain
import HaloFoundation

/// Sign-in, session restore and sign-out. Owns the persisted session in the Keychain.
public actor SessionCoordinator {
    public enum State: Sendable, Equatable {
        case launching
        /// No session. `failure` explains why, if the last attempt failed.
        case signedOut(failure: HaloError?)
        case discovering
        case choosingMethod(ServerDetails, failure: HaloError?)
        case authenticating(ServerDetails)
        /// Signing in with a QR code. `server` is the one chosen before, if any: cancelling goes back to it.
        case linking(QRSignInStep, server: ServerDetails?)
        case restoring
        /// The stored session couldn't be restored for a reason that may pass (Keychain locked,
        /// storage error). The session is kept; `retryRestore()` tries again.
        case restoreFailed(HaloError)
        case ready(UserID)
        /// The server rejected the token; local data is kept.
        case softLoggedOut(UserID)
        case signingOut
    }

    public private(set) var state: State = .launching {
        didSet {
            guard state != oldValue else { return }
            // The screen says what happened in plain words; the code stays here.
            switch state {
            case .signedOut(let failure?), .restoreFailed(let failure), .choosingMethod(_, let failure?), .linking(.failed(let failure), _):
                log?.warning("sign-in or restore failed", error: failure)
            default: break
            }
            broadcaster.publish(state)
        }
    }

    /// The last failure of work the user didn't start (persisting refreshed tokens). Shown as a
    /// banner by the UI; cleared by the next successful write.
    public private(set) var lastBackgroundFailure: HaloError?

    private let port: any SessionPort
    private let keychain: any KeychainPort
    /// The account this coordinator restores and signs out (ADR-0031); `nil` until a sign-in on an install without one,
    /// when only the legacy item can say who it is.
    public private(set) var account: AccountID?
    /// Accounts already on the device (ADR-0031): a sign-in to one of them is undone before its session is written, so the
    /// new device's tokens never replace the existing account's.
    private var excludedAccounts: Set<AccountID> = []
    /// Whether this account is also written to the legacy item, for an older build after a downgrade: the active one.
    private var mirrorsLegacy = true
    private let deviceDisplayName: String
    private let log: HaloLog?
    private var beforeSignOut: (@Sendable () async -> Void)?
    private var broadcaster = SnapshotBroadcaster<State>()
    private var updatesTask: Task<Void, Never>?
    private var sessionGeneration: UInt64 = 0
    /// Counts QR attempts, so what an older one still reports is ignored.
    private var qrAttempt = 0
    /// The attempt succeeded and its session is being stored: too late to cancel.
    private var isStoringQRSession = false
    /// At most one `port.restore` in flight at a time: a timeout leaves it tracked so `retryRestore()` awaits
    /// the same call instead of building a second SDK client on the same store, and a late completion adopts cleanly
    /// if the user is still on `.restoreFailed` or is discarded if the user signed out.
    /// `applied` ends when the result has been acted on, also for a result that arrives after `start()` gave up waiting.
    private var inFlightRestore: (generation: UInt64, task: Task<Result<Void, HaloError>, Never>, applied: Task<Void, Never>)?

    /// How long looking up a homeserver may take. Without a limit a host that never answers (for example `localhost:8008` over
    /// HTTPS against a plain-HTTP server) leaves the sign-in screen spinning forever.
    private let discoveryTimeout: Duration
    private let restoreTimeout: Duration
    /// How long each server step of sign-out may take. Longer than the second `SessionPort.logout` may spend stopping
    /// sync, so it has let go of its session by the time the sign-in screen shows.
    private let signOutTimeout: Duration

    public init(port: any SessionPort, keychain: any KeychainPort, deviceDisplayName: String = "Halo (iPhone)", discoveryTimeout: Duration = .seconds(20), restoreTimeout: Duration = .seconds(30), signOutTimeout: Duration = .seconds(2), account: AccountID? = nil, log: HaloLog? = nil) {  // l10n:exempt: device name stored on the server
        self.log = log
        self.account = account
        self.discoveryTimeout = discoveryTimeout
        self.restoreTimeout = restoreTimeout
        self.signOutTimeout = signOutTimeout
        self.port = port
        self.keychain = keychain
        self.deviceDisplayName = deviceDisplayName
    }

    deinit {
        updatesTask?.cancel()
    }

    /// Work to do while the session is still valid, right before signing out (removing the pusher). It must not throw.
    public func setBeforeSignOut(_ hook: @escaping @Sendable () async -> Void) { beforeSignOut = hook }

    /// The current state, then its changes. Latest value wins: a subscriber that reads slowly may
    /// skip intermediate states, never the newest one.
    public func states() -> AsyncStream<State> {
        broadcaster.subscribe(current: state)
    }

    /// Restores the stored session, if any. Call once at launch.
    public func start() async {
        guard state == .launching else { return }
        await restoreStoredSession()
    }

    /// Starts at the sign-in screen without restoring anything: adding another account (ADR-0031). The legacy session item
    /// belongs to an account already on the device, so it must not be restored here.
    public func startNewAccount() {
        guard state == .launching, account == nil else { return }
        state = .signedOut(failure: nil)
    }

    public func retryRestore() async {
        guard case .restoreFailed = state else { return }
        await restoreStoredSession()
    }

    /// Returns from choosing a login method back to entering a different homeserver.
    public func changeServer() {
        guard case .choosingMethod = state else { return }
        state = .signedOut(failure: nil)
    }

    /// Looks up the homeserver for a server name, URL or user ID.
    public func discover(server: String) async {
        switch state {
        case .signedOut, .choosingMethod: break
        default: return
        }
        let server = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !server.isEmpty else {
            state = .signedOut(failure: .invalidInput("SERVER_EMPTY"))
            return
        }
        state = .discovering
        do {
            let details = try await withTimeout { () async throws(HaloError) -> ServerDetails in try await self.port.loginDetails(server: server) }
            // Native sliding sync is not required since Halo runs classic /sync.
            if !details.supportsPassword && !details.supportsOIDC {
                state = .signedOut(failure: .unsupported("NO_LOGIN_METHOD"))
            } else {
                state = .choosingMethod(details, failure: nil)
            }
        } catch {
            state = .signedOut(failure: error)
        }
    }

    /// Runs `operation`, giving up with a retryable network error after `discoveryTimeout`. The SDK's call doesn't stop when
    /// its task is cancelled, so it can't be a child of a task group (the group would wait for it): its late answer is ignored.
    private func withTimeout(_ operation: @escaping @Sendable () async throws(HaloError) -> ServerDetails) async throws(HaloError) -> ServerDetails {
        let task = Task<Result<ServerDetails, HaloError>, Never> {
            do throws(HaloError) { return .success(try await operation()) } catch { return .failure(error) }
        }
        guard let result = await answer(of: task, within: discoveryTimeout) else {
            task.cancel()
            throw .network(retryable: true)
        }
        return try result.get()
    }

    /// Native password login. Ignored unless a server has been chosen, so a second tap while
    /// signing in does nothing.
    public func loginPassword(username: String, password: String) async {
        guard case .choosingMethod(let details, _) = state else { return }
        guard details.supportsPassword else {
            state = .choosingMethod(details, failure: .unsupported("NO_PASSWORD_LOGIN"))
            return
        }
        state = .authenticating(details)
        let credentials = PasswordCredentials(username: username, password: password, deviceDisplayName: deviceDisplayName)
        let session: StoredSession
        do {
            session = try await port.loginPassword(credentials, on: details)
        } catch {
            state = .choosingMethod(details, failure: error)
            return
        }
        if await refuseIfAlreadyAdded(session, details: details) { return }
        do {
            try await persist(session)
        } catch {
            // Without a persisted session the app couldn't restore this device after a relaunch,
            // so sign it out again instead of leaving an orphaned device on the server. Best-effort:
            // the user already sees the persistence failure, a logout failure adds nothing.
            try? await port.logout()  // best-effort: cleanup of a session nobody uses; the local data is removed regardless
            state = .choosingMethod(details, failure: error)
            return
        }
        sessionGeneration &+= 1
        becomeReady(session.userID)
    }

    /// Starts an OIDC / OAuth 2.0 login flow on the selected server and returns the authorization URL to open in
    /// `ASWebAuthenticationSession`.
    public func beginOAuth() async -> URL? {
        guard case .choosingMethod(let details, _) = state else { return nil }
        guard details.supportsOIDC else {
            state = .choosingMethod(details, failure: .unsupported("NO_OIDC_LOGIN"))
            return nil
        }
        state = .authenticating(details)
        do {
            return try await port.oauthURL(on: details)
        } catch {
            state = .choosingMethod(details, failure: error)
            return nil
        }
    }

    /// Starts an OIDC / OAuth 2.0 account-creation flow on the selected server and returns the authorization URL.
    public func beginOAuthRegistration() async -> URL? {
        guard case .choosingMethod(let details, _) = state else { return nil }
        guard details.supportsOIDC else {
            state = .choosingMethod(details, failure: .unsupported("NO_OIDC_REGISTRATION"))
            return nil
        }
        state = .authenticating(details)
        do {
            return try await port.oauthURL(on: details, createAccount: true)
        } catch {
            state = .choosingMethod(details, failure: error)
            return nil
        }
    }

    /// Restores and persists a session returned by password UIAA registration, transitioning to `.ready`.
    public func adoptRegisteredSession(_ session: StoredSession) async -> HaloError? {
        guard case .choosingMethod(let details, _) = state else { return .internal(code: "INVALID_STATE") }
        if excludedAccounts.contains(session.userID) {
            return .unsupported("ACCOUNT_ALREADY_ADDED")
        }
        state = .authenticating(details)
        do {
            try await port.restore(session)
        } catch {
            state = .choosingMethod(details, failure: nil)
            return error
        }
        do {
            try await persist(session)
        } catch {
            try? await port.logout()  // best-effort: cleanup of unpersisted session
            state = .choosingMethod(details, failure: nil)
            return error
        }
        sessionGeneration &+= 1
        becomeReady(session.userID)
        return nil
    }

    public func completeOAuth(callbackURL: URL) async {
        guard case .authenticating(let details) = state else { return }
        let session: StoredSession
        do {
            session = try await port.completeOAuth(callbackURL: callbackURL)
        } catch {
            state = .choosingMethod(details, failure: error)
            return
        }
        if await refuseIfAlreadyAdded(session, details: details) { return }
        do {
            try await persist(session)
        } catch {
            try? await port.logout()  // best-effort: cleanup of a session nobody uses; the local data is removed regardless
            state = .choosingMethod(details, failure: error)
            return
        }
        sessionGeneration &+= 1
        becomeReady(session.userID)
    }

    /// Cancels an in-progress OIDC / OAuth 2.0 login flow (for example when the user dismisses the web sheet).
    public func cancelOAuth() async {
        guard case .authenticating(let details) = state else { return }
        await port.abortOAuth()
        state = .choosingMethod(details, failure: nil)
    }

    // MARK: QR sign-in

    /// Signs in with a QR code, shown here (only after a server was chosen) or scanned. `.ready` only once this device is verified
    /// and its session is stored; a failure stays in `.linking(.failed)` until the person tries again or cancels.
    public func signInWithQR(_ method: QRSignInMethod) async {
        let server: ServerDetails?
        switch state {
        case .signedOut: server = nil
        case .choosingMethod(let details, _): server = details
        case .linking(.failed, let details): server = details
        default: return
        }
        if method == .show, server?.supportsQRSignIn != true {
            state = .linking(.failed(.unsupported("QR_SIGN_IN")), server: server)
            return
        }
        qrAttempt += 1
        let attempt = qrAttempt
        state = .linking(.starting, server: server)
        let (steps, continuation) = AsyncStream<QRSignInStep>.makeStream()
        let reports = Task { for await step in steps { self.reportQR(step, attempt: attempt) } }
        let result: Result<StoredSession, HaloError>
        do { result = .success(try await port.signInWithQR(method, on: server) { continuation.yield($0) }) } catch { result = .failure(error) }
        continuation.finish()
        await reports.value
        switch result {
        case .success(let session) where attempt == qrAttempt:
            await storeQRSession(session, server: server)
        case .success:
            try? await port.logout()  // best-effort: cancelled in the moment it succeeded; nobody uses this session
        case .failure(let error):
            if attempt == qrAttempt { state = .linking(.failed(error), server: server) }
        }
    }

    public func submitQRDigits(_ text: String) async {
        guard case .linking(.enteringDigits, let server) = state, let digits = QRCheckDigits.value(text) else { return }
        let attempt = qrAttempt
        state = .linking(.checkingDigits, server: server)
        do { try await port.submitQRSignInDigits(digits) } catch {
            // The attempt itself reports wrong digits; a send that fails has none left to do so.
            guard attempt == qrAttempt, case .linking(let step, _) = state, !step.isFinal else { return }
            qrAttempt += 1
            state = .linking(.failed(error), server: server)
            await port.cancelQRSignIn()
        }
    }

    /// Leaves the QR sign-in for the screen it was started from. The port signs a device out that already got access.
    public func cancelQRSignIn() async {
        guard case .linking(let step, let server) = state, !isStoringQRSession else { return }
        qrAttempt += 1
        state = server.map { .choosingMethod($0, failure: nil) } ?? .signedOut(failure: nil)
        if !step.isFinal { await port.cancelQRSignIn() }
    }

    private func reportQR(_ step: QRSignInStep, attempt: Int) {
        guard attempt == qrAttempt, case .linking(let current, let server) = state, !current.isFinal, !step.isFinal else { return }
        state = .linking(step, server: server)
    }

    private func storeQRSession(_ session: StoredSession, server: ServerDetails?) async {
        isStoringQRSession = true
        defer { isStoringQRSession = false }
        var failure: HaloError?
        if excludedAccounts.contains(session.userID) {
            failure = .unsupported("ACCOUNT_ALREADY_ADDED")
        } else {
            do { try await persist(session) } catch { failure = error }
        }
        if let failure {
            try? await port.logout()  // best-effort: removes the device nobody can use; the local data is removed regardless
            state = .linking(.failed(failure), server: server)
            return
        }
        sessionGeneration &+= 1
        becomeReady(session.userID)
    }

    /// The accounts a sign-in here may not add again (adding an account, ADR-0031).
    public func setExcludedAccounts(_ accounts: Set<AccountID>) { excludedAccounts = accounts }

    /// Makes this account the one written to the legacy session item too (the active account), or stops it.
    public func setMirrorsLegacy(_ mirrors: Bool) async {
        mirrorsLegacy = mirrors
        guard mirrors, let account, let data = try? await keychain.read(.accountSession(account)) else { return }  // best-effort: the mirror only serves an older build
        try? await keychain.write(data, for: .session)  // best-effort: the mirror only serves an older build
    }

    /// Signs out on the server and removes the stored session. Local data is
    /// removed even if the server can't be reached; that failure is reported in `.signedOut`.
    ///
    /// Nobody waits long on an unreachable server: after `signOutTimeout` each server step is left running and
    /// sign-out goes on. Offline, the server may keep listing the session.
    public func logout() async {
        switch state {
        case .ready, .softLoggedOut, .restoreFailed: break
        default: return
        }
        sessionGeneration &+= 1
        state = .signingOut
        stopObservingUpdates()
        // Neither step stops when cancelled, so neither is cancelled: each is raced against the limit.
        if let beforeSignOut { _ = await answer(of: Task { await beforeSignOut() }, within: signOutTimeout) }
        var failure = await logoutOnServer()
        do { try await deleteStoredSession() } catch { failure = failure ?? error }
        state = .signedOut(failure: failure)
    }

    /// Completes local cleanup after the server has already deactivated the account (no server logout request is sent).
    public func completeDeactivation() async {
        switch state {
        case .ready, .softLoggedOut: break
        default: return
        }
        sessionGeneration &+= 1
        state = .signingOut
        stopObservingUpdates()
        if let beforeSignOut { _ = await answer(of: Task { await beforeSignOut() }, within: signOutTimeout) }
        await port.purgeLocalSession()
        try? await deleteStoredSession()  // best-effort: removes deactivated session from Keychain
        state = .signedOut(failure: nil)
    }

    // MARK: Private

    /// Signs out the device a sign-in just made when its account is already on this device; nothing is written.
    private func refuseIfAlreadyAdded(_ session: StoredSession, details: ServerDetails) async -> Bool {
        guard excludedAccounts.contains(session.userID) else { return false }
        try? await port.logout()  // best-effort: removes the extra device and its new store; the existing account is untouched
        state = .choosingMethod(details, failure: .unsupported("ACCOUNT_ALREADY_ADDED"))
        return true
    }

    private func logoutOnServer() async -> HaloError? {
        let port = self.port
        let request = Task<HaloError?, Never> {
            do throws(HaloError) {
                try await port.logout()
                return nil
            } catch {
                return error
            }
        }
        guard let failure = await answer(of: request, within: signOutTimeout) else { return .network(retryable: true) }
        return failure
    }

    private func restoreStoredSession() async {
        state = .restoring
        let generation: UInt64
        let task: Task<Result<Void, HaloError>, Never>
        let applied: Task<Void, Never>
        if let existing = inFlightRestore, existing.generation == sessionGeneration {
            (generation, task, applied) = existing
        } else {
            let session: StoredSession
            do {
                guard let found = try await readStoredSession() else {
                    state = .signedOut(failure: nil)
                    return
                }
                session = found
            } catch {
                state = error == .storage(.corrupted) ? .signedOut(failure: error) : .restoreFailed(error)
                return
            }
            sessionGeneration &+= 1
            generation = sessionGeneration
            let port = self.port
            task = Task<Result<Void, HaloError>, Never> {
                do throws(HaloError) {
                    try await port.restore(session)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            }
            applied = Task { [weak self, generation, task] in
                let result = await task.value
                await self?.applyRestoreResult(generation: generation, session: session, result: result)
            }
            inFlightRestore = (generation, task, applied)
        }
        if await answer(of: task, within: restoreTimeout) != nil {
            await applied.value
        } else if inFlightRestore?.generation == generation, sessionGeneration == generation {
            state = .restoreFailed(.network(retryable: true))
        }
    }

    private func applyRestoreResult(generation: UInt64, session: StoredSession, result: Result<Void, HaloError>) async {
        guard inFlightRestore?.generation == generation else { return }
        inFlightRestore = nil
        guard sessionGeneration == generation else {
            // The user signed out (or started another session) while the restore was still in flight.
            if case .success = result { try? await port.logout() }  // best-effort: cleanup of a session nobody uses; the local data is removed regardless
            return
        }
        switch state {
        case .restoring, .restoreFailed: break
        default: return
        }
        switch result {
        case .success:
            becomeReady(session.userID)
        case .failure(.unauthorized(soft: true)):
            state = .softLoggedOut(session.userID)
        case .failure(.unauthorized(soft: false)):
            await forgetSession(reason: .unauthorized(soft: false))
        case .failure(let error):
            state = .restoreFailed(error)
        }
    }

    /// Waits up to `timeout` for `task` to finish; returns `nil` if it is still in flight when the timeout fires.
    private func answer<Value: Sendable>(of task: Task<Value, Never>, within timeout: Duration) async -> Value? {
        await withCheckedContinuation { continuation in
            let once = ResumeOnce(continuation)
            let timer = Task {
                // Cancelled means the work finished first: it must answer, not the timer (`start()` read that as a timeout).
                do { try await Task.sleep(for: timeout) } catch { return }
                once.resume(nil)
            }
            Task {
                let result = await task.value
                timer.cancel()
                once.resume(result)
            }
        }
    }

    private func becomeReady(_ user: UserID) {
        state = .ready(user)
        let updates = port.sessionUpdates()
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await event in updates {
                await self?.handle(event)
            }
        }
    }

    private func handle(_ event: SessionEvent) async {
        switch event {
        case .tokensRefreshed(let session):
            do {
                try await persist(session)
                lastBackgroundFailure = nil
            } catch {
                lastBackgroundFailure = error
            }
        case .softLoggedOut:
            if case .ready(let user) = state { state = .softLoggedOut(user) }
        case .loggedOut:
            stopObservingUpdates()
            await forgetSession(reason: .unauthorized(soft: false))
        }
    }

    private func forgetSession(reason: HaloError) async {
        do {
            try await deleteStoredSession()
            state = .signedOut(failure: reason)
        } catch {
            state = .signedOut(failure: error)
        }
    }

    private func stopObservingUpdates() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    private func persist(_ session: StoredSession) async throws(HaloError) {
        let data: Data
        do { data = try JSONEncoder().encode(session) } catch { throw .internal(code: "SESSION_ENCODE") }
        for item in SessionKeychainRule.writeItems(for: session, mirrorsLegacy: mirrorsLegacy) {
            try await keychain.write(data, for: item)
        }
        account = session.userID
    }

    /// The account's session: its own item, else the legacy one if it is the same account (an install from before
    /// ADR-0031), which is then copied to the account's own item. `.storage(.corrupted)` when an item exists but none decodes.
    private func readStoredSession() async throws(HaloError) -> StoredSession? {
        var corrupted = false
        for item in SessionKeychainRule.readOrder(account: account) {
            guard let data = try await keychain.read(item) else { continue }
            guard let session = SessionKeychainRule.decode(data) else { corrupted = true; continue }
            guard SessionKeychainRule.accepts(session, account: account) else { continue }
            if item == .session {
                // Legacy migration: the legacy item stays; a failed copy is retried at the next restore.
                try? await keychain.write(data, for: .accountSession(session.userID))  // best-effort: retried at the next launch
            }
            account = session.userID
            return session
        }
        if corrupted { throw .storage(.corrupted) }
        return nil
    }

    /// Deletes the account's session item, and the legacy item when it holds this account (never another one's).
    private func deleteStoredSession() async throws(HaloError) {
        guard let account else {
            try await keychain.delete(.session)
            return
        }
        try await keychain.delete(.accountSession(account))
        let legacyData = try await keychain.read(.session)
        let legacy = legacyData.flatMap(SessionKeychainRule.decode)
        if (legacyData != nil && legacy == nil) || SessionKeychainRule.deletesLegacy(holding: legacy, account: account) {
            try await keychain.delete(.session)
        }
    }
}

/// Resumes a continuation exactly once; later calls are ignored.
/// `@unchecked Sendable` justification: the only mutable state (`continuation`) is
/// exclusively guarded by `lock` (`NSLock`), taken and cleared atomically before resuming outside the lock.
private final class ResumeOnce<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Never>?

    init(_ continuation: CheckedContinuation<Value, Never>) { self.continuation = continuation }

    func resume(_ value: Value) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
