import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `IdentityChangePort` over the SDK's identity reports. Those only tell the current state, so every change seen is remembered here, and
/// on disk, until the person accepts it; the notice in a chat stays as long.
public final class MatrixIdentityWatch: IdentityChangePort {
    /// The SDK reports who has changed right after a subscription starts, and nothing when nobody has.
    private static let firstReport = Duration.milliseconds(250)

    private struct State {
        var store: (any IdentityChangeStorePort)?
        /// Nil until the store was read: before that nobody can be called unchanged.
        var remembered: [UserID: Set<RoomID>]?
        /// Seen before the store was read.
        var early: [UserID: Set<RoomID>] = [:]
        weak var client: Client?
        var following: [RoomID: Task<TaskHandle?, any Error>] = [:]
        var verification: TaskHandle?
        var listeners: [UUID: AsyncStream<Set<RoomID>>.Continuation] = [:]
    }

    private let session: MatrixSessionPort
    private let log: HaloLog?
    private let state = Mutex(State())

    public init(session: MatrixSessionPort, log: HaloLog? = nil) {
        self.session = session
        self.log = log
    }

    // MARK: Account

    /// Begins for a signed-in account. Without a store (its database didn't open), changes are kept in memory only.
    public func attach(store: (any IdentityChangeStorePort)?) async {
        detach()
        state.withLock { state in
            state.store = store
            if store == nil { state.remembered = [:] }
        }
        _ = try? await load()  // best-effort: `unaccepted` tries again and throws while it can't
    }

    public func detach() {
        let (following, verification) = state.withLock { state in
            defer { state = State(listeners: state.listeners) }
            return (state.following.values, state.verification)
        }
        verification?.cancel()
        for task in following { Task { try? await task.value?.cancel() } }  // best-effort: a subscription that failed has nothing to cancel
    }

    private func load() async throws(HaloError) {
        let (store, isLoaded) = state.withLock { ($0.store, $0.remembered != nil) }
        guard !isLoaded else { return }
        guard let store else { throw .storage(.unavailable) }
        let stored = try await store.load()
        let early = state.withLock { state -> [UserID: Set<RoomID>] in
            guard state.remembered == nil else { return [:] }
            state.remembered = stored.merging(state.early) { $0.union($1) }
            defer { state.early = [:] }
            return state.early
        }
        for (user, rooms) in early { for room in rooms { await keep(user, room, in: store) } }
    }

    // MARK: IdentityChangePort

    public func unaccepted(in rooms: Set<RoomID>) async throws(HaloError) -> Set<UserID> {
        try await load()
        try await follow(rooms)
        var users = Set(state.withLock { $0.remembered ?? [:] }.keys)
        if await !isThisDeviceVerified(), let own = try? UserID(try await session.ownUserID()) { users.insert(own) }  // best-effort: signed out, nothing of its own is read
        return users
    }

    public func isThisDeviceVerified() async -> Bool {
        guard let encryption = try? await session.encryption() else { return false }  // best-effort: signed out
        return encryption.verificationState() == .verified
    }

    public func changes() -> AsyncStream<Set<RoomID>> {
        let (stream, continuation) = AsyncStream<Set<RoomID>>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        state.withLock { $0.listeners[id] = continuation }
        continuation.onTermination = { [weak self] _ in self?.state.withLock { _ = $0.listeners.removeValue(forKey: id) } }
        return stream
    }

    /// Whether `room` is encrypted; true when it can't be told.
    public func isEncrypted(_ room: RoomID) async -> Bool {
        (try? await session.room(room))?.countsAsEncrypted ?? true  // best-effort: a room that was left isn't shown
    }

    // MARK: Changes

    /// The people in `room` whose change was seen and not accepted.
    func remembered(in room: RoomID) -> Set<UserID> {
        state.withLock { state in Set((state.remembered ?? state.early).filter { $0.value.contains(room) }.keys) }
    }

    /// `user` has another identity than the one this person accepted. Counts from this call on.
    func changed(_ user: UserID, in room: RoomID) {
        let (isNew, store) = state.withLock { state -> (Bool, (any IdentityChangeStorePort)?) in
            guard state.remembered != nil else { return (state.early[user, default: []].insert(room).inserted, nil) }
            return (state.remembered?[user, default: []].insert(room).inserted ?? false, state.store)
        }
        guard isNew else { return }
        if let store { Task { await keep(user, room, in: store) } }
        publish()
    }

    /// The person accepted the identity `user` has now.
    func accepted(_ user: UserID) async throws(HaloError) {
        try await load()
        try await state.withLock { $0.store }?.remove(user)
        state.withLock { _ = $0.remembered?.removeValue(forKey: user) }
        publish()
    }

    private func keep(_ user: UserID, _ room: RoomID, in store: any IdentityChangeStorePort) async {
        do { try await store.add(user, in: room) } catch { log?.warning("identity: a change wasn't stored; it is kept until the app ends", error: error) }
    }

    private func publish() {
        let (rooms, listeners) = state.withLock { (Set($0.following.keys), $0.listeners.values) }
        for listener in listeners { listener.yield(rooms) }
    }

    // MARK: Following

    private func follow(_ rooms: Set<RoomID>) async throws(HaloError) {
        let client = try await session.signedInClient()
        let needsVerification = state.withLock { state in
            if state.client !== client {
                state.client = client
                state.following = [:]
                state.verification = nil
            }
            return state.verification == nil
        }
        if needsVerification {
            let handle = client.encryption().verificationStateListener(listener: OwnVerification { [weak self] in self?.publish() })
            state.withLock { $0.verification = handle }
        }
        let own = try await session.ownUserID()
        // Started together: each room waits for its own first report.
        let subscriptions = rooms.map { room in
            (room, state.withLock { state in
                if let task = state.following[room] { return task }
                let task = Task { [weak self, session] () -> TaskHandle? in
                    let matrixRoom: Room
                    do { matrixRoom = try await session.room(room) } catch HaloError.notFound { return nil }  // left: what was seen there still counts
                    let handle = try await matrixRoom.subscribeToIdentityStatusChanges(listener: Changes { [weak self] change in
                        guard change.userId != own, let user = try? UserID(change.userId) else { return }  // best-effort: the SDK gives valid IDs
                        self?.changed(user, in: room)
                    })
                    try? await Task.sleep(for: Self.firstReport)  // best-effort: only paces the first answer
                    return handle
                }
                state.following[room] = task
                return task
            })
        }
        for (room, task) in subscriptions {
            do {
                if try await task.value == nil { state.withLock { _ = $0.following.removeValue(forKey: room) } }
            } catch {
                state.withLock { _ = $0.following.removeValue(forKey: room) }
                throw ErrorMapper.map(error)
            }
        }
    }

    private final class Changes: IdentityStatusChangeListener {
        private let onChange: @Sendable (IdentityStatusChange) -> Void
        init(_ onChange: @escaping @Sendable (IdentityStatusChange) -> Void) { self.onChange = onChange }
        func call(identityStatusChange: [IdentityStatusChange]) {
            for change in identityStatusChange where change.changedTo == .pinViolation || change.changedTo == .verificationViolation { onChange(change) }
        }
    }

    private final class OwnVerification: VerificationStateListener {
        private let onChange: @Sendable () -> Void
        init(_ onChange: @escaping @Sendable () -> Void) { self.onChange = onChange }
        func onUpdate(status: MatrixRustSDK.VerificationState) { onChange() }
    }
}
