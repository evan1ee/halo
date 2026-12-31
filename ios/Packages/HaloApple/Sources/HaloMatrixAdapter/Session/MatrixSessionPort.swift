import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `SessionPort` over the SDK `Client`.
///
/// The persisted `StoredSession.payload` is a JSON `SessionPayload`: the SDK session, the per-login
/// store directory and the SDK store passphrase. It lives only in the Keychain (written by the caller).
public actor MatrixSessionPort: SessionPort {
    struct SessionPayload: Codable {
        var accessToken: String
        var refreshToken: String?
        var userID: String
        var deviceID: String
        var homeserverURL: String
        var oauthData: String?
        var storeID: String
        var passphrase: String
    }

    private let baseDirectory: URL
    private let holderName: String
    private let sendsMessages: Bool
    /// Measurements switch automatic back-pagination off to see its cost; the app always has it.
    private let backPaginates: Bool
    /// MSC4268 history sharing on invite (experimental in the SDK). Strictly test-only (`#if DEBUG`); never enabled in
    /// production because enabling it breaks encrypted sends from unverified devices (`SendingFromUnverifiedDevice`),
    /// silently drops bundles for non-cross-signed devices or join-before-invite races, returns empty
    /// `EncryptionInfo.sender_device` on bundle-decrypted events (breaking Coin coordinator checks), and lacks
    /// interrupted-download retry in the pinned SDK.
    let sharesHistoryOnInvite: Bool
    private let lightweightRuntime: Bool
    private let enablesSlidingSync: Bool
    private let readStoredSession: (@Sendable (UserID) -> StoredSession?)?
    private let persistRefreshedSession: (@Sendable (StoredSession) -> Void)?
    private let syncConditions: @Sendable () -> SyncEnergyPolicy.Conditions
    /// Called when the server answered although `syncConditions` said there is no network.
    private let offlineDisproved: @Sendable () -> Void
    private let mediaRetention: @Sendable () -> MediaCacheRetention
    private let initialisePlatform: @Sendable (Bool) throws(HaloError) -> Void
    private var client: Client?
    private var syncTask: Task<Void, Never>?
    private var stoppingTask: Task<Void, Never>?
    /// Waiters sleeping inside `idleRest` or `offline` in `runSync`, woken immediately when device conditions improve.
    private var conditionWakeups: [UUID: CheckedContinuation<Void, Never>] = [:]
    /// The background pass in progress, if any: the loop and a second pass wait for it, so two syncs never overlap.
    private var oncePass: Task<Result<Void, HaloError>, Never>?
    private var statusObservers: [UUID: @Sendable (SyncStatus) -> Void] = [:]
    private var changeObservers: [UUID: AsyncStream<SyncChange>.Continuation] = [:]
    private var storeID: String?
    private var delegate: RefreshDelegate?
    /// Closed when the session is let go of; the next session's clients get a new one.
    private var keychainGate = KeychainGate()
    /// Receives SDK-wide `M_UNKNOWN_TOKEN` notifications and turns them into `.loggedOut` / `.softLoggedOut`.
    private var authDelegate: AuthDelegate?
    private var authDelegateHandle: TaskHandle?
    private var sessionGeneration: UInt64 = 0
    private var reportedAuthErrorGeneration: UInt64?
    /// Single-flight guard for `restore(_:)` so concurrent callers never build two `Client`s on the same store.
    private var inFlightRestore: (payload: Data, generation: UInt64, task: Task<Void, any Error>)?
    /// Set when a room's send queue reported an error (which disables that queue); the next successful sync re-enables them.
    private var sendQueueErrors: SendQueueErrors?
    private var sendQueueErrorsHandle: TaskHandle?
    /// The second client for search history (ADR-0024); it lives on its own actor, off this one.
    nonisolated let searchHistory = SearchHistoryClients()
    /// The signed-in store's passphrase, for a second client on the same stores.
    private var passphrase: String?
    /// Registers subscribers synchronously, so `sessionUpdates()` never misses an event.
    private nonisolated let events = SessionEventBroadcaster()
    /// Pending OIDC / OAuth 2.0 login flow awaiting the redirect callback URL.
    private var pendingOAuth: (client: Client, storeID: String, passphrase: String, authData: OAuthAuthorizationData)?

    /// The QR sign-in in progress.
    private var qrAttempt: QRSignInAttempt?

    public static let oauthRedirectURI = "one.mbm.halo:/oauth/callback"
    public static let oauthClientURI = "https://halo.mbm.one"

    /// - Parameters:
    ///   - baseDirectory: where per-login SDK stores live (the App Group container in the app).
    ///   - holderName: this process's name for the SDK's cross-process lock ("app" or "nse").
    ///   - sendsMessages: whether this process owns the unsent-message queues (the app does; the extension must not).
    ///   - lightweightRuntime: use the SDK's lightweight runtime (the extension does).
    ///   - enablesSlidingSync: configure native sliding sync on the SDK client. The app uses classic `/sync` (`.none`),
    ///     while the NSE calls `NotificationClient.getNotification` which runs a short-lived sliding sync first.
    ///   - readStoredSession: optional synchronous Keychain reader of one account's session, so
    ///     `ClientSessionDelegate.retrieveSessionFromKeychain` sees the current session before the first save in this process
    ///     and across app/NSE token rotations. Several accounts each have their own item (ADR-0031).
    ///   - persistRefreshedSession: optional synchronous Keychain writer, called inside the SDK's refresh lock so that another
    ///     process taking the lock next reads the new pair. Every process passes one (app, NSE, share extension). With
    ///     it the port emits no `.tokensRefreshed`: the coordinator would write the same pair again, later, possibly over a newer one.
    public init(
        baseDirectory: URL,
        holderName: String = "app",
        sendsMessages: Bool = true,
        lightweightRuntime: Bool = false,
        enablesSlidingSync: Bool = false,
        readStoredSession: (@Sendable (UserID) -> StoredSession?)? = nil,
        persistRefreshedSession: (@Sendable (StoredSession) -> Void)? = nil,
        syncConditions: @escaping @Sendable () -> SyncEnergyPolicy.Conditions = { .init() },
        offlineDisproved: @escaping @Sendable () -> Void = {},
        mediaRetention: @escaping @Sendable () -> MediaCacheRetention = { .defaultPolicy }
    ) {
        self.init(
            baseDirectory: baseDirectory, holderName: holderName, sendsMessages: sendsMessages,
            lightweightRuntime: lightweightRuntime, enablesSlidingSync: enablesSlidingSync,
            readStoredSession: readStoredSession, persistRefreshedSession: persistRefreshedSession,
            syncConditions: syncConditions,
            offlineDisproved: offlineDisproved,
            mediaRetention: mediaRetention,
            initialisePlatform: MatrixBootstrap.initialise(lightweightRuntime:))
    }

    init(
        baseDirectory: URL, holderName: String = "app", sendsMessages: Bool = true,
        lightweightRuntime: Bool = false,
        enablesSlidingSync: Bool = false,
        backPaginates: Bool = true,
        sharesHistoryOnInvite: Bool = false,
        readStoredSession: (@Sendable (UserID) -> StoredSession?)? = nil,
        persistRefreshedSession: (@Sendable (StoredSession) -> Void)? = nil,
        syncConditions: @escaping @Sendable () -> SyncEnergyPolicy.Conditions = { .init() },
        offlineDisproved: @escaping @Sendable () -> Void = {},
        mediaRetention: @escaping @Sendable () -> MediaCacheRetention = { .defaultPolicy },
        initialisePlatform: @escaping @Sendable (Bool) throws(HaloError) -> Void
    ) {
        self.baseDirectory = baseDirectory
        self.holderName = holderName
        self.sendsMessages = sendsMessages
        self.backPaginates = sendsMessages && backPaginates
        #if DEBUG
        self.sharesHistoryOnInvite = sharesHistoryOnInvite
        #else
        self.sharesHistoryOnInvite = false
        #endif
        self.lightweightRuntime = lightweightRuntime
        self.enablesSlidingSync = enablesSlidingSync
        self.readStoredSession = readStoredSession
        self.persistRefreshedSession = persistRefreshedSession
        self.syncConditions = syncConditions
        self.offlineDisproved = offlineDisproved
        self.mediaRetention = mediaRetention
        self.initialisePlatform = initialisePlatform
    }

    // MARK: SessionPort

    public func loginDetails(server: String) async throws(HaloError) -> ServerDetails {
        let trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .invalidInput("SERVER_EMPTY") }
        try initialisePlatform(lightweightRuntime)
        do {
            let probe = try await ClientBuilder()
                .serverNameOrHomeserverUrl(serverNameOrUrl: trimmed)
                .slidingSyncVersionBuilder(versionBuilder: .none)
                .build()
            let details = await probe.homeserverLoginDetails()
            guard let url = URL(string: probe.homeserver()) else { throw HaloError.internal(code: "HOMESERVER_URL") }
            let supportsQR = details.supportsOauthLogin() ? await Self.supportsQRSignIn(homeserver: url) : false
            return ServerDetails(
                homeserverURL: url,
                supportsPassword: details.supportsPasswordLogin(),
                supportsOIDC: details.supportsOauthLogin(),
                supportsNativeSlidingSync: details.slidingSyncVersion() == .unstable,
                supportsQRSignIn: supportsQR
            )
        } catch { throw ErrorMapper.map(error) }
    }

    public func loginPassword(
        _ credentials: PasswordCredentials, on server: ServerDetails
    ) async throws(HaloError) -> StoredSession {
        try initialisePlatform(lightweightRuntime)
        let newStoreID = UUID().uuidString
        let passphrase = Self.randomPassphrase()
        do {
            let client = try await makeClient(
                homeserver: server.homeserverURL.absoluteString, storeID: newStoreID, passphrase: passphrase)
            do {
                try await client.login(
                    username: credentials.username, password: credentials.password,
                    initialDeviceName: credentials.deviceDisplayName, deviceId: nil)
            } catch {
                Self.removeStore(baseDirectory, newStoreID)
                throw ErrorMapper.mapLogin(error)
            }
            let stored = try Self.stored(from: client.session(), storeID: newStoreID, passphrase: passphrase)
            sessionGeneration &+= 1
            await adopt(client, storeID: newStoreID, passphrase: passphrase, session: try client.session(), generation: sessionGeneration)
            return stored
        } catch let error as HaloError {
            throw error
        } catch {
            Self.removeStore(baseDirectory, newStoreID)
            throw ErrorMapper.map(error)
        }
    }

    public func oauthURL(on server: ServerDetails) async throws(HaloError) -> URL {
        try await oauthURL(on: server, createAccount: false)
    }

    public func oauthURL(on server: ServerDetails, createAccount: Bool) async throws(HaloError) -> URL {
        guard server.supportsOIDC else { throw .unsupported(createAccount ? "NO_OIDC_REGISTRATION" : "NO_OIDC_LOGIN") }
        try initialisePlatform(lightweightRuntime)
        await abortOAuth()
        let newStoreID = UUID().uuidString
        let passphrase = Self.randomPassphrase()
        do {
            let client = try await makeClient(
                homeserver: server.homeserverURL.absoluteString, storeID: newStoreID, passphrase: passphrase)
            let authData = try await client.urlForOauth(
                oauthConfiguration: Self.oauthConfiguration,
                prompt: createAccount ? .create : nil,
                loginHint: nil,
                deviceId: nil,
                additionalScopes: nil)
            guard let url = URL(string: authData.loginUrl()) else {
                Self.removeStore(baseDirectory, newStoreID)
                throw HaloError.internal(code: "OAUTH_URL")
            }
            pendingOAuth = (client, newStoreID, passphrase, authData)
            return url
        } catch let error as HaloError {
            throw error
        } catch {
            Self.removeStore(baseDirectory, newStoreID)
            throw ErrorMapper.map(error)
        }
    }

    public func completeOAuth(callbackURL: URL) async throws(HaloError) -> StoredSession {
        guard let pending = pendingOAuth else { throw .invalidInput("NO_PENDING_OAUTH") }
        pendingOAuth = nil
        do {
            try await pending.client.loginWithOauthCallback(callbackUrl: callbackURL.absoluteString)
            let sdkSession = try pending.client.session()
            let stored = try Self.stored(from: sdkSession, storeID: pending.storeID, passphrase: pending.passphrase)
            sessionGeneration &+= 1
            await adopt(pending.client, storeID: pending.storeID, passphrase: pending.passphrase, session: sdkSession, generation: sessionGeneration)
            return stored
        } catch {
            Self.removeStore(baseDirectory, pending.storeID)
            throw ErrorMapper.mapLogin(error)
        }
    }

    public func abortOAuth() async {
        guard let pending = pendingOAuth else { return }
        pendingOAuth = nil
        await pending.client.abortOauthAuth(authorizationData: pending.authData)
        Self.removeStore(baseDirectory, pending.storeID)
    }

    // MARK: QR sign-in (MSC4108)

    public func signInWithQR(
        _ method: QRSignInMethod, on server: ServerDetails?, onStep: @escaping @Sendable (QRSignInStep) -> Void
    ) async throws(HaloError) -> StoredSession {
        try initialisePlatform(lightweightRuntime)
        qrAttempt?.cancel()
        let attempt = QRSignInAttempt()
        qrAttempt = attempt
        defer { if qrAttempt === attempt { qrAttempt = nil } }

        let code: QrCodeData?
        let homeserver: String
        switch method {
        case .scan(let scanned):
            let data = try QRSignInAttempt.code(scanned, from: .reciprocate)
            guard let name = data.serverName() ?? data.baseUrl() else { throw .invalidInput("QR_CODE") }
            (code, homeserver) = (data, name)
        case .show:
            guard let server else { throw .invalidInput("SERVER_EMPTY") }
            (code, homeserver) = (nil, server.homeserverURL.absoluteString)
        }

        let newStoreID = UUID().uuidString
        let passphrase = Self.randomPassphrase()
        // Shut until the attempt succeeded: the server grants access before the keys arrive, and a token refreshed in between must not
        // reach the Keychain, where it could replace the session of the same account already on this device.
        let gate = KeychainGate(open: false)
        let client: Client
        do {
            client = try await makeClient(homeserver: homeserver, storeID: newStoreID, passphrase: passphrase, gate: gate)
        } catch {
            Self.removeStore(baseDirectory, newStoreID)
            throw attempt.isCancelled ? .cancelled : ErrorMapper.map(error)
        }
        let clientDelegate = delegate
        do {
            let handler = client.newLoginWithQrCodeHandler(oauthConfiguration: Self.oauthConfiguration)
            let task: LoginWithQrCodeTask
            if let code {
                task = try handler.scan(qrCodeData: code, progressListener: ScannedSignInProgress(onStep: onStep))
            } else {
                task = try handler.generate(progressListener: ShownSignInProgress(attempt: attempt, onStep: onStep))
            }
            attempt.started { task.cancel() }
            try await task.wait()
            let sdkSession = try client.session()
            let stored = try Self.stored(from: sdkSession, storeID: newStoreID, passphrase: passphrase)
            guard !attempt.isCancelled else { throw HaloError.cancelled }
            sessionGeneration &+= 1
            gate.reopen()
            keychainGate = gate
            delegate = clientDelegate
            await adopt(client, storeID: newStoreID, passphrase: passphrase, session: sdkSession, generation: sessionGeneration)
            return stored
        } catch {
            discard(client, storeID: newStoreID)
            throw attempt.isCancelled ? .cancelled : ErrorMapper.map(error)
        }
    }

    public func submitQRSignInDigits(_ digits: UInt8) async throws(HaloError) {
        guard let qrAttempt else { throw .invalidInput("QR_NOT_WAITING") }
        try await qrAttempt.send(digits: digits)
    }

    public func cancelQRSignIn() async { qrAttempt?.cancel() }

    /// Ends a QR sign-in that failed. The server may already have let the device in, without the keys, and the SDK doesn't say so:
    /// it is always asked to sign out. Nobody waits for the answer.
    private func discard(_ client: Client, storeID: String) {
        let base = baseDirectory
        Task {
            try? await client.logout()  // best-effort: fails when the server never let the device in; the person is told about the attempt itself
            Self.removeStore(base, storeID)
        }
    }

    /// Whether the server hosts the exchange (`org.matrix.msc4108`): the SDK only answers this for a signed-in client.
    static func supportsQRSignIn(homeserver: URL, api: ClientServerAPI = ClientServerAPI()) async -> Bool {
        // Short: finding the server as a whole has 20 s, and this answer only adds a button.
        let response = try? await api.sendUnauthenticated(.get, homeserver: homeserver, "versions", version: nil, timeout: 5)  // best-effort: unknown means not offered; other ways to sign in stay
        guard let response, response.status == 200 else { return false }
        return (response.json?["unstable_features"] as? [String: Any])?["org.matrix.msc4108"] as? Bool == true
    }

    private static let oauthConfiguration = OAuthConfiguration(
        clientName: "Halo",  // l10n:exempt: OAuth client name
        redirectUri: oauthRedirectURI,
        clientUri: oauthClientURI,
        logoUri: nil,
        tosUri: nil,
        policyUri: nil,
        staticRegistrations: [:])

    public func restore(_ session: StoredSession) async throws(HaloError) {
        try initialisePlatform(lightweightRuntime)
        if let existing = inFlightRestore, existing.payload == session.payload, existing.generation == sessionGeneration {
            do { try await existing.task.value; return } catch { throw ErrorMapper.map(error) }
        }
        let payload: SessionPayload
        do { payload = try JSONDecoder().decode(SessionPayload.self, from: session.payload) } catch {
            throw .storage(.corrupted)
        }
        sessionGeneration &+= 1
        let generation = sessionGeneration
        let slidingSyncVersion: SlidingSyncVersion = enablesSlidingSync ? .unstable : .none
        let task = Task<Void, any Error> {
            let sdkSession = Session(
                accessToken: payload.accessToken, refreshToken: payload.refreshToken, userId: payload.userID,
                deviceId: payload.deviceID, homeserverUrl: payload.homeserverURL, oauthData: payload.oauthData,
                slidingSyncVersion: slidingSyncVersion)
            let client = try await self.makeClient(
                homeserver: payload.homeserverURL, storeID: payload.storeID, passphrase: payload.passphrase,
                initialSession: sdkSession)
            try await client.restoreSession(session: sdkSession)
            await self.adopt(client, storeID: payload.storeID, passphrase: payload.passphrase, session: sdkSession, generation: generation)
        }
        inFlightRestore = (session.payload, generation, task)
        defer {
            if inFlightRestore?.generation == generation { inFlightRestore = nil }
        }
        do { try await task.value } catch { throw ErrorMapper.map(error) }
    }

    public func logout() async throws(HaloError) {
        sessionGeneration &+= 1
        inFlightRestore = nil
        await abortOAuth()
        await cancelQRSignIn()
        let client = self.client
        let storeID = self.storeID
        await stopSync()
        clearClientState()
        var failure: HaloError?
        if let client {
            do { try await client.logout() } catch { failure = ErrorMapper.map(error) }
        }
        if let storeID { Self.removeStore(baseDirectory, storeID) }
        if let failure { throw failure }
    }

    public func purgeLocalSession() async {
        sessionGeneration &+= 1
        inFlightRestore = nil
        await abortOAuth()
        await cancelQRSignIn()
        let storeID = self.storeID
        await stopSync()
        clearClientState()
        if let storeID { Self.removeStore(baseDirectory, storeID) }
    }

    /// Lets go of the client without signing out: the sync loop stops, the client is dropped, the store and the Keychain stay,
    /// so `restore` opens the same session again later. For an account that stays on the device but leaves the few kept open
    /// (ADR-0031), and for a sign-in sheet that was cancelled.
    public func close() async {
        sessionGeneration &+= 1
        inFlightRestore = nil
        await abortOAuth()
        await cancelQRSignIn()
        await stopSync()
        clearClientState()
    }

    public nonisolated func sessionUpdates() -> AsyncStream<SessionEvent> { events.subscribe() }

    // MARK: Classic sync

    /// The rooms one sync response touched (their ids), so the room list refreshes only those.
    struct SyncChange: Sendable {
        let joined: Set<String>
        let invited: Set<String>
        let left: Set<String>
        /// The first response of a run, or after an interruption: it can stand for a long absence.
        var isCatchUp = false
    }

    /// Starts the classic `/sync` loop (`Client.syncOnceV2`, sliding sync off): the unread evidence is the server's counts
    /// plus the SDK's own, per room. Own loop, not `Client.syncV2`, so errors and backoff are visible: a retryable error (or the SDK's generic
    /// sync error, which is what an unreachable server produces) reports `.unreachable` and retries; no network path reports `.offline` and waits; a request in flight after
    /// the start or a failure reports `.connecting`; any other error ends the loop with `.failed` (`SyncCoordinator` restarts it).
    func startSync() async throws(HaloError) {
        guard let client else { throw .unauthorized(soft: false) }
        guard syncTask == nil else { return }
        // A loop that was stopped may still be inside its long poll; two loops must never overlap.
        let previous = stoppingTask
        let once = oncePass
        let generation = sessionGeneration
        syncTask = Task { [weak self] in
            await previous?.value
            _ = await once?.value
            guard !Task.isCancelled else { return }
            await self?.runSync(client, generation: generation)
        }
    }

    /// Runs a single bounded classic `/sync` pass (`timeoutMs: 0`) without starting the foreground loop,
    /// publishing any room changes so room list, read state, badge and widgets update in the background.
    func syncOnce() async throws(HaloError) {
        guard let client else { throw .unauthorized(soft: false) }
        guard syncTask == nil else { return }  // the loop delivers the same changes
        if let oncePass { return try await oncePass.value.get() }
        let previous = stoppingTask
        let pass = Task<Result<Void, HaloError>, Never> { [weak self] in
            await previous?.value
            do {
                let signpost = HaloSignpost.begin(.syncCatchUp)
                // The pinned SDK's `SyncSettingsV2` exposes no sync filter, so classic `/sync` cannot filter
                // event types server-side; do not assume server-side filtering without an SDK upgrade.
                let response = try await client.syncOnceV2(settings: SyncSettingsV2(timeoutMs: 0, fullState: false))
                signpost.end()  // a failed sync records nothing
                await self?.publish(change: SyncChange(
                    joined: Set(response.rooms.joined),
                    invited: Set(response.rooms.invited),
                    left: Set(response.rooms.left),
                    isCatchUp: true
                ))
                return .success(())
            } catch { return .failure(ErrorMapper.map(error)) }
        }
        oncePass = pass
        let result = await pass.value
        if oncePass == pass { oncePass = nil }
        try result.get()
    }

    /// Cancels the loop and returns once it has ended or after a short grace period: the SDK call in flight is a long
    /// poll (up to 30 s) that may not be interruptible, and a sign-out or a pause must not wait for it. A later `startSync`
    /// waits for the old loop to end before it begins.
    func stopSync() async {
        guard let task = syncTask else { return }
        syncTask = nil
        task.cancel()
        conditionsChanged()
        stoppingTask = task
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await task.value }
            group.addTask { try? await Task.sleep(for: .seconds(1)) }
            await group.next()
            group.cancelAll()
        }
    }

    /// Wakes `runSync` if it is resting between empty polls or waiting for connectivity to return.
    public func conditionsChanged() {
        let waiters = conditionWakeups
        conditionWakeups.removeAll()
        for continuation in waiters.values { continuation.resume() }
    }

    /// Sleeps for up to `duration`, returning early if the task is cancelled or `conditionsChanged()` fires.
    private func sleepInterruptibly(for duration: Duration) async {
        guard duration > .zero, !Task.isCancelled else { return }
        let id = UUID()
        let timer = Task { [weak self] in
            try? await Task.sleep(for: duration)
            await self?.resumeConditionWakeup(id)
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                    return
                }
                conditionWakeups[id] = continuation
            }
        } onCancel: {
            Task { [weak self] in await self?.resumeConditionWakeup(id) }
        }
        timer.cancel()
    }

    private func resumeConditionWakeup(_ id: UUID) {
        conditionWakeups.removeValue(forKey: id)?.resume()
    }

    /// The server long-poll (12 s). Cancelling the task does not interrupt the SDK call, and `client.logout()` waits for it, so
    /// bounding it under the 15 s request timeout balances quick sign-out/recovery with fewer empty wake-ups.
    static let longPollMilliseconds: UInt64 = SyncEnergyPolicy.normalLongPollMilliseconds

    /// A request the server doesn't answer is given up after this long (the SDK's own is 30 s, so a half-open connection hid
    /// new messages for 39 s). The long poll above stays strictly below this.
    static let requestTimeoutMilliseconds: UInt64 = SyncEnergyPolicy.requestTimeoutMilliseconds
    static let requestConfig = RequestConfig(retryLimit: nil, timeout: requestTimeoutMilliseconds, maxConcurrentRequests: nil, maxRetryTime: nil)

    private func runSync(_ client: Client, generation: UInt64) async {
        var backoff = SyncEnergyPolicy.schedule(for: syncConditions()).minimumBackoff
        var first = true
        var recovering = false
        var hint = OfflineHint()
        while !Task.isCancelled {
            let conditions = syncConditions()
            let schedule = SyncEnergyPolicy.schedule(for: conditions)
            let step = hint.next(systemOffline: conditions.offline)
            if step != .poll {
                publish(status: .offline, generation: generation)
                recovering = true
            }
            if step == .rest {
                await sleepInterruptibly(for: schedule.maximumBackoff)
                continue
            }
            if step == .poll, first || recovering { publish(status: .connecting, generation: generation) }
            do {
                let signpost = HaloSignpost.begin(first ? .syncCatchUp : .syncLongPoll)
                let timeout = SyncEnergyPolicy.pollMilliseconds(isFirst: first, isRecovering: recovering, schedule: schedule)
                let response = try await client.syncOnceV2(settings: SyncSettingsV2(timeoutMs: timeout, fullState: false))
                signpost.end()  // a failed sync records nothing
                if Task.isCancelled { return }
                let caughtUp = first || recovering
                first = false
                backoff = schedule.minimumBackoff
                // A recoverable send failure (offline) disables that room's send queue until it is enabled again (SDK
                // `EventSendState.sendingFailed`). The server answers again, so messages that failed meanwhile go out by
                // themselves (verified by the `offlineSend` contract test); at most once per sync.
                let queueFailed = sendQueueErrors?.take() == true
                if sendsMessages, recovering || queueFailed { await client.enableAllSendQueues(enable: true) }
                recovering = false
                if hint.answered() { offlineDisproved() }
                publish(status: .running, generation: generation)
                let joined = Set(response.rooms.joined)
                let invited = Set(response.rooms.invited)
                let left = Set(response.rooms.left)
                publish(change: SyncChange(joined: joined, invited: invited, left: left, isCatchUp: caughtUp))
                // Under Low Power Mode or thermal stress, rest between empty polls to save power.
                // Active chats (any changed room) continue polling immediately.
                if !caughtUp, joined.isEmpty, invited.isEmpty, left.isEmpty, schedule.idleRest > .zero {
                    await sleepInterruptibly(for: schedule.idleRest)
                }
            } catch {
                if Task.isCancelled { return }
                let mapped = ErrorMapper.map(error)
                if case .unauthorized(let soft) = mapped {
                    // Revoked / soft-logged-out token: stop sync and notify `SessionCoordinator` instead of
                    // publishing `.failed` (which `SyncCoordinator` would restart in an endless backoff loop).
                    syncTask = nil
                    await handleAuthError(isSoftLogout: soft, generation: generation)
                    return
                }
                // With the server unreachable the SDK's sync fails with a generic error (found by the `offlineSend` contract
                // test), so that one is retried like a network error; everything else (forbidden, unsupported) ends the loop.
                guard mapped.isRetryable || mapped == .internal(code: "SDK_GENERIC") else {
                    publish(status: .failed, generation: generation)
                    syncTask = nil
                    return
                }
                hint.failed()
                recovering = true
                if conditions.offline { continue }  // `hint` decides what follows; what is shown stays "offline"
                publish(status: .unreachable, generation: generation)
                await sleepInterruptibly(for: backoff)
                backoff = SyncEnergyPolicy.nextBackoff(current: backoff, schedule: schedule)
            }
        }
    }

    /// A loop's report; dropped once the loop is cancelled or its session generation is superseded, so a dying loop can't speak for the next one.
    private func publish(status: SyncStatus, generation: UInt64) {
        guard !Task.isCancelled, generation == sessionGeneration else { return }
        publish(status: status)
    }

    private func publish(status: SyncStatus) { for observer in statusObservers.values { observer(status) } }
    private func publish(change: SyncChange) { for continuation in changeObservers.values { continuation.yield(change) } }

    /// Reports sync status changes until `cancel` (the returned id) is passed to `unobserveSync`.
    func observeSync(_ onUpdate: @escaping @Sendable (SyncStatus) -> Void) -> UUID {
        let id = UUID()
        statusObservers[id] = onUpdate
        return id
    }

    func unobserveSync(_ id: UUID) { statusObservers[id] = nil }

    /// The rooms each sync response changed, until the stream ends.
    func syncChanges() -> AsyncStream<SyncChange> {
        let (stream, continuation) = AsyncStream<SyncChange>.makeStream(bufferingPolicy: .unbounded)
        let id = UUID()
        changeObservers[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.dropChangeObserver(id) } }
        return stream
    }

    private func dropChangeObserver(_ id: UUID) { changeObservers[id] = nil }

    /// The SDK room for `id`; `.notFound` if the client doesn't know it.
    func room(_ id: RoomID) async throws(HaloError) -> Room {
        guard let client else { throw .unauthorized(soft: false) }
        do {
            guard let room = try client.getRoom(roomId: id.rawValue) else { throw HaloError.notFound }
            return room
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }

    /// The signed-in user's Matrix ID, used to tell own reactions from others'.
    func ownUserID() throws(HaloError) -> String {
        guard let client else { throw .unauthorized(soft: false) }
        do { return try client.userId() } catch { throw ErrorMapper.map(error) }
    }

    /// The signed-in SDK client, for ports that need it directly (pushers).
    func signedInClient() throws(HaloError) -> Client {
        guard let client else { throw .unauthorized(soft: false) }
        return client
    }

    // MARK: Search history client (ADR-0024)

    /// What `SearchHistoryClients` needs to open a second client on the signed-in account's stores.
    struct HistorySnapshot: Sendable {
        let client: Client
        let storeID: String
        let passphrase: String
        let generation: UInt64
        let baseDirectory: URL
        let keychain: SessionKeychainAccess
    }

    /// The signed-in session as the history lane needs it; `.unauthorized` when nobody is signed in.
    func historySnapshot() throws(HaloError) -> HistorySnapshot {
        guard let client, let storeID, let passphrase else { throw .unauthorized(soft: false) }
        return HistorySnapshot(
            client: client, storeID: storeID, passphrase: passphrase, generation: sessionGeneration,
            baseDirectory: baseDirectory, keychain: sessionKeychainAccess())
    }

    /// Whether `generation` is still the current session: a client built for an older one must not be handed out.
    func isCurrent(generation: UInt64) -> Bool { generation == sessionGeneration }

    /// The SDK's end-to-end identity of `userID`, asking the server when the device doesn't know it yet.
    func userIdentity(_ userID: String) async throws -> UserIdentity? {
        guard let client else { throw HaloError.unauthorized(soft: false) }
        return try await client.encryption().userIdentity(userId: userID, fallbackToServer: true)
    }

    func encryption() throws(HaloError) -> Encryption {
        guard let client else { throw .unauthorized(soft: false) }
        return client.encryption()
    }

    /// Active session's store directory ID, if signed in (used to avoid deleting the active store's open SQLite files).
    public func activeStoreID() -> String? { storeID }

    nonisolated var storeBaseDirectory: URL { baseDirectory }

    // MARK: Internals

    private func adopt(_ client: Client, storeID: String, passphrase: String, session: Session, generation: UInt64) async {
        // If `logout()` or a newer login/restore superseded this generation while `restoreSession` was in flight,
        // discard the client instead of installing it behind the coordinator's back.
        guard sessionGeneration == generation else { return }
        // Unsent messages survive an app kill and go out when the network returns.
        if sendsMessages {
            await client.enableAllSendQueues(enable: true)
            let errors = SendQueueErrors()
            sendQueueErrorsHandle?.cancel()
            sendQueueErrorsHandle = client.subscribeToSendQueueStatus(listener: errors)
            sendQueueErrors = errors
            let retention = MatrixStoragePort.sdkRetentionPolicy(for: mediaRetention())
            try? await client.setMediaRetentionPolicy(policy: retention)  // best-effort: cache retention config must not block session restore; SDK default policy stays active
        }
        authDelegateHandle?.cancel()
        let auth = AuthDelegate { [weak self] isSoftLogout in
            Task { await self?.handleAuthError(isSoftLogout: isSoftLogout, generation: generation) }
        }
        authDelegate = auth
        authDelegateHandle = try? client.setDelegate(delegate: auth)  // best-effort: SDK returns TaskHandle? on non-throwing builds; auth errors still surface on next sync call
        reportedAuthErrorGeneration = nil
        delegate?.seed(session)
        self.client = client
        self.storeID = storeID
        self.passphrase = passphrase
    }

    private func handleAuthError(isSoftLogout: Bool, generation: UInt64) async {
        guard sessionGeneration == generation, client != nil else { return }
        guard reportedAuthErrorGeneration != generation else { return }
        reportedAuthErrorGeneration = generation
        let storeID = self.storeID
        await stopSync()
        if !isSoftLogout {
            clearClientState()
            if let storeID { Self.removeStore(baseDirectory, storeID) }
        }
        emit(isSoftLogout ? .softLoggedOut : .loggedOut)
    }

    private func clearClientState() {
        keychainGate.close()
        keychainGate = KeychainGate()
        client = nil
        storeID = nil
        delegate = nil
        authDelegateHandle?.cancel()
        authDelegateHandle = nil
        authDelegate = nil
        sendQueueErrorsHandle?.cancel()
        sendQueueErrorsHandle = nil
        sendQueueErrors = nil
        let history = searchHistory, generation = sessionGeneration
        Task { await history.discard(upTo: generation) }
        passphrase = nil
    }

    func emit(_ event: SessionEvent) {
        events.emit(event)
    }

    private func makeClient(
        homeserver: String, storeID: String, passphrase: String, initialSession: Session? = nil, gate: KeychainGate? = nil
    ) async throws -> Client {
        let data = baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("data")
        let cache = baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("caches")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let keychain = sessionKeychainAccess(gate: gate)
        let delegate = RefreshDelegate(
            storeID: storeID, passphrase: passphrase, initialSession: initialSession, readStoredSession: keychain.read, onRefresh: keychain.refreshed)
        self.delegate = delegate
        let slidingSyncBuilder: SlidingSyncVersionBuilder = enablesSlidingSync ? .unstable : .none
        var builder = ClientBuilder()
        // Restoring a stored session uses its resolved homeserver URL as is: no server discovery on the network, so the app
        // opens on its cached chats at once and also offline (like Element X). Signing in still discovers the server.
        builder = initialSession == nil
            ? builder.serverNameOrHomeserverUrl(serverNameOrUrl: homeserver)
            : builder.homeserverUrl(url: homeserver)
        builder = builder
            .sessionPaths(dataPath: data.path, cachePath: cache.path)
            .sqliteStore(config: SqliteStoreBuilder(dataPath: data.path, cachePath: cache.path).passphrase(passphrase: passphrase))
            .slidingSyncVersionBuilder(versionBuilder: slidingSyncBuilder)
            .autoEnableCrossSigning(autoEnableCrossSigning: true)
            .autoEnableBackups(autoEnableBackups: true)
            .crossProcessLockConfig(crossProcessLockConfig: .multiProcess(holderName: holderName))
            .setSessionDelegate(sessionDelegate: delegate)
            .requestConfig(config: Self.requestConfig)
        // Remove any legacy SDK search index; Halo maintains its own.
        try? FileManager.default.removeItem(at: baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("search-index"))
        // Only the notification extension syncs this way. The SDK rewrites each database file once after an update, which takes
        // time a push doesn't have. This turns that off, and the event cache too, so the share extension can't use it: it sends
        // through a timeline. A rewrite may happen there; it takes little memory (ios/SDKVERSION.md).
        if enablesSlidingSync { builder = builder.systemIsMemoryConstrained() }
        if backPaginates { builder = builder.enableAutomaticBackPagination(enableAutomaticBackPagination: true) }
        #if DEBUG
        if sharesHistoryOnInvite { builder = builder.enableShareHistoryOnInvite(enableShareHistoryOnInvite: true) }
        #endif
        return try await builder.build()
    }

    /// How one session's SDK clients reach the shared Keychain: reading the stored session, and persisting a refreshed
    /// token pair and telling the app. Both end when the session is let go of: a logout still running after sign-out
    /// must not write its token back or pick up the next session's.
    fileprivate func sessionKeychainAccess(gate: KeychainGate?) -> SessionKeychainAccess {
        let gate = gate ?? keychainGate
        let persist = persistRefreshedSession
        let read = readStoredSession.map { read -> @Sendable (UserID) -> StoredSession? in { user in gate.isOpen ? read(user) : nil } }
        return SessionKeychainAccess(read: read, refreshed: { [weak self] stored in
            gate.whileOpen {
                // Written here, inside the SDK's cross-process refresh lock, when the composition root gave a writer: another
                // process that takes the lock next reads this pair from the Keychain and not the one it replaced. An event for
                // the coordinator to write later would land after that, and could put an older pair over a newer one.
                // Without a writer the coordinator persists it.
                if let persist { return persist(stored) }
                guard let self else { return }
                Task { await self.emit(.tokensRefreshed(stored)) }
            }
        })
    }

    func sessionKeychainAccess() -> SessionKeychainAccess { sessionKeychainAccess(gate: nil) }

    static func sdkSession(from stored: StoredSession) throws(HaloError) -> Session {
        let payload: SessionPayload
        do { payload = try JSONDecoder().decode(SessionPayload.self, from: stored.payload) } catch {
            throw .storage(.corrupted)
        }
        return Session(
            accessToken: payload.accessToken, refreshToken: payload.refreshToken, userId: payload.userID,
            deviceId: payload.deviceID, homeserverUrl: payload.homeserverURL, oauthData: payload.oauthData,
            slidingSyncVersion: .none)
    }

    static func stored(from session: Session, storeID: String, passphrase: String) throws(HaloError) -> StoredSession {
        let payload = SessionPayload(
            accessToken: session.accessToken, refreshToken: session.refreshToken, userID: session.userId,
            deviceID: session.deviceId, homeserverURL: session.homeserverUrl, oauthData: session.oauthData,
            storeID: storeID, passphrase: passphrase)
        let data: Data
        do { data = try JSONEncoder().encode(payload) } catch { throw .internal(code: "SESSION_ENCODE") }
        return StoredSession(userID: try UserID(session.userId), deviceID: try DeviceID(session.deviceId), payload: data)
    }

    static func makeRegisteredSession(
        accessToken: String,
        refreshToken: String?,
        userID: String,
        deviceID: String,
        homeserverURL: URL
    ) throws(HaloError) -> StoredSession {
        let sdkSession = Session(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userId: userID,
            deviceId: deviceID,
            homeserverUrl: homeserverURL.absoluteString,
            oauthData: nil,
            slidingSyncVersion: .none
        )
        return try stored(from: sdkSession, storeID: UUID().uuidString, passphrase: randomPassphrase())
    }

    private static func randomPassphrase() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64EncodedString()
    }

    private static func removeStore(_ base: URL, _ storeID: String) {
        try? FileManager.default.removeItem(at: base.appendingPathComponent(storeID, isDirectory: true))
        try? FileManager.default.removeItem(at: SearchHistoryClients.cacheDirectory(storeID))
    }
}

struct SessionKeychainAccess: Sendable {
    let read: (@Sendable (UserID) -> StoredSession?)?
    let refreshed: @Sendable (StoredSession) -> Void
}

/// Whether a session's clients may still use the shared Keychain. `close` waits for a write in progress, so the sign-out
/// that follows removes it.
private final class KeychainGate: Sendable {
    private let open: Mutex<Bool>
    init(open: Bool = true) { self.open = Mutex(open) }
    var isOpen: Bool { open.withLock { $0 } }
    func close() { open.withLock { $0 = false } }
    func reopen() { open.withLock { $0 = true } }
    func whileOpen(_ work: () -> Void) { open.withLock { if $0 { work() } } }
}

/// Records that some room's send queue hit an error (the SDK then disables that room's queue). Only a flag: the callback must
/// not block or call back into the SDK; the error itself is shown per message through its local echo.
private final class SendQueueErrors: SendQueueRoomErrorListener {
    private let failed = Atomic(false)
    func onError(roomId: String, error: ClientError) { failed.store(true, ordering: .relaxed) }
    /// Whether an error was reported since the last call.
    func take() -> Bool { failed.exchange(false, ordering: .relaxed) }
}

private final class AuthDelegate: ClientDelegate, Sendable {
    private let onAuthError: @Sendable (Bool) -> Void

    init(onAuthError: @escaping @Sendable (Bool) -> Void) {
        self.onAuthError = onAuthError
    }

    func didReceiveAuthError(isSoftLogout: Bool) {
        // Never block the callback thread or call back into the FFI synchronously.
        onAuthError(isSoftLogout)
    }

    func onBackgroundTaskErrorReport(taskName: String, error: BackgroundTaskFailureReason) {}
}

/// Receives token refreshes from the SDK and turns them into `SessionEvent`s.
/// The SDK's own keychain callbacks are served from the last session it told us about.
final class RefreshDelegate: ClientSessionDelegate, Sendable {
    private let storeID: String
    private let passphrase: String
    private let readStoredSession: (@Sendable (UserID) -> StoredSession?)?
    private let onRefresh: @Sendable (StoredSession) -> Void
    private let latest: Mutex<Session?>

    init(
        storeID: String,
        passphrase: String,
        initialSession: Session? = nil,
        readStoredSession: (@Sendable (UserID) -> StoredSession?)? = nil,
        onRefresh: @escaping @Sendable (StoredSession) -> Void
    ) {
        self.storeID = storeID
        self.passphrase = passphrase
        self.readStoredSession = readStoredSession
        self.onRefresh = onRefresh
        self.latest = Mutex(initialSession)
    }

    func seed(_ session: Session) {
        latest.withLock { current in
            if current == nil { current = session }
        }
    }

    func retrieveSessionFromKeychain(userId: String) throws -> Session {
        // Prefer the shared Keychain when wired so cross-process token rotations (app ↔ NSE) are visible immediately.
        if let user = try? UserID(userId), let stored = readStoredSession?(user),
           let session = try? MatrixSessionPort.sdkSession(from: stored),
           session.userId == userId {
            latest.withLock { $0 = session }
            return session
        }
        guard let session = latest.withLock({ $0 }), session.userId == userId else { throw HaloError.notFound }
        return session
    }

    func saveSessionInKeychain(session: Session) {
        latest.withLock { $0 = session }
        // A session we can't represent is dropped here; the next refresh reports again.
        if let stored = try? MatrixSessionPort.stored(from: session, storeID: storeID, passphrase: passphrase) {
            onRefresh(stored)
        }
    }
}
