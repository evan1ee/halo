import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// Loads media for the UI with one in-memory cache of encoded bytes per session and one download per reference at a
/// time (D136). The cache is derived, rebuildable data (AGENTS.md §4.1); below it sits the SDK's encrypted disk store,
/// above it `ImagePipeline`'s decoded pictures (docs/matrix/MEDIA.md §In-memory caches).
///
/// Loading and de-duplication run on the actor. The byte cache sits behind a lock and is also read without waiting
/// (`cachedThumbnail`, `cachedContentData`), so a view can paint a picture on its first frame whenever SwiftUI builds
/// it (a list row scrolled back into view, a room opened again, the chat list at launch) instead of showing a
/// placeholder first.
public actor MediaLoader {
    private struct Key: Hashable {
        let ref: MediaRef
        let width: Int
        let height: Int
    }

    /// An LRU of encoded bytes under a byte limit.
    private struct ByteCache {
        var entries: [Key: Data] = [:]
        /// Keys from least to most recently used.
        var order: [Key] = []
        var bytes = 0
        let byteLimit: Int
        /// Moves on with every `removeAll`, so a load that started before a clear (another account's picture) is not
        /// stored or shared after it.
        var epoch: UInt64 = 0

        mutating func get(_ key: Key) -> Data? {
            guard let data = entries[key] else { return nil }
            touch(key)
            return data
        }

        mutating func put(_ data: Data, for key: Key) {
            guard !data.isEmpty, data.count <= byteLimit else { return }  // empty, or too big to cache at all
            if let old = entries[key] { bytes -= old.count }
            entries[key] = data
            bytes += data.count
            touch(key)
            while bytes > byteLimit, let oldest = order.first {
                order.removeFirst()
                if let evicted = entries.removeValue(forKey: oldest) { bytes -= evicted.count }
            }
        }

        /// Every entry of `old` also answers for `new`, unless `new` has its own already.
        mutating func alias(_ old: MediaRef, as new: MediaRef) {
            guard old != new else { return }
            let copies = entries.filter { $0.key.ref == old }
            for (key, data) in copies {
                let target = Key(ref: new, width: key.width, height: key.height)
                if entries[target] == nil { put(data, for: target) }
            }
        }

        mutating func removeAll() {
            epoch &+= 1
            entries.removeAll()
            order.removeAll()
            bytes = 0
        }

        private mutating func touch(_ key: Key) {
            order.removeAll { $0 == key }
            order.append(key)
        }
    }

    private let port: any MediaPort
    private let cache: Mutex<ByteCache>
    private var inFlight: [Key: (task: Task<Data, Error>, epoch: UInt64)] = [:]

    /// 48 MB of encoded bytes for the whole session (D136); decoded pictures are `ImagePipeline`'s own 64 MB.
    public init(port: any MediaPort, byteLimit: Int = 48 * 1024 * 1024) {
        self.port = port
        self.cache = Mutex(ByteCache(byteLimit: byteLimit))
    }

    // MARK: Reading without waiting

    /// A thumbnail already loaded at this size, or `nil`; never starts a load. Counts as a use for the LRU.
    public nonisolated func cachedThumbnail(_ ref: MediaRef, width: Int, height: Int) -> Data? {
        cache.withLock { $0.get(Key(ref: ref, width: width, height: height)) }
    }

    /// The bytes `cachedContent(_:)` already loaded for this reference, or `nil`; never starts a load.
    public nonisolated func cachedContentData(_ ref: MediaRef) -> Data? {
        cache.withLock { $0.get(Key(ref: ref, width: 0, height: 0)) }
    }

    /// What was loaded for `old` also answers for `new` (a sent photo's local echo confirmed by the server: the same
    /// picture, a new reference), so confirming a send never loads anything (MEDIA_ATTACHMENTS §Sending). Nothing
    /// happens for what was never loaded; the view then loads `new` the usual way.
    public nonisolated func alias(_ old: MediaRef, as new: MediaRef) {
        cache.withLock { $0.alias(old, as: new) }
    }

    public func thumbnail(_ ref: MediaRef, width: Int, height: Int) async throws(HaloError) -> Data {
        let key = Key(ref: ref, width: width, height: height)
        if let data = cache.withLock({ $0.get(key) }) { return data }
        let port = self.port
        return try await load(key) { try await port.thumbnail(ref, width: width, height: height) }
    }

    /// The full content, for a single large view such as a sticker preview. Not cached: it is read on demand.
    public func content(_ ref: MediaRef) async throws(HaloError) -> Data {
        do { return try await port.content(ref) } catch { throw error }
    }

    /// Fetches a small precomputed thumbnail or already-cached file via `MediaPort.content`, sharing the in-memory
    /// byte cache and in-flight deduplication (M19-5). Used when the event carries a precomputed thumbnail
    /// reference or for own photos already cached in the SDK's encrypted media store under `MediaFormat::File`.
    public func cachedContent(_ ref: MediaRef) async throws(HaloError) -> Data {
        let key = Key(ref: ref, width: 0, height: 0)
        if let data = cache.withLock({ $0.get(key) }) { return data }
        let port = self.port
        return try await load(key) { try await port.content(ref) }
    }

    /// The full content as a file on disk, never as one block in memory (M19-5); not cached, the caller owns the file.
    public func file(_ ref: MediaRef, name: String, mimeType: String?, in directory: URL) async throws(HaloError) -> URL {
        try await port.file(ref, name: name, mimeType: mimeType, in: directory)
    }

    /// One download per key; the result is stored only if no clear happened since it started (D136).
    private func load(_ key: Key, _ fetch: @escaping @Sendable () async throws -> Data) async throws(HaloError) -> Data {
        let epoch = cache.withLock { $0.epoch }
        let task: Task<Data, Error>
        if let existing = inFlight[key], existing.epoch == epoch {
            task = existing.task
        } else {
            task = Task { try await fetch() }
            inFlight[key] = (task, epoch)
        }
        do {
            let data = try await task.value
            if inFlight[key]?.task == task { inFlight[key] = nil }
            cache.withLock { if $0.epoch == epoch { $0.put(data, for: key) } }
            return data
        } catch {
            if inFlight[key]?.task == task { inFlight[key] = nil }
            throw (error as? HaloError) ?? .internal(code: "MEDIA_LOAD")
        }
    }

    /// Drops every cached byte from memory (memory warning, sign-out, SETTINGS §3 Storage → Clear cache).
    public nonisolated func clearCache() {
        cache.withLock { $0.removeAll() }
    }
}
