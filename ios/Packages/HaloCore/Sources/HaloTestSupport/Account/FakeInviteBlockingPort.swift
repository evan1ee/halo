import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `InviteBlockingPort`; the "server" starts supporting the setting, switched off.
public final class FakeInviteBlockingPort: InviteBlockingPort {
    private struct State {
        var value: InviteBlocking
        var error: HaloError?
        var listeners: [AsyncStream<Void>.Continuation] = []
    }
    private let current: Mutex<State>

    public init(_ value: InviteBlocking = .off) { current = Mutex(State(value: value)) }

    /// Makes every following call throw (nil: stop failing).
    public func fail(with error: HaloError?) { current.withLock { $0.error = error } }

    /// A change made on another device.
    public func changeElsewhere(to value: InviteBlocking) {
        let listeners = current.withLock { state in
            state.value = value
            return state.listeners
        }
        for listener in listeners { listener.yield() }
    }

    public func state() async throws(HaloError) -> InviteBlocking {
        let (value, error) = current.withLock { ($0.value, $0.error) }
        if let error { throw error }
        return value
    }

    public func setBlocked(_ blocked: Bool) async throws(HaloError) -> InviteBlocking {
        let (value, error) = current.withLock { ($0.value, $0.error) }
        if let error { throw error }
        guard value != .unsupported else { throw .unsupported("INVITE_BLOCKING") }
        changeElsewhere(to: blocked ? .on : .off)
        return blocked ? .on : .off
    }

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        current.withLock { $0.listeners.append(continuation) }
        continuation.yield()
        return stream
    }
}
