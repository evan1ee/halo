import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// Link previews for the timeline (M20-17, D148, docs/matrix/MEDIA.md §3): the one place that decides whether the homeserver is
/// asked about a link, and the in-memory cache that keeps a row scrolling back into view from asking again.
///
/// **No request before opt-in:** every call reads the two Settings switches first (`settings`), and the port is never touched
/// while they say no. A room whose encryption isn't known counts as encrypted. The cache holds derived, rebuildable data only
/// (AGENTS.md §4.1): answers per address, a page with nothing to show remembered as such, a failed request remembered for
/// `failureBackoff` so a flaky network isn't asked again on every scroll. Nothing is written to disk.
public final class LinkPreviewCoordinator: Sendable {
    /// What is known about one address.
    public enum Entry: Sendable, Equatable {
        case ready(LinkPreview)
        /// The page has nothing to show; the answer is as good as a preview and is kept.
        case nothing
    }

    private struct Stored {
        let entry: Entry?
        /// For a failed request: when it may be asked again. `nil` for an answer.
        let retryAfter: Date?
    }

    private struct State {
        var stored: [URL: Stored] = [:]
        /// Addresses from least to most recently used.
        var order: [URL] = []
        var inFlight: [URL: Task<Entry?, Never>] = [:]
        /// Moves on with every `reset`, so an answer that arrives after sign-out is not stored.
        var epoch: UInt64 = 0
    }

    public static let defaultCapacity = 200
    public static let defaultFailureBackoff: TimeInterval = 60

    private let port: any LinkPreviewPort
    private let settings: @Sendable () async -> LinkPreviewSettings
    private let now: @Sendable () -> Date
    private let capacity: Int
    private let failureBackoff: TimeInterval
    private let state = Mutex(State())

    /// - Parameter settings: the current switches; read on every call, never remembered.
    public init(
        port: any LinkPreviewPort, settings: @escaping @Sendable () async -> LinkPreviewSettings,
        now: @escaping @Sendable () -> Date = { Date() }, capacity: Int = LinkPreviewCoordinator.defaultCapacity,
        failureBackoff: TimeInterval = LinkPreviewCoordinator.defaultFailureBackoff
    ) {
        self.port = port
        self.settings = settings
        self.now = now
        self.capacity = capacity
        self.failureBackoff = failureBackoff
    }

    /// The address as it is asked about and cached: without a fragment (the page is the same, and the server never needs it).
    public static func normalised(_ url: URL) -> URL {
        guard url.fragment != nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.fragment = nil
        return parts.url ?? url
    }

    /// What the cache already knows, without waiting and without a request; `nil` when unknown (or a failure still waiting out its backoff).
    /// The caller has already checked the switches; this never reaches the server.
    public func cached(_ url: URL) -> Entry? {
        let key = Self.normalised(url)
        return state.withLock { state in
            guard let stored = state.stored[key] else { return nil }
            touch(key, in: &state)
            return stored.entry
        }
    }

    /// The preview for `url` in a room, or `nil` (switches off, an encrypted room that isn't allowed, nothing to show, a failure).
    /// Failures give nothing, by design: a link preview is a nicety, never an error to show.
    public func preview(for url: URL, roomIsEncrypted: Bool?) async -> LinkPreview? {
        guard await settings().allows(roomIsEncrypted: roomIsEncrypted) else { return nil }
        let key = Self.normalised(url)
        enum Plan { case answer(Entry?), wait(Task<Entry?, Never>) }
        let current = now()
        let plan: Plan = state.withLock { state in
            if let stored = state.stored[key] {
                if stored.entry != nil { touch(key, in: &state); return .answer(stored.entry) }
                if let retryAfter = stored.retryAfter, retryAfter > current { return .answer(nil) }
            }
            if let running = state.inFlight[key] { return .wait(running) }
            let epoch = state.epoch
            let task = Task<Entry?, Never> { [port, failureBackoff, now] in
                let result: Entry?
                var retryAfter: Date?
                do {
                    result = try await port.preview(for: key).map(Entry.ready) ?? .nothing
                } catch {
                    result = nil
                    retryAfter = now().addingTimeInterval(failureBackoff)
                }
                self.finish(key, entry: result, retryAfter: retryAfter, epoch: epoch)
                return result
            }
            state.inFlight[key] = task
            return .wait(task)
        }
        let entry: Entry?
        switch plan {
        case .answer(let known): entry = known
        case .wait(let task): entry = await task.value
        }
        if case .ready(let preview)? = entry { return preview }
        return nil
    }

    /// Forgets everything (sign-out, account reset): previews of one account's links never answer for the next.
    public func reset() {
        state.withLock { state in
            state.epoch &+= 1
            state.stored.removeAll()
            state.order.removeAll()
            state.inFlight.removeAll()
        }
    }

    private func finish(_ key: URL, entry: Entry?, retryAfter: Date?, epoch: UInt64) {
        state.withLock { state in
            guard state.epoch == epoch else { return }
            state.inFlight[key] = nil
            state.stored[key] = Stored(entry: entry, retryAfter: retryAfter)
            touch(key, in: &state)
            while state.order.count > capacity, let oldest = state.order.first {
                state.order.removeFirst()
                state.stored[oldest] = nil
            }
        }
    }

    private func touch(_ key: URL, in state: inout State) {
        state.order.removeAll { $0 == key }
        state.order.append(key)
    }
}
