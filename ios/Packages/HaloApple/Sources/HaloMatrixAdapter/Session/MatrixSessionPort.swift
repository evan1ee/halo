import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `SessionPort` over the SDK `Client` (docs/matrix/SDK_INTEGRATION.md §3–4, AUTHENTICATION §7).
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
    private let lightweightRuntime: Bool
    private let enablesSlidingSync: Bool
    private let readStoredSession: (@Sendable () -> StoredSession?)?
    private let persistRefreshedSession: (@Sendable (StoredSession) -> Void)?
    private let syncConditions: @Sendable () -> SyncEnergyPolicy.Conditions
    private let mediaRetention: @Sendable () -> MediaCacheRetention
    private let initialisePlatform: @Sendable (Bool) throws(HaloError) -> Void
    private var client: Client?
    private var syncTask: Task<Void, Never>?
    private var stoppingTask: Task<Void, Never>?
    /// Waiters sleeping inside `idleRest` or `offline` in `runSync`, woken immediately when device conditions improve (M19-7).
    private var conditionWakeups: [UUID: CheckedContinuation<Void, Never>] = [:]
    /// The background pass in progress, if any: the loop and a second pass wait for it, so two syncs never overlap.
    private var oncePass: Task<Result<Void, HaloError>, Never>?
    private var statusObservers: [UUID: @Sendable (SyncStatus) -> Void] = [:]
    private var changeObservers: [UUID: AsyncStream<SyncChange>.Continuation] = [:]
    private var storeID: String?
    private var delegate: RefreshDelegate?
    /// Closed when the session is let go of; the next session's clients get a new one.
    private var keychainGate = KeychainGate()
    /// Receives SDK-wide `M_UNKNOWN_TOKEN` notifications and turns them into `.loggedOut` / `.softLoggedOut` (R-10).
    private var authDelegate: AuthDelegate?
    private var authDelegateHandle: TaskHandle?
    private var sessionGeneration: UInt64 = 0
    private var reportedAuthErrorGeneration: UInt64?
    /// Single-flight guard for `restore(_:)` so concurrent callers never build two `Client`s on the same store (R-12).
    private var inFlightRestore: (payload: Data, generation: UInt64, task: Task<Void, any Error>)?
    /// Set when a room's send queue reported an error (which disables that queue); the next successful sync re-enables them.
    private var sendQueueErrors: SendQueueErrors?
    private var sendQueueErrorsHandle: TaskHandle?
    /// The client of the search history lane, if one is open (`historyClient`).
    private var historyClient: Client?
    private var historyCaches: [URL] = []
    /// The signed-in store's passphrase, for a second client on the same stores.
    private var passphrase: String?
    /// Registers subscribers synchronously, so `sessionUpdates()` never misses an event (F-06).
    private nonisolated let events = SessionEventBroadcaster()
    /// Pending OIDC / OAuth 2.0 login flow awaiting the redirect callback URL (AUTHENTICATION FR-3).
    private var pendingOAuth: (client: Client, storeID: String, passphrase: String, authData: OAuthAuthorizationData)?

    public static let oauthRedirectURI = "one.mbm.halo:/oauth/callback"
    public static let oauthClientURI = "https://halo.mbm.one"

    /// Maps domain `MediaCacheRetention` (D55) to the SDK's `MediaRetentionPolicy`.
    static func sdkRetentionPolicy(for retention: MediaCacheRetention) -> MediaRetentionPolicy {
        MediaRetentionPolicy(
            maxCacheSize: retention.maxSize.bytes,
            maxFileSize: MediaCacheRetention.maxFileSizeBytes,
            lastAccessExpiry: retention.expiry.seconds,
            cleanupFrequency: MediaCacheRetention.cleanupFrequencySeconds
        )
    }

    /// SDK media cache retention defaults (D55, V-MEDIA-1): 1 GiB total cache, 50 MiB max single file,
    /// 30-day unaccessed expiry, daily cleanup. Applied to main-app sessions only (not the NSE).
    static let defaultMediaRetentionPolicy = sdkRetentionPolicy(for: .defaultPolicy)

    /// - Parameters:
    ///   - baseDirectory: where per-login SDK stores live (the App Group container in the app).
    ///   - holderName: this process's name for the SDK's cross-process lock ("app" or "nse").
    ///   - sendsMessages: whether this process owns the unsent-message queues (the app does; the extension must not).
    ///   - lightweightRuntime: use the SDK's lightweight runtime (the extension does).
    ///   - enablesSlidingSync: configure native sliding sync on the SDK client. The app uses classic `/sync` (`.none`,
    ///     D74), while the NSE calls `NotificationClient.getNotification` which runs a short-lived sliding sync first.
    ///   - readStoredSession: optional synchronous Keychain reader so `ClientSessionDelegate.retrieveSessionFromKeychain`
    ///     sees the current session before the first save in this process and across app/NSE token rotations (R-11).
    ///   - persistRefreshedSession: optional synchronous Keychain writer so processes without a `SessionCoordinator`
    ///     subscriber (the NSE) persist rotated refresh tokens immediately before exiting (R-11).
    public init(
        baseDirectory: URL,
        holderName: String = "app",
        sendsMessages: Bool = true,
        lightweightRuntime: Bool = false,
        enablesSlidingSync: Bool = false,
        readStoredSession: (@Sendable () -> StoredSession?)? = nil,
        persistRefreshedSession: (@Sendable (StoredSession) -> Void)? = nil,
        syncConditions: @escaping @Sendable () -> SyncEnergyPolicy.Conditions = { .init() },
        mediaRetention: @escaping @Sendable () -> MediaCacheRetention = { .defaultPolicy }
    ) {
        self.init(
            baseDirectory: baseDirectory, holderName: holderName, sendsMessages: sendsMessages,
            lightweightRuntime: lightweightRuntime, enablesSlidingSync: enablesSlidingSync,
            readStoredSession: readStoredSession, persistRefreshedSession: persistRefreshedSession,
            syncConditions: syncConditions,
            mediaRetention: mediaRetention,
            initialisePlatform: MatrixBootstrap.initialise(lightweightRuntime:))
    }

    init(
        baseDirectory: URL, holderName: String = "app", sendsMessages: Bool = true,
        lightweightRuntime: Bool = false,
        enablesSlidingSync: Bool = false,
        backPaginates: Bool = true,
        readStoredSession: (@Sendable () -> StoredSession?)? = nil,
        persistRefreshedSession: (@Sendable (StoredSession) -> Void)? = nil,
        syncConditions: @escaping @Sendable () -> SyncEnergyPolicy.Conditions = { .init() },
        mediaRetention: @escaping @Sendable () -> MediaCacheRetention = { .defaultPolicy },
        initialisePlatform: @escaping @Sendable (Bool) throws(HaloError) -> Void
    ) {
        self.baseDirectory = baseDirectory
        self.holderName = holderName
        self.sendsMessages = sendsMessages
        self.backPaginates = sendsMessages && backPaginates
        self.lightweightRuntime = lightweightRuntime
        self.enablesSlidingSync = enablesSlidingSync
        self.readStoredSession = readStoredSession
        self.persistRefreshedSession = persistRefreshedSession
        self.syncConditions = syncConditions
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
            return ServerDetails(
                homeserverURL: url,
                supportsPassword: details.supportsPasswordLogin(),
                supportsOIDC: details.supportsOauthLogin(),
                supportsNativeSlidingSync: details.slidingSyncVersion() == .native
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
        guard server.supportsOIDC else { throw .unsupported("NO_OIDC_LOGIN") }
        try initialisePlatform(lightweightRuntime)
        await abortOAuth()
        let newStoreID = UUID().uuidString
        let passphrase = Self.randomPassphrase()
        do {
            let client = try await makeClient(
                homeserver: server.homeserverURL.absoluteString, storeID: newStoreID, passphrase: passphrase)
            let config = OAuthConfiguration(
                clientName: "Halo",  // l10n:exempt: OAuth client name
                redirectUri: Self.oauthRedirectURI,
                clientUri: Self.oauthClientURI,
                logoUri: nil,
                tosUri: nil,
                policyUri: nil,
                staticRegistrations: [:])
            let authData = try await client.urlForOauth(
                oauthConfiguration: config,
                prompt: nil,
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
        let slidingSyncVersion: SlidingSyncVersion = enablesSlidingSync ? .native : .none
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

    public nonisolated func sessionUpdates() -> AsyncStream<SessionEvent> { events.subscribe() }

    // MARK: Classic sync (V-RS-7 / D73)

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

    /// Wakes `runSync` if it is resting between empty polls or waiting for connectivity to return (M19-7).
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

    /// The server long-poll (12 s, M19-7). Cancelling the task does not interrupt the SDK call, and `client.logout()` waits for it, so
    /// bounding it under the 15 s request timeout balances quick sign-out/recovery with fewer empty wake-ups.
    static let longPollMilliseconds: UInt64 = SyncEnergyPolicy.normalLongPollMilliseconds

    /// A request the server doesn't answer is given up after this long (the SDK's own is 30 s, so a half-open connection hid
    /// new messages for 39 s: GA-29). The long poll above stays strictly below this.
    static let requestTimeoutMilliseconds: UInt64 = SyncEnergyPolicy.requestTimeoutMilliseconds
    static let requestConfig = RequestConfig(retryLimit: nil, timeout: requestTimeoutMilliseconds, maxConcurrentRequests: nil, maxRetryTime: nil)

    private func runSync(_ client: Client, generation: UInt64) async {
        var backoff = SyncEnergyPolicy.schedule(for: syncConditions()).minimumBackoff
        var first = true
        var recovering = false
        while !Task.isCancelled {
            let conditions = syncConditions()
            let schedule = SyncEnergyPolicy.schedule(for: conditions)
            if conditions.offline {
                publish(status: .offline, generation: generation)
                recovering = true
                await sleepInterruptibly(for: schedule.maximumBackoff)
                continue
            }
            if first || recovering { publish(status: .connecting, generation: generation) }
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
                // themselves (MESSAGING FR-3, verified by the `offlineSend` contract test); at most once per sync.
                let queueFailed = sendQueueErrors?.take() == true
                if sendsMessages, recovering || queueFailed { await client.enableAllSendQueues(enable: true) }
                recovering = false
                publish(status: .running, generation: generation)
                let joined = Set(response.rooms.joined)
                let invited = Set(response.rooms.invited)
                let left = Set(response.rooms.left)
                publish(change: SyncChange(joined: joined, invited: invited, left: left, isCatchUp: caughtUp))
                // Under Low Power Mode or thermal stress, rest between empty polls so idle foreground stays within NFR-15.
                // Active chats (any changed room) continue polling immediately.
                if !caughtUp, joined.isEmpty, invited.isEmpty, left.isEmpty, schedule.idleRest > .zero {
                    await sleepInterruptibly(for: schedule.idleRest)
                }
            } catch {
                if Task.isCancelled { return }
                let mapped = ErrorMapper.map(error)
                if case .unauthorized(let soft) = mapped {
                    // Revoked / soft-logged-out token (R-10): stop sync and notify `SessionCoordinator` instead of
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
                publish(status: .unreachable, generation: generation)
                recovering = true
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

    /// Downloads media for a reference made by `TimelineMapper.ref`.
    func mediaData(_ ref: MediaRef, thumbnail: (width: Int, height: Int)?) async throws(HaloError) -> Data {
        guard let client else { throw .unauthorized(soft: false) }
        do {
            let source = try MediaSource.fromJson(json: ref.token)
            if let thumbnail {
                return try await client.getMediaThumbnail(mediaSource: source, width: UInt64(thumbnail.width), height: UInt64(thumbnail.height))
            }
            return try await client.getMediaContent(mediaSource: source)
        } catch { throw ErrorMapper.map(error) }
    }

    /// Downloads media straight to a file (decrypting it there) and moves it into `directory` (M19-5): the SDK writes the bytes to
    /// its own temporary file as they arrive, so a 100 MB video is never one block in memory. `useCache: true` serves already-cached
    /// files (including own uploads and previously opened files within `defaultMediaRetentionPolicy.maxFileSize`) without a network request.
    func mediaFile(_ ref: MediaRef, name: String, mimeType: String?, in directory: URL) async throws(HaloError) -> URL {
        guard let client else { throw .unauthorized(soft: false) }
        let target = directory.appendingPathComponent(MatrixMediaPort.safeFileName(name))
        do {
            let source = try MediaSource.fromJson(json: ref.token)
            let handle = try await client.getMediaFile(
                mediaSource: source, filename: target.lastPathComponent, mimeType: mimeType ?? "application/octet-stream", useCache: true,
                tempDir: directory.path)
            if try handle.persist(path: target.path) { return target }
            // Not moved (the file is already where it should be, or the name is taken): use the SDK's own path.
            return URL(fileURLWithPath: try handle.path())
        } catch { throw ErrorMapper.map(error) }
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

    /// A second client for reading history for search: the same account, keys and state store, an event cache of its own, no sync, no
    /// send queue. What its event-focused timelines load is never dropped by the SDK (F-FFI-26), so `dropHistoryClient` drops it all.
    func searchHistoryClient() async throws(HaloError) -> Client {
        if let historyClient { return historyClient }
        guard let client, let storeID, let passphrase else { throw .unauthorized(soft: false) }
        let generation = sessionGeneration
        let data = baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("data")
        let directory = Self.historyCacheDirectory(storeID)
        let caches = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        // Caches of clients dropped a while ago; the last one may still be closing its files.
        if historyCaches.isEmpty { try? FileManager.default.removeItem(at: directory) }
        while historyCaches.count > 1 { try? FileManager.default.removeItem(at: historyCaches.removeFirst()) }
        do {
            try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
            let session = try client.session()
            let keychain = sessionKeychainAccess()
            let delegate = RefreshDelegate(
                storeID: storeID, passphrase: passphrase, initialSession: session, readStoredSession: keychain.read, onRefresh: keychain.refreshed)
            let made = try await ClientBuilder()
                .homeserverUrl(url: session.homeserverUrl)
                .sessionPaths(dataPath: data.path, cachePath: caches.path)
                .sqliteStore(config: SqliteStoreBuilder(dataPath: data.path, cachePath: caches.path).passphrase(passphrase: passphrase))
                .slidingSyncVersionBuilder(versionBuilder: .none)
                .autoEnableBackups(autoEnableBackups: true)
                .crossProcessLockConfig(crossProcessLockConfig: .multiProcess(holderName: "search"))
                .setSessionDelegate(sessionDelegate: delegate)
                .build()
            try await made.restoreSession(session: session)
            guard generation == sessionGeneration else { throw HaloError.cancelled }
            historyCaches.append(caches)
            historyClient = made
            return made
        } catch { throw ErrorMapper.map(error) }
    }

    func dropHistoryClient() { historyClient = nil }

    private static func historyCacheDirectory(_ storeID: String) -> URL {
        URL.cachesDirectory.appendingPathComponent("search-history", isDirectory: true).appendingPathComponent(storeID, isDirectory: true)
    }

    /// The SDK's encryption object for the signed-in client.
    /// The SDK's end-to-end identity of `userID`, asking the server when the device doesn't know it yet.
    func userIdentity(_ userID: String) async throws -> UserIdentity? {
        guard let client else { throw HaloError.unauthorized(soft: false) }
        return try await client.encryption().userIdentity(userId: userID, fallbackToServer: true)
    }

    func encryption() throws(HaloError) -> Encryption {
        guard let client else { throw .unauthorized(soft: false) }
        return client.encryption()
    }

    /// The SDK's session verification controller for SAS (emoji / decimal) verification (ENCRYPTION_AND_DEVICES FR-2).
    func sessionVerificationController() async throws(HaloError) -> SessionVerificationController {
        guard let client else { throw .unauthorized(soft: false) }
        do { return try await client.getSessionVerificationController() } catch { throw ErrorMapper.map(error) }
    }

    /// Reads the SDK's store sizes (`cryptoStore`, `stateStore`, `eventCacheStore`, `mediaStore`) (M20-13).
    func sdkStoreSizes() async throws(HaloError) -> StoreSizes {
        guard let client else { throw .unauthorized(soft: false) }
        do { return try await client.getStoreSizes() } catch { throw ErrorMapper.map(error) }
    }

    /// Applies a `MediaCacheRetention` policy to the signed-in client's media store (D55, M20-13).
    func applyMediaRetention(_ retention: MediaCacheRetention) async throws(HaloError) {
        guard let client else { throw .unauthorized(soft: false) }
        do {
            try await client.setMediaRetentionPolicy(policy: Self.sdkRetentionPolicy(for: retention))
        } catch {
            throw ErrorMapper.map(error)
        }
    }

    /// Clears ONLY the SDK's media store without touching `cryptoStore` (keys) or `stateStore` (unsent messages),
    /// then restores `retention` (SETTINGS AC-SET-3, M20-13).
    func clearMediaStore(restoring retention: MediaCacheRetention) async throws(HaloError) {
        guard let client else { throw .unauthorized(soft: false) }
        let zeroPolicy = MediaRetentionPolicy(
            maxCacheSize: 0,
            maxFileSize: 0,
            lastAccessExpiry: 0,
            cleanupFrequency: 0
        )
        do {
            try await client.setMediaRetentionPolicy(policy: zeroPolicy)
            try await client.setMediaRetentionPolicy(policy: Self.sdkRetentionPolicy(for: retention))
        } catch {
            throw ErrorMapper.map(error)
        }
    }

    /// Active session's store directory ID, if signed in (used to avoid deleting the active store's open SQLite files).
    func activeStoreID() -> String? { storeID }

    /// Base directory holding per-session SDK store folders.
    nonisolated var storeBaseDirectory: URL { baseDirectory }

    // MARK: Internals

    private func adopt(_ client: Client, storeID: String, passphrase: String, session: Session, generation: UInt64) async {
        // If `logout()` or a newer login/restore superseded this generation while `restoreSession` was in flight,
        // discard the client instead of installing it behind the coordinator's back (R-12).
        guard sessionGeneration == generation else { return }
        // Unsent messages survive an app kill and go out when the network returns (MESSAGING FR-3).
        if sendsMessages {
            await client.enableAllSendQueues(enable: true)
            let errors = SendQueueErrors()
            sendQueueErrorsHandle?.cancel()
            sendQueueErrorsHandle = client.subscribeToSendQueueStatus(listener: errors)
            sendQueueErrors = errors
            let retention = Self.sdkRetentionPolicy(for: mediaRetention())
            try? await client.setMediaRetentionPolicy(policy: retention)  // best-effort: cache retention config must not block session restore; SDK default policy stays active (audit S-6)
        }
        authDelegateHandle?.cancel()
        let auth = AuthDelegate { [weak self] isSoftLogout in
            Task { await self?.handleAuthError(isSoftLogout: isSoftLogout, generation: generation) }
        }
        authDelegate = auth
        authDelegateHandle = try? client.setDelegate(delegate: auth)  // best-effort: SDK returns TaskHandle? on non-throwing builds; auth errors still surface on next sync call
        reportedAuthErrorGeneration = nil
        delegate?.seed(session)
        historyClient = nil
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
        historyClient = nil
        historyCaches = []
        passphrase = nil
    }

    fileprivate func emit(_ event: SessionEvent) {
        events.emit(event)
    }

    private func makeClient(
        homeserver: String, storeID: String, passphrase: String, initialSession: Session? = nil
    ) async throws -> Client {
        let data = baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("data")
        let cache = baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("caches")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let keychain = sessionKeychainAccess()
        let delegate = RefreshDelegate(
            storeID: storeID, passphrase: passphrase, initialSession: initialSession, readStoredSession: keychain.read, onRefresh: keychain.refreshed)
        self.delegate = delegate
        let slidingSyncBuilder: SlidingSyncVersionBuilder = enablesSlidingSync ? .native : .none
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
        // The SDK's own search index (until M19-11); Halo searches its own (D123).
        try? FileManager.default.removeItem(at: baseDirectory.appendingPathComponent(storeID, isDirectory: true).appendingPathComponent("search-index"))
        if backPaginates { builder = builder.enableAutomaticBackPagination(enableAutomaticBackPagination: true) }
        return try await builder.build()
    }

    /// How one session's SDK clients reach the shared Keychain: reading the stored session, and persisting a refreshed
    /// token pair and telling the app. Both end when the session is let go of: a logout still running after sign-out
    /// (AUTHENTICATION FR-8) must not write its token back or pick up the next session's.
    func sessionKeychainAccess() -> (read: (@Sendable () -> StoredSession?)?, refreshed: @Sendable (StoredSession) -> Void) {
        let gate = keychainGate
        let persist = persistRefreshedSession
        let read = readStoredSession.map { read -> @Sendable () -> StoredSession? in { gate.isOpen ? read() : nil } }
        return (read, { [weak self] stored in
            gate.whileOpen {
                persist?(stored)
                guard let self else { return }
                Task { await self.emit(.tokensRefreshed(stored)) }
            }
        })
    }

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

    private static func randomPassphrase() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64EncodedString()
    }

    private static func removeStore(_ base: URL, _ storeID: String) {
        try? FileManager.default.removeItem(at: base.appendingPathComponent(storeID, isDirectory: true))
        try? FileManager.default.removeItem(at: historyCacheDirectory(storeID))
    }
}

/// Whether a session's clients may still use the shared Keychain. `close` waits for a write in progress, so the sign-out
/// that follows removes it.
private final class KeychainGate: Sendable {
    private let open = Mutex(true)
    var isOpen: Bool { open.withLock { $0 } }
    func close() { open.withLock { $0 = false } }
    func whileOpen(_ work: () -> Void) { open.withLock { if $0 { work() } } }
}

/// Records that some room's send queue hit an error (the SDK then disables that room's queue). Only a flag: the callback must
/// not block or call back into the SDK (AGENTS.md §8); the error itself is shown per message through its local echo.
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
        // Never block the callback thread or call back into the FFI synchronously (AGENTS.md §8).
        onAuthError(isSoftLogout)
    }

    func onBackgroundTaskErrorReport(taskName: String, error: BackgroundTaskFailureReason) {}
}

/// Receives token refreshes from the SDK and turns them into `SessionEvent`s (AUTHENTICATION FR-7).
/// The SDK's own keychain callbacks are served from the last session it told us about.
final class RefreshDelegate: ClientSessionDelegate, Sendable {
    private let storeID: String
    private let passphrase: String
    private let readStoredSession: (@Sendable () -> StoredSession?)?
    private let onRefresh: @Sendable (StoredSession) -> Void
    private let latest: Mutex<Session?>

    init(
        storeID: String,
        passphrase: String,
        initialSession: Session? = nil,
        readStoredSession: (@Sendable () -> StoredSession?)? = nil,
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
        // Prefer the shared Keychain when wired so cross-process token rotations (app ↔ NSE) are visible immediately (R-11).
        if let stored = readStoredSession?(),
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
