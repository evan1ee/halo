import Foundation
import HaloDomain
import Synchronization

/// Fan-out of `SessionEvent`s to `sessionUpdates()` subscribers.
///
/// Registration is synchronous: a subscriber is in the registry before `subscribe()` returns, so an
/// event emitted right after cannot fall into a gap (ARCHITECTURE_AUDIT F-06). The stream is lossless
/// (CONCURRENCY §3). State lives behind a `Mutex`; nothing here awaits.
final class SessionEventBroadcaster: Sendable {
    private let continuations = Mutex<[UUID: AsyncStream<SessionEvent>.Continuation]>([:])

    func subscribe() -> AsyncStream<SessionEvent> {
        let (stream, continuation) = AsyncStream<SessionEvent>.makeStream(bufferingPolicy: .unbounded)
        let id = UUID()
        continuations.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.continuations.withLock { _ = $0.removeValue(forKey: id) }
        }
        return stream
    }

    func emit(_ event: SessionEvent) {
        let current = continuations.withLock { Array($0.values) }
        for continuation in current { continuation.yield(event) }
    }

    /// Ends every subscriber's stream, after the events already emitted.
    func finish() {
        let current = continuations.withLock { Array($0.values) }
        for continuation in current { continuation.finish() }
    }
}
