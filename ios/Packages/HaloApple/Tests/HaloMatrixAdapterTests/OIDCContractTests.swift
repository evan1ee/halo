import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment
private let masConfigured = env["HALO_MAS_SERVER"] != nil && env["HALO_MAS_USER"] != nil && env["HALO_MAS_PASSWORD"] != nil

/// OIDC end to end against the isolated MAS stack (infra/dev/docker-compose.mas.yml; M18-6, V-OIDC-1, AC-AUTH-5, AC-REL-6).
/// Needs `HALO_MAS_SERVER`, `HALO_MAS_USER` and `HALO_MAS_PASSWORD` (a MAS test user, infra/dev/README.md), otherwise the tests are
/// reported as skipped. The stack gives access tokens a lifetime of 60 s, so every refresh here is a real one.
///
/// The app side is the real `SessionCoordinator` over a `MatrixSessionPort` configured like `AppRoot` builds it; the notification
/// extension side is a `MatrixSessionPort` configured like `NotificationService` builds it, restored from the same stored session
/// and the same store folder. Both read and write one in-memory Keychain, as the two processes share the real one.
@Suite("OIDC end to end against MAS", .serialized, .cleansUp, .enabled(if: masConfigured, "needs HALO_MAS_SERVER/USER/PASSWORD (infra/dev/docker-compose.mas.yml)"))
struct OIDCContractTests {
    private let server = env["HALO_MAS_SERVER"] ?? ""

    /// A signed-in app: the coordinator that owns the session, its port, and the Keychain it persists to.
    private struct App {
        let coordinator: SessionCoordinator
        let port: MatrixSessionPort
        let keychain: InMemoryKeychain
        let directory: URL

        func stored() throws -> StoredSession { try OIDCContractTests.stored(keychain) }
        func payload() throws -> MatrixSessionPort.SessionPayload { try OIDCContractTests.payload(of: stored()) }
    }

    // MARK: Tests

    @Test("The account's web pages come from MAS's metadata; a build without local http offers none on this plain-http stack", .timeLimit(.minutes(2)))
    func accountPages() async throws {
        let app = try await signIn()
        let pages = MatrixAccountPagePort(session: app.port, allowsLocalHTTP: true)
        func query(_ page: AccountPage) async throws -> [String: String] {
            let url = try #require(try await pages.address(of: page))
            #expect(url.path.hasPrefix("/account"))
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
        }
        #expect(try await query(.profile) == ["action": "org.matrix.profile"])
        #expect(try await query(.devices) == ["action": "org.matrix.devices_list"])
        #expect(try await query(.device("ABC")) == ["action": "org.matrix.device_view", "device_id": "ABC"])
        if server.hasPrefix("http://") {
            #expect(try await MatrixAccountPagePort(session: app.port, allowsLocalHTTP: false).address(of: .profile) == nil)
        }
    }

    @Test("Sign-in through MAS's own login page completes through the app's coordinator and sync starts", .timeLimit(.minutes(2)))
    func signInThenSync() async throws {
        let app = try await signIn()
        let payload = try app.payload()
        #expect(payload.refreshToken != nil, "an OIDC session carries a refresh token")
        #expect(payload.oauthData != nil, "and the OAuth client registration needed to refresh it")
        #expect(!payload.deviceID.isEmpty)
        #expect(try await whoami(payload.accessToken) == 200)

        let sync = MatrixSyncPort(session: app.port)
        Cleanup.current.add { await sync.stop() }
        let statuses = sync.statuses()
        try await sync.start()
        try await within(seconds: 60) {
            for await status in statuses where status == .running { return }
            throw ContractViolation("sync never reported .running")
        }
    }

    @Test("After the access token expires the next request refreshes it and the stored session holds the new tokens", .timeLimit(.minutes(4)))
    func refreshAfterExpiry() async throws {
        let app = try await signIn()
        let before = try app.payload()
        try await waitUntilExpired(before.accessToken)

        try await within(seconds: 60) { try await app.port.syncOnce() }
        // The coordinator persists the tokens the SDK reports; give that write the time it needs.
        let after = try await eventually("the refreshed tokens in the Keychain") {
            let current = try app.payload()
            return current.accessToken != before.accessToken ? current : nil
        }
        #expect(after.refreshToken != nil && after.refreshToken != before.refreshToken, "the refresh token rotates with the access token")
        #expect(try await whoami(after.accessToken) == 200, "the new access token works")
        try await expectSignedIn(app)

        // What was stored is enough to sign in again later (a relaunch).
        let relaunched = port(directory: app.directory, keychain: app.keychain)
        try await relaunched.restore(app.stored())
        try await within(seconds: 60) { try await relaunched.syncOnce() }
    }

    @Test("AC-REL-6: the app and the notification extension refresh at once and both stay signed in", .timeLimit(.minutes(5)))
    func appAndNotificationExtensionRefreshAtOnce() async throws {
        let app = try await signIn()
        let before = try app.payload()
        let nse = notificationExtensionPort(directory: app.directory, keychain: app.keychain)
        try await nse.restore(app.stored())  // what `NotificationService.run` does with the Keychain's session
        let appEvents = EventLog(app.port.sessionUpdates())
        let nseEvents = EventLog(nse.sessionUpdates())
        try await waitUntilExpired(before.accessToken)

        // Both clients meet the expired token in the same moment: a push arrives while the app syncs.
        try await within(seconds: 90) {
            async let appPass: Void = app.port.syncOnce()
            async let nsePass: Void = nse.syncOnce()
            _ = try await (appPass, nsePass)
        }

        let after = try await eventually("the refreshed tokens in the Keychain") {
            let current = try app.payload()
            return current.accessToken != before.accessToken ? current : nil
        }
        #expect(after.refreshToken != before.refreshToken)
        #expect(appEvents.signedOut == nil, "the app wasn't signed out: \(String(describing: appEvents.signedOut))")
        #expect(nseEvents.signedOut == nil, "the extension wasn't signed out: \(String(describing: nseEvents.signedOut))")
        try await expectSignedIn(app)

        // Whatever the two wrote last is still a working session: a third start (the next push) restores and syncs.
        #expect(try await whoami(try app.payload().accessToken) == 200)
        let next = notificationExtensionPort(directory: app.directory, keychain: app.keychain)
        try await next.restore(app.stored())
        try await within(seconds: 60) { try await next.syncOnce() }
        #expect(try await whoami(try app.payload().accessToken) == 200)
        appEvents.stop()
        nseEvents.stop()
    }

    @Test("AC-REL-6: the extension refreshes right after the app, before the app's Keychain write has landed", .timeLimit(.minutes(5)))
    func extensionRefreshesWhileTheAppsWriteIsPending() async throws {
        // The coordinator's Keychain writes take seconds here (a real one takes milliseconds), so a write that goes through the
        // coordinator is still in flight when the extension takes the refresh lock the app just let go of.
        let app = try await signIn(keychainWriteDelay: .seconds(3))
        let before = try app.payload()
        let nse = notificationExtensionPort(directory: app.directory, keychain: app.keychain)
        try await nse.restore(app.stored())
        let appEvents = EventLog(app.port.sessionUpdates())
        let nseEvents = EventLog(nse.sessionUpdates())
        try await waitUntilExpired(before.accessToken)

        try await within(seconds: 60) { try await app.port.syncOnce() }
        try await within(seconds: 60) { try await nse.syncOnce() }  // its token is expired too: it refreshes under the app's new tokens

        #expect(appEvents.signedOut == nil, "the app wasn't signed out: \(String(describing: appEvents.signedOut))")
        #expect(nseEvents.signedOut == nil, "the extension wasn't signed out: \(String(describing: nseEvents.signedOut))")
        // Once every write has landed, what is stored is the newest pair and it is alive.
        let after = try await eventually("the refreshed tokens in the Keychain", seconds: 30) {
            let current = try app.payload()
            return current.accessToken != before.accessToken ? current : nil
        }
        try await Task.sleep(for: .seconds(4))  // the app's delayed write of its older pair must not replace a newer one
        let final = try app.payload()
        #expect(final.refreshToken == after.refreshToken, "a late write didn't put an older pair over the newest")
        let next = notificationExtensionPort(directory: app.directory, keychain: app.keychain)
        try await next.restore(app.stored())
        try await within(seconds: 60) { try await next.syncOnce() }
        #expect(try await whoami(try app.payload().accessToken) == 200)
        appEvents.stop()
        nseEvents.stop()
    }

    @Test("A session ended at MAS signs the app out: the stored session and the account's stores are erased", .timeLimit(.minutes(3)))
    func sessionEndedOnTheServer() async throws {
        let app = try await signIn()
        let payload = try app.payload()
        let states = StateLog(app.coordinator)
        await revoke(payload)
        #expect(try await refreshGrant(payload) == 400, "MAS no longer accepts the refresh token (invalid_grant)")

        // The next sync (or a request) finds out.
        let failure = await Result { try await app.port.syncOnce() }
        #expect(failure.isFailure, "a request on a revoked session fails")
        let ended = try await eventually("the coordinator leaving .ready", seconds: 60) {
            states.latest.flatMap { state -> SessionCoordinator.State? in
                switch state {
                case .softLoggedOut, .signedOut: return state
                default: return nil
                }
            }
        }
        states.stop()
        // MAS ends a session for good (its refresh token is dead too, so there is nothing to sign back in to): the app is signed out
        // with the "session ended" reason. A soft logout is for a token the server may accept again; an OIDC session MAS revoked isn't one.
        #expect(ended == .signedOut(failure: .unauthorized(soft: false)), "signed out, not asked to re-authenticate: \(ended)")
        #expect(app.keychain.stored(.session) == nil, "the stored session is gone")
        #expect(!FileManager.default.fileExists(atPath: app.directory.appendingPathComponent(payload.storeID).path), "the SDK stores are erased")
    }

    @Test("Sign-out erases the stored session and the stores; against an HTTPS MAS it also ends the session there", .timeLimit(.minutes(2)))
    func signOut() async throws {
        let app = try await signIn()
        let payload = try app.payload()
        #expect(try await whoami(payload.accessToken) == 200)

        await app.coordinator.logout()
        try await wait(app.coordinator, "signed out") { if case .signedOut = $0 { true } else { false } }
        #expect(app.keychain.stored(.session) == nil, "the stored session is gone")
        #expect(!FileManager.default.fileExists(atPath: app.directory.appendingPathComponent(payload.storeID).path), "the SDK stores are erased")

        // The matrix-rust-sdk revokes through MAS's revocation endpoint and refuses one that is not HTTPS ("Scheme for revocation
        // endpoint URL must be HTTPS"), as the plain-HTTP dev stack's is. So the server-side half only runs against an HTTPS MAS; on
        // the dev stack it belongs to the by-hand check on a public server (AUTHENTICATION AC-AUTH-5).
        guard server.hasPrefix("https://") else { return }
        #expect(try await refreshGrant(payload) == 400, "the refresh token is dead (invalid_grant): the session can't be revived")
    }

    // MARK: Building the two sides

    /// The app's port, wired as `AppRoot` wires it: it reads the shared Keychain and writes what the SDK refreshes straight to it.
    private func port(directory: URL, keychain: InMemoryKeychain) -> MatrixSessionPort {
        MatrixSessionPort(
            baseDirectory: directory, readStoredSession: { _ in Self.read(keychain) },
            persistRefreshedSession: { refreshed in
                if let encoded = try? JSONEncoder().encode(refreshed) { keychain.store(encoded, for: .session) }
            })
    }

    /// The extension's port, wired as `NotificationService.run` wires it: its own lock name, sliding sync, no send queues, and
    /// writes of refreshed tokens straight to the shared Keychain. (A test process has one SDK runtime, so the lightweight one is not
    /// chosen here; the first port to initialise decides.)
    private func notificationExtensionPort(directory: URL, keychain: InMemoryKeychain) -> MatrixSessionPort {
        MatrixSessionPort(
            baseDirectory: directory, holderName: "nse", sendsMessages: false, lightweightRuntime: true, enablesSlidingSync: true,
            readStoredSession: { _ in Self.read(keychain) },
            persistRefreshedSession: { refreshed in
                if let encoded = try? JSONEncoder().encode(refreshed) { keychain.store(encoded, for: .session) }
            })
    }

    /// Signs in the way the app does: server discovery, the authorization URL, MAS's pages, the callback URL handed back.
    private func signIn(keychainWriteDelay: Duration = .zero) async throws -> App {
        let keychain = InMemoryKeychain()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-oidc-\(UUID().uuidString)")
        let port = port(directory: directory, keychain: keychain)
        let coordinator = SessionCoordinator(port: port, keychain: SlowWrites(keychain, delay: keychainWriteDelay), restoreTimeout: .seconds(30))
        Cleanup.current.add {
            // Straight to MAS first, so a test that failed half way through leaves no session behind either.
            if let stored = Self.read(keychain), let payload = try? Self.payload(of: stored) { await Self.revoke(payload, server: self.server) }
            await coordinator.logout()
            try? await port.logout()
        }
        await coordinator.start()  // nothing stored: signed out
        await coordinator.discover(server: server)
        try await wait(coordinator, "the sign-in methods") { if case .choosingMethod = $0 { true } else { false } }
        let authorizationURL = try #require(await coordinator.beginOAuth(), "the server offers OIDC")
        #expect(authorizationURL.path.hasSuffix("/authorize"))
        let driver = MASAuthorizationDriver(username: env["HALO_MAS_USER"] ?? "", password: env["HALO_MAS_PASSWORD"] ?? "")
        let callback = try await within(seconds: 60) { try await driver.authorize(authorizationURL) }
        #expect(callback.scheme == "one.mbm.halo", "MAS redirected to the app's callback scheme")
        await coordinator.completeOAuth(callbackURL: callback)
        try await wait(coordinator, "ready") { if case .ready = $0 { true } else { false } }
        return App(coordinator: coordinator, port: port, keychain: keychain, directory: directory)
    }

    // MARK: Waiting

    private func wait(
        _ coordinator: SessionCoordinator, _ what: String, seconds: Double = 60,
        until: @escaping @Sendable (SessionCoordinator.State) -> Bool
    ) async throws {
        let states = await coordinator.states()
        try await within(seconds: seconds) {
            for await state in states where until(state) { return }
            throw ContractViolation("the coordinator never reached: \(what)")
        }
    }

    private func expectSignedIn(_ app: App) async throws {
        let states = await app.coordinator.states()
        let first = try await within(seconds: 5) { await states.first { _ in true } }
        guard case .ready = first else {
            Issue.record("the app should still be signed in, but is \(String(describing: first))")
            return
        }
    }

    /// Polls `check` until it returns a value; the server and the stores take a moment, and a test never sleeps a fixed time.
    private func eventually<T: Sendable>(_ what: String, seconds: Double = 30, _ check: @escaping @Sendable () async throws -> T?) async throws -> T {
        try await within(seconds: seconds) {
            while true {
                if let value = try await check() { return value }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// Waits until the server refuses `accessToken` because it expired: the stack's lifetime is 60 s, so a request after that is a
    /// real refresh. Polls the server instead of sleeping a fixed time.
    private func waitUntilExpired(_ accessToken: String) async throws {
        try await within(seconds: 150) {
            while try await self.whoami(accessToken) != 401 { try await Task.sleep(for: .seconds(2)) }
        }
    }

    // MARK: Server calls (HTTP straight to Synapse and MAS, past the SDK)

    private static func read(_ keychain: InMemoryKeychain) -> StoredSession? {
        keychain.stored(.session).flatMap { try? JSONDecoder().decode(StoredSession.self, from: $0) }
    }

    private static func stored(_ keychain: InMemoryKeychain) throws -> StoredSession {
        try #require(read(keychain), "no session in the Keychain")
    }

    private static func payload(of stored: StoredSession) throws -> MatrixSessionPort.SessionPayload {
        try JSONDecoder().decode(MatrixSessionPort.SessionPayload.self, from: stored.payload)
    }

    /// The HTTP status of `whoami` with `accessToken`.
    private func whoami(_ accessToken: String) async throws -> Int {
        var request = URLRequest(url: try #require(URL(string: server + "/_matrix/client/v3/account/whoami")))
        request.setValue("Bearer " + accessToken, forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }

    private struct Endpoints: Decodable {
        var tokenEndpoint: String
        var revocationEndpoint: String
        enum CodingKeys: String, CodingKey { case tokenEndpoint = "token_endpoint", revocationEndpoint = "revocation_endpoint" }
    }

    private static func endpoints(server: String) async throws -> Endpoints {
        let url = try #require(URL(string: server + "/_matrix/client/v1/auth_metadata"))
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Endpoints.self, from: data)
    }

    /// The OAuth client id Halo registered for this session, from the session's `oauthData`.
    private static func clientID(_ payload: MatrixSessionPort.SessionPayload) -> String? {
        func find(_ value: Any) -> String? {
            if let object = value as? [String: Any] {
                if let id = object["client_id"] as? String { return id }
                return object.values.lazy.compactMap(find).first
            }
            return nil
        }
        return payload.oauthData.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }.flatMap(find)
    }

    private func revoke(_ payload: MatrixSessionPort.SessionPayload) async { await Self.revoke(payload, server: server) }

    /// Ends the session at MAS the way an admin or the person's account page does (RFC 7009). Revoking a dead token is not an error.
    private static func revoke(_ payload: MatrixSessionPort.SessionPayload, server: String) async {
        guard let endpoints = try? await endpoints(server: server), let url = URL(string: endpoints.revocationEndpoint),
              let client = clientID(payload) else { return }
        for (token, hint) in [(payload.refreshToken, "refresh_token"), (payload.accessToken, "access_token")] {
            guard let token else { continue }
            _ = try? await form(url, ["token": token, "token_type_hint": hint, "client_id": client])
        }
    }

    /// The HTTP status of trying the refresh token once more. 400 `invalid_grant` once the session is gone.
    private func refreshGrant(_ payload: MatrixSessionPort.SessionPayload) async throws -> Int {
        let endpoints = try await Self.endpoints(server: server)
        let fields = ["grant_type": "refresh_token", "refresh_token": payload.refreshToken ?? "", "client_id": Self.clientID(payload) ?? ""]
        return try await Self.form(try #require(URL(string: endpoints.tokenEndpoint)), fields)
    }

    private static func form(_ url: URL, _ fields: [String: String]) async throws -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        request.httpBody = Data(
            fields.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")" }.sorted().joined(separator: "&").utf8)
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}

/// A Keychain whose writes through the coordinator take `delay`, as on a loaded device.
private struct SlowWrites: KeychainPort {
    let inner: InMemoryKeychain
    let delay: Duration

    init(_ inner: InMemoryKeychain, delay: Duration) {
        self.inner = inner
        self.delay = delay
    }

    func read(_ item: KeychainItem) async throws(HaloError) -> Data? { try await inner.read(item) }

    func write(_ data: Data, for item: KeychainItem) async throws(HaloError) {
        if delay > .zero { try? await Task.sleep(for: delay) }
        try await inner.write(data, for: item)
    }

    func delete(_ item: KeychainItem) async throws(HaloError) { try await inner.delete(item) }
}

/// A value written by a collecting task and read by the test.
private final class Latest<Value: Sendable>: Sendable {
    private let value: Mutex<Value>
    init(_ initial: Value) { value = Mutex(initial) }
    var current: Value { value.withLock { $0 } }
    func update(_ change: (inout Value) -> Void) { value.withLock { change(&$0) } }
}

/// What a port's `sessionUpdates()` said, collected while a test works: a sign-out of either kind is what matters.
private final class EventLog: Sendable {
    private let events = Latest<[SessionEvent]>([])
    private let task: Task<Void, Never>

    init(_ stream: AsyncStream<SessionEvent>) {
        let events = events
        task = Task { for await event in stream { events.update { $0.append(event) } } }
    }

    /// The first sign-out event, if any.
    var signedOut: SessionEvent? { events.current.first { $0 == .loggedOut || $0 == .softLoggedOut } }

    func stop() { task.cancel() }
    deinit { task.cancel() }
}

/// The coordinator's latest state, collected while a test works.
private final class StateLog: Sendable {
    private let state = Latest<SessionCoordinator.State?>(nil)
    private let task: Task<Void, Never>

    init(_ coordinator: SessionCoordinator) {
        let state = state
        task = Task {
            for await next in await coordinator.states() { state.update { $0 = next } }
        }
    }

    var latest: SessionCoordinator.State? { state.current }

    func stop() { task.cancel() }
    deinit { task.cancel() }
}

private extension Result where Failure == any Error {
    init(_ body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }

    var isFailure: Bool { if case .failure = self { true } else { false } }
}
