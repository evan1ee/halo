import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Interactive messages in the open room (ADR-0028, M23-4): sending dice and effects through `InteractiveMessageCoordinator`,
/// and which effect plays over the timeline. An effect plays once, for an effect root that arrives **live** in the open room
/// (not from the first load or from older pages) and is under two minutes old; the view skips it with Reduce Motion
/// (ARCHITECTURE §7, IMQ-7).
@MainActor @Observable
public final class TimelineInteractiveModel {
    public struct PlayingEffect: Equatable, Sendable, Identifiable {
        public let id: EventID
        public let effect: EffectModule.Effect
    }

    /// The effect playing now, if any; the overlay calls `finished(_:)` when it is done.
    public private(set) var playing: PlayingEffect?
    /// Why the last send failed, for the panel to show.
    public internal(set) var sendError: String?
    /// Waiting to play after the current one, oldest first (at most `queueLimit`).
    private var queue: [PlayingEffect] = []
    private static let queueLimit = 3
    private static let liveWindow: TimeInterval = 120
    /// Effect events already played or passed over, for the life of the process: reopening a room never replays one.
    private static var handled: Set<EventID> = []

    let messages: InteractiveMessageCoordinator
    private let now: @Sendable () -> Date

    /// The signed-in account (set by the app): who "me" is for taking an item and for highlighting own assignments (IMV-7).
    public var ownUserID: UserID?
    /// Own list operations not yet in the timeline, by list; failed ones carry their error (ARCHITECTURE §6.4).
    public private(set) var pending: [EventID: [InteractiveMessageCoordinator.PendingOperation]] = [:]
    /// Why the last operation on a list failed, by list, for its card or sheet.
    public private(set) var listError: [EventID: String] = [:]
    /// How to send a failed operation again, by its `op_id`.
    private var retries: [String: @MainActor () async -> Void] = [:]

    init(messages: InteractiveMessageCoordinator, now: @escaping @Sendable () -> Date) {
        self.messages = messages
        self.now = now
    }

    /// Looks at a live (not focused) snapshot's rows. `previousTail` is the row that was last in the previous snapshot of the
    /// landed room, `nil` while the room is still opening (everything then is history). Effects above it came from older pages.
    func update(rows: [TimelineRow], previousTail: String?) {
        var arrivedAfterTail = previousTail == nil
        for row in rows {
            if row.id == previousTail { arrivedAfterTail = true; continue }
            guard case .effect(let root) = row.interactive, let id = row.eventID, !Self.handled.contains(id) else { continue }
            Self.handled.insert(id)
            let isRecent = row.timestamp.map { now().timeIntervalSince($0) < Self.liveWindow } ?? false
            guard previousTail != nil, arrivedAfterTail, isRecent else { continue }
            enqueue(PlayingEffect(id: id, effect: root.effect))
        }
    }

    /// The reader tapped an effect's card: it plays again (not while it is already playing).
    public func replay(id: EventID, effect: EffectModule.Effect) {
        let again = PlayingEffect(id: id, effect: effect)
        guard playing != again, !queue.contains(again) else { return }
        enqueue(again)
    }

    /// The overlay finished (or skipped) `effect`; the next one, if any, starts.
    public func finished(_ effect: PlayingEffect) {
        guard playing == effect else { return }
        playing = queue.isEmpty ? nil : queue.removeFirst()
    }

    private func enqueue(_ effect: PlayingEffect) {
        if playing == nil { playing = effect } else if queue.count < Self.queueLimit { queue.append(effect) }
    }

    // MARK: Sending

    /// Rolls `count` dice with `sides` sides and sends the result; `false` with `sendError` set when it couldn't.
    public func rollDice(count: Int, sides: Int) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.rollDice(count: count, sides: sides) }
    }

    public func sendEffect(_ effect: EffectModule.Effect, text: String? = nil) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.sendEffect(effect, text: text) }
    }

    private func send(_ body: () async throws(HaloError) -> some Any) async -> Bool {
        sendError = nil
        do {
            _ = try await body()
            return true
        } catch {
            sendError = HaloErrorCopy.message(for: error, during: .sendInteractive)
            return false
        }
    }

    // MARK: Lists (M23-7)

    /// Sends a new list; `false` with `sendError` set when it couldn't.
    public func createList(title: String, mode: ListModule.Mode, items: [String]) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.createList(title: title, mode: mode, items: items) }
    }

    public func check(_ item: ListModule.Item, checked: Bool, in root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.check(item: item.id, checked: checked, in: root) }
    }

    public func addItem(_ text: String, to root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.addItem(text, to: root) }
    }

    public func removeItem(_ item: ListModule.Item, from root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.removeItem(item.id, from: root) }
    }

    /// `assignee` nil gives the item back; assigning someone else notifies them.
    public func assign(_ item: ListModule.Item, to assignee: UserID?, name: String, in root: EventID) async {
        let me = ownUserID
        await operate(on: root) { () async throws(HaloError) in
            try await self.messages.assign(item, to: assignee, assigneeName: name, me: me ?? assignee ?? item.creator, in: root)
        }
    }

    public func setClosed(_ closed: Bool, list root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.setClosed(closed, list: root) }
    }

    // MARK: Ledgers (M23-8)

    public func createLedger(title: String, currency: String) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.createLedger(title: title, currency: currency) }
    }

    /// `true` once sent; a failure shows on the ledger with Retry and Discard.
    @discardableResult
    public func addExpense(payer: UserID, amountMinor: Int64, description: String, split: LedgerModule.Split, to root: EventID) async -> Bool {
        await operate(on: root) { () async throws(HaloError) in
            try await self.messages.addExpense(payer: payer, amountMinor: amountMinor, description: description, split: split, to: root)
        }
    }

    @discardableResult
    public func settle(from: UserID, to: UserID, amountMinor: Int64, in root: EventID) async -> Bool {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.settle(from: from, to: to, amountMinor: amountMinor, in: root) }
    }

    @discardableResult
    public func void(_ entry: LedgerModule.Entry, in root: EventID) async -> Bool {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.void(entry, in: root) }
    }

    /// Sends a failed operation again (a new `op_id`).
    public func retry(_ operation: InteractiveMessageCoordinator.PendingOperation) async {
        guard let again = retries.removeValue(forKey: operation.opID) else { return discard(operation) }
        await messages.discard(opID: operation.opID)
        await refreshPending(operation.root)
        await again()
    }

    public func discard(_ operation: InteractiveMessageCoordinator.PendingOperation) {
        retries.removeValue(forKey: operation.opID)
        Task {
            await messages.discard(opID: operation.opID)
            await refreshPending(operation.root)
        }
    }

    /// Drops pending operations whose update is in this snapshot (by `op_id`).
    func reconcile(_ events: [InteractiveEvent]) {
        guard !pending.isEmpty else { return }
        let roots = Array(pending.keys)
        Task {
            await messages.reconcile(with: events)
            for root in roots { await refreshPending(root) }
        }
    }

    @discardableResult
    private func operate(on root: EventID, _ body: @escaping @MainActor () async throws(HaloError) -> Void) async -> Bool {
        listError[root] = nil
        let task = Task { @MainActor () async throws in try await body() }
        // The coordinator records the operation as pending before it sends: show it at once.
        await Task.yield()
        await refreshPending(root)
        var sent = true
        do {
            try await task.value
        } catch {
            sent = false
            listError[root] = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "LIST_OP"), during: .sendInteractive)
            for failed in await messages.pendingOperations(for: root) where failed.failure != nil && retries[failed.opID] == nil {
                retries[failed.opID] = { [weak self] in _ = await self?.operate(on: root, body) }
            }
        }
        await refreshPending(root)
        return sent
    }

    private func refreshPending(_ root: EventID) async {
        let operations = await messages.pendingOperations(for: root)
        if operations.isEmpty { pending.removeValue(forKey: root) } else if pending[root] != operations { pending[root] = operations }
    }

    /// Forgets which effects were handled (tests only: the set lives for the process).
    static func resetHandledForTesting() { handled.removeAll() }
}
