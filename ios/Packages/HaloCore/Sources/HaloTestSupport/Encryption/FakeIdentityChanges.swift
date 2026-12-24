import HaloDomain
import HaloFoundation
import Synchronization

/// `IdentityChangePort` in memory.
public final class FakeIdentityChanges: IdentityChangePort {
    private let state = Mutex<(users: Set<UserID>, isVerified: Bool, isUnavailable: Bool)>(([], true, false))
    private let listeners = Mutex<[AsyncStream<Set<RoomID>>.Continuation]>([])

    public init() {}

    public func set(changed users: Set<UserID> = [], isVerified: Bool = true, isUnavailable: Bool = false, publishing rooms: Set<RoomID> = []) {
        state.withLock { $0 = (users, isVerified, isUnavailable) }
        for listener in listeners.withLock({ $0 }) { listener.yield(rooms) }
    }

    public func unaccepted(in rooms: Set<RoomID>) async throws(HaloError) -> Set<UserID> {
        let state = state.withLock { $0 }
        guard !state.isUnavailable else { throw .storage(.unavailable) }
        return state.users
    }

    public func isThisDeviceVerified() async -> Bool { state.withLock { $0.isVerified } }

    public func changes() -> AsyncStream<Set<RoomID>> {
        let (stream, continuation) = AsyncStream<Set<RoomID>>.makeStream(bufferingPolicy: .unbounded)
        listeners.withLock { $0.append(continuation) }
        return stream
    }
}
