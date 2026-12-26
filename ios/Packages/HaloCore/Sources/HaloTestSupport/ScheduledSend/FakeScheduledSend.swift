import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `ScheduledMessagePort`.
public final class FakeScheduledMessages: ScheduledMessagePort {
    private struct State {
        var rows: [UUID: ScheduledMessage] = [:]
        var limits: ScheduledSendLimits?
        var failure: HaloError?
    }
    private let state = Mutex(State())

    public init(_ messages: [ScheduledMessage] = []) {
        state.withLock { $0.rows = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) }) }
    }

    public var rows: [ScheduledMessage] { state.withLock { $0.rows.values.sorted { $0.sendAt < $1.sendAt } } }
    public func fail(with error: HaloError?) { state.withLock { $0.failure = error } }

    public func all() async throws(HaloError) -> [ScheduledMessage] {
        if let failure = state.withLock({ $0.failure }) { throw failure }
        return rows
    }

    public func save(_ message: ScheduledMessage) async throws(HaloError) {
        if let failure = state.withLock({ $0.failure }) { throw failure }
        state.withLock { $0.rows[message.id] = message }
    }

    public func remove(_ id: UUID) async throws(HaloError) {
        if let failure = state.withLock({ $0.failure }) { throw failure }
        state.withLock { $0.rows[id] = nil }
    }

    public func knownLimits() async throws(HaloError) -> ScheduledSendLimits? {
        if let failure = state.withLock({ $0.failure }) { throw failure }
        return state.withLock { $0.limits }
    }

    public func keepLimits(_ limits: ScheduledSendLimits?) async throws(HaloError) {
        if let failure = state.withLock({ $0.failure }) { throw failure }
        state.withLock { $0.limits = limits }
    }
}

/// A homeserver with delayed events, as `ScheduledSendPort` sees it. Nothing is sent by itself: the test calls `send` or `lose`.
public final class FakeScheduledSendServer: ScheduledSendPort {
    public enum Answer: Sendable, Equatable {
        case normal
        case refuse(HaloError)
        /// The server takes it, the answer gets lost.
        case lost
        /// It never reaches the server.
        case unreached
    }

    private struct State {
        var limits: ScheduledSendLimits?
        var offline = false
        var answer = Answer.normal
        var losesCancelAnswers = false
        var encrypted: Set<RoomID> = []
        var unread: Set<RoomID> = []
        var unreadable: Set<RoomID> = []
        var broken: Set<RoomID> = []
        var waiting: [WaitingDelayedEvent] = []
        var sent: Set<String> = []
        var scheduled: [ScheduledMessage] = []
        var next = 1
        var beforeProof: (@Sendable () async -> Void)?
    }
    private let state: Mutex<State>

    public init(limits: ScheduledSendLimits? = ScheduledSendLimits(maximumDelay: 30 * 86_400, maximumWaiting: 100)) {
        state = Mutex(State(limits: limits))
    }

    /// Every message handed over, also those whose answer got lost.
    public var scheduled: [ScheduledMessage] { state.withLock { $0.scheduled } }
    public var waitingIDs: [String] { state.withLock { $0.waiting.map(\.delayID) } }
    public var sentIDs: Set<String> { state.withLock { $0.sent } }

    public func setOffline(_ offline: Bool) { state.withLock { $0.offline = offline } }
    public func setLimits(_ limits: ScheduledSendLimits?) { state.withLock { $0.limits = limits } }
    public func answer(_ answer: Answer) { state.withLock { $0.answer = answer } }
    public func loseCancelAnswers(_ lose: Bool) { state.withLock { $0.losesCancelAnswers = lose } }
    public func setEncrypted(_ room: RoomID) { state.withLock { _ = $0.encrypted.insert(room) } }
    public func setUnread(_ room: RoomID) { state.withLock { _ = $0.unread.insert(room) } }
    public func setUnreadable(_ room: RoomID) { state.withLock { _ = $0.unreadable.insert(room) } }
    /// Runs once, after the next look-up saw the chat and before it answers.
    public func beforeNextProof(_ body: @escaping @Sendable () async -> Void) { state.withLock { $0.beforeProof = body } }
    /// Every question about this chat fails for good.
    public func setBroken(_ room: RoomID) { state.withLock { _ = $0.broken.insert(room) } }
    /// The server sends it at its time.
    public func send(_ id: String) {
        state.withLock { state in
            state.waiting.removeAll { $0.delayID == id }
            state.sent.insert(id)
        }
    }
    /// The server drops it: its sender may not write in the chat any more.
    public func lose(_ id: String) { state.withLock { $0.waiting.removeAll { $0.delayID == id } } }

    private func online() throws(HaloError) { if state.withLock({ $0.offline }) { throw .network(retryable: true) } }

    public func limits() async throws(HaloError) -> ScheduledSendLimits? {
        try online()
        return state.withLock { $0.limits }
    }

    public func isEncrypted(_ room: RoomID) async throws(HaloError) -> Bool {
        try online()
        return state.withLock { $0.encrypted.contains(room) }
    }

    public func schedule(_ message: ScheduledMessage) async -> ScheduleOutcome {
        state.withLock { state in
            if case .refuse(let error) = state.answer { return .refused(error) }
            if state.offline || state.answer == .unreached { return .unclear }
            let id = "d\(state.next)"
            state.next += 1
            state.scheduled.append(message)
            state.waiting.append(WaitingDelayedEvent(delayID: id, room: message.room, delayMilliseconds: message.delayMilliseconds))
            return state.answer == .lost ? .unclear : .accepted(delayID: id)
        }
    }

    public func waiting() async throws(HaloError) -> [WaitingDelayedEvent] {
        try online()
        return state.withLock { $0.waiting }
    }

    public func cancel(delayID: String) async throws(HaloError) -> Bool {
        try online()
        let (had, lost) = state.withLock { state in
            let had = state.waiting.contains { $0.delayID == delayID }
            state.waiting.removeAll { $0.delayID == delayID }
            return (had, state.losesCancelAnswers)
        }
        if lost { throw .network(retryable: true) }
        return had
    }

    public func sendNow(delayID: String) async throws(HaloError) -> Bool {
        try online()
        guard state.withLock({ $0.waiting.contains { $0.delayID == delayID } }) else { return false }
        send(delayID)
        return true
    }

    public func proof(of message: ScheduledMessage, known: Set<String>) async throws(HaloError) -> DelayedEventProof {
        try online()
        if state.withLock({ $0.broken.contains(message.room) }) { throw .notFound }
        let (proof, wait) = state.withLock { state -> (DelayedEventProof, (@Sendable () async -> Void)?) in
            defer { state.beforeProof = nil }
            if state.unreadable.contains(message.room) { return (.unreadable, state.beforeProof) }
            guard let id = message.delayID else { return (state.sent.subtracting(known).isEmpty ? .absent : .sent, state.beforeProof) }
            return (state.sent.contains(id) ? .sent : .absent, state.beforeProof)
        }
        await wait?()
        return proof
    }

    public func hasUnreadMessages(in room: RoomID) async throws(HaloError) -> Bool {
        try online()
        return state.withLock { $0.unread.contains(room) }
    }
}
