import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// The search history lane's second SDK client (ADR-0024), off the session actor (F-03): the same account, keys and state store,
/// an event cache of its own, no sync, no send queue. What its event-focused timelines load is never dropped by the SDK
/// (F-FFI-26), so `drop` drops it all.
///
/// The client is cached for the session generation it was built for. A sign-out, a restore or a new login moves the
/// generation on, and a client of an older one is never returned.
actor SearchHistoryClients {
    private var cache = GenerationCache<Client>()
    private var caches: [URL] = []

    /// The open client, or a new one for the session `session` is signed in with.
    func client(from session: MatrixSessionPort) async throws(HaloError) -> Client {
        let snapshot = try await session.historySnapshot()
        if let cached = cache.value(for: snapshot.generation) { return cached }
        let data = snapshot.baseDirectory.appendingPathComponent(snapshot.storeID, isDirectory: true).appendingPathComponent("data")
        let directory = Self.cacheDirectory(snapshot.storeID)
        let new = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        // Caches of clients dropped a while ago; the last one may still be closing its files.
        let pruning = Self.pruning(caches)
        caches = pruning.keep
        if pruning.clearsDirectory { try? FileManager.default.removeItem(at: directory) }
        for old in pruning.remove { try? FileManager.default.removeItem(at: old) }
        do {
            try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
            let sdkSession = try snapshot.client.session()
            let delegate = RefreshDelegate(
                storeID: snapshot.storeID, passphrase: snapshot.passphrase, initialSession: sdkSession,
                readStoredSession: snapshot.keychain.read, onRefresh: snapshot.keychain.refreshed)
            let made = try await ClientBuilder()
                .homeserverUrl(url: sdkSession.homeserverUrl)
                .sessionPaths(dataPath: data.path, cachePath: new.path)
                .sqliteStore(config: SqliteStoreBuilder(dataPath: data.path, cachePath: new.path).passphrase(passphrase: snapshot.passphrase))
                .slidingSyncVersionBuilder(versionBuilder: .none)
                .autoEnableBackups(autoEnableBackups: true)
                .crossProcessLockConfig(crossProcessLockConfig: .multiProcess(holderName: "search"))
                .setSessionDelegate(sessionDelegate: delegate)
                .build()
            try await made.restoreSession(session: sdkSession)
            guard await session.isCurrent(generation: snapshot.generation) else { throw HaloError.cancelled }
            caches.append(new)
            cache.store(made, for: snapshot.generation)
            return made
        } catch { throw ErrorMapper.map(error) }
    }

    /// Lets go of the open client (the cache folders stay until a later client prunes them).
    func drop() { cache.clear() }

    /// Lets go of the client of `generation` or any older session, on sign-out. The folders go with the store.
    func discard(upTo generation: UInt64) {
        if cache.discard(upTo: generation) { caches = [] }
    }

    static func cacheDirectory(_ storeID: String) -> URL {
        URL.cachesDirectory.appendingPathComponent("search-history", isDirectory: true).appendingPathComponent(storeID, isDirectory: true)
    }

    /// Which cache folders to delete before a new client opens: all of them when none is known (leftovers of an earlier run),
    /// otherwise every one but the most recent.
    struct Pruning: Equatable {
        var keep: [URL]
        var remove: [URL]
        var clearsDirectory: Bool
    }

    static func pruning(_ known: [URL]) -> Pruning {
        Pruning(keep: Array(known.suffix(1)), remove: Array(known.dropLast()), clearsDirectory: known.isEmpty)
    }
}

/// A value that belongs to one session generation: asked for with another, it is gone.
struct GenerationCache<Value: Sendable>: Sendable {
    private var entry: (generation: UInt64, value: Value)?

    /// The value stored for exactly `generation`; one stored for another generation is dropped.
    mutating func value(for generation: UInt64) -> Value? {
        guard let entry else { return nil }
        if entry.generation == generation { return entry.value }
        self.entry = nil
        return nil
    }

    mutating func store(_ value: Value, for generation: UInt64) { entry = (generation, value) }
    mutating func clear() { entry = nil }

    /// Drops the value of `generation` or an older one; whether one was dropped.
    @discardableResult
    mutating func discard(upTo generation: UInt64) -> Bool {
        guard let entry, entry.generation <= generation else { return false }
        self.entry = nil
        return true
    }
}
