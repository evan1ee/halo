import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `InteractiveSendPort`: records what was sent per room; the next send can be made to fail (ADR-0030).
public final class FakeInteractiveSendPort: InteractiveSendPort, Sendable {
    private struct State {
        var sent: [RoomID: [OutgoingInteractive]] = [:]
        var order: [(room: RoomID, message: OutgoingInteractive)] = []
        var failure: HaloError?
    }

    private let state = Mutex(State())

    public init() {}

    /// The next `send` throws `error` once; later ones succeed again.
    public func failNextSend(with error: HaloError = .network(retryable: true)) { state.withLock { $0.failure = error } }

    /// What was queued into `room`, oldest first.
    public func sent(in room: RoomID) -> [OutgoingInteractive] { state.withLock { $0.sent[room] ?? [] } }

    /// Everything queued, in the order it was sent.
    public var allSent: [(room: RoomID, message: OutgoingInteractive)] { state.withLock { $0.order } }

    public func send(_ message: OutgoingInteractive, to room: RoomID) async throws(HaloError) {
        try state.withLock { state throws(HaloError) in
            if let failure = state.failure {
                state.failure = nil
                throw failure
            }
            state.sent[room, default: []].append(message)
            state.order.append((room, message))
        }
    }
}

/// In-memory `CardIndexPort` over events added by the test; honours the cursor and the limit like the real index
/// (newest root first, by time and event ID). `fail` makes every read throw, as a locked phone does.
public final class FakeCardIndex: CardIndexPort, ListIndexPort, Sendable {
    private struct State {
        var roots: [RoomID: [InteractiveEvent]] = [:]
        var steps: [RoomID: [InteractiveEvent]] = [:]
        var failure: HaloError?
    }

    private let state = Mutex(State())

    public init() {}

    /// Adds a root or step as the search lanes would write it; a step is matched to its root by `envelope.relatesTo`.
    public func add(_ event: InteractiveEvent, in room: RoomID) {
        state.withLock { state in
            if event.envelope.role == .root {
                state.roots[room, default: []].removeAll { $0.eventID == event.eventID }
                state.roots[room, default: []].append(event)
            } else {
                state.steps[room, default: []].removeAll { $0.eventID == event.eventID }
                state.steps[room, default: []].append(event)
            }
        }
    }

    /// Deletes an event, as a redaction does.
    public func remove(_ event: EventID, in room: RoomID) {
        state.withLock { state in
            state.roots[room]?.removeAll { $0.eventID == event }
            state.steps[room]?.removeAll { $0.eventID == event }
        }
    }

    /// Every read throws `error` until called with nil.
    public func fail(with error: HaloError?) { state.withLock { $0.failure = error } }

    public func cards(involving user: UserID, after cursor: CardIndexCursor?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        try state.withLock { state throws(HaloError) in
            if let failure = state.failure { throw failure }
            var found: [(room: RoomID, root: InteractiveEvent)] = []
            for (room, roots) in state.roots {
                for root in roots where root.sender == user || CardModule.decodeRoot(root.envelope)?.recipient == user.rawValue {
                    found.append((room, root))
                }
            }
            found.sort { ($0.root.timestamp, $0.root.eventID.rawValue) > ($1.root.timestamp, $1.root.eventID.rawValue) }
            if let cursor {
                found = found.filter { ($0.root.timestamp, $0.root.eventID.rawValue) < (cursor.timestamp, cursor.event.rawValue) }
            }
            return found.prefix(max(limit, 0)).map { Self.card($0.root, in: $0.room, state) }
        }
    }

    public func card(room: RoomID, root: EventID) async throws(HaloError) -> IndexedCardEvents? {
        try state.withLock { state throws(HaloError) in
            if let failure = state.failure { throw failure }
            return state.roots[room]?.first { $0.eventID == root }.map { Self.card($0, in: room, state) }
        }
    }

    public func listsAndLedgers(limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        try state.withLock { state throws(HaloError) in
            if let failure = state.failure { throw failure }
            let found = state.roots.flatMap { room, roots in
                roots.filter { $0.envelope.kind == ListModule.kind || $0.envelope.kind == LedgerModule.kind }.map { Self.card($0, in: room, state) }
            }
            return Array(found.sorted { $0.root.timestamp > $1.root.timestamp }.prefix(max(limit, 0)))
        }
    }

    private static func card(_ root: InteractiveEvent, in room: RoomID, _ state: State) -> IndexedCardEvents {
        let operations = (state.steps[room] ?? []).filter { $0.envelope.relatesTo == root.eventID }
            .sorted { ($0.timestamp, $0.eventID.rawValue) < ($1.timestamp, $1.eventID.rawValue) }
        return IndexedCardEvents(room: room, root: root, operations: operations)
    }
}

/// Records the reminders the last `replaceReminders` call asked for.
public final class FakeCardReminders: CardReminderPort, Sendable {
    private let state = Mutex<[[CardReminderRequest]]>([])

    public init() {}

    /// Every call, oldest first.
    public var calls: [[CardReminderRequest]] { state.withLock { $0 } }
    public var latest: [CardReminderRequest]? { state.withLock { $0.last } }

    public func replaceReminders(_ reminders: [CardReminderRequest]) async { state.withLock { $0.append(reminders) } }
}

/// `CardIndexRepairPort` that records what it was asked and answers as told.
public final class FakeCardIndexRepair: CardIndexRepairPort, Sendable {
    private struct State {
        var requests: [[CardResyncRequest]] = []
        var changed: Set<RoomID> = []
        var failure: HaloError?
    }

    private let state = Mutex(State())

    public init() {}

    public var requests: [[CardResyncRequest]] { state.withLock { $0.requests } }
    public func answer(_ changed: Set<RoomID>) { state.withLock { $0.changed = changed } }
    public func fail(with error: HaloError?) { state.withLock { $0.failure = error } }

    public func repair(_ cards: [CardResyncRequest]) async throws(HaloError) -> Set<RoomID> {
        let (failure, changed) = state.withLock { state in
            state.requests.append(cards)
            return (state.failure, state.changed)
        }
        if let failure { throw failure }
        return changed
    }
}
