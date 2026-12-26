import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Interactive messages in the open room (ADR-0028): sending dice and effects through `InteractiveMessageCoordinator`,
/// and handing effects to `EffectPlaybackCoordinator`, which decides when each plays: by itself once per device
/// (live, or the first time its card is seen within a day), again on a tap. The view skips them with Reduce Motion.
@MainActor @Observable
public final class TimelineInteractiveModel {
    public enum ActiveSheet: Equatable, Identifiable, Sendable {
        case list(EventID)
        case ledger(EventID)
        /// A card's history: the card and every step.
        case cardHistory(EventID)

        public var id: String {
            switch self {
            case .list(let root): "list:\(root.rawValue)"
            case .ledger(let root): "ledger:\(root.rawValue)"
            case .cardHistory(let root): "card-history:\(root.rawValue)"
            }
        }
    }

    public let effects: EffectPlaybackCoordinator
    /// The full-screen effect playing now, if any; the overlay calls `finished(_:)` when it is done.
    public var playing: EffectRequest? { effects.playing }
    /// The list or ledger detail sheet currently open on the timeline (owned above the `List`, so row height changes or scrolling never dismiss it).
    public var activeSheet: ActiveSheet?
    /// Why the last send failed, for the panel to show.
    public internal(set) var sendError: String?

    let messages: InteractiveMessageCoordinator
    private let now: @Sendable () -> Date
    /// The device preferences: effect sound, haptics, favourites and recents. `nil` in tests and previews.
    @ObservationIgnored public internal(set) var preferences: PreferencesStore?
    /// The person's own Halo Emoji. `nil` in tests and previews: Express then offers no "+" and no Mine shelf.
    @ObservationIgnored public internal(set) var customEffects: CustomEffectStore?

    /// The signed-in account: who "me" is for taking an item and for highlighting own assignments.
    public internal(set) var ownUserID: UserID?
    /// Own list operations not yet in the timeline, by list; failed ones carry their error.
    public private(set) var pending: [EventID: [InteractiveMessageCoordinator.PendingOperation]] = [:]
    /// Why the last operation on a list failed, by list, for its card or sheet.
    public private(set) var listError: [EventID: String] = [:]
    /// How to send a failed operation again, by its `op_id`.
    private var retries: [String: @MainActor () async -> Void] = [:]

    init(messages: InteractiveMessageCoordinator, now: @escaping @Sendable () -> Date) {
        self.messages = messages
        self.now = now
        effects = EffectPlaybackCoordinator(now: now)
    }

    /// Looks at a live (not focused) snapshot's rows. `previousTail` is the row that was last in the previous snapshot of the
    /// landed room, `nil` while the room is still opening (everything then is history). Effects above it came from older pages.
    func update(rows: [TimelineRow], previousTail: String?) {
        guard previousTail != nil else { return }  // the first load is history: those play when their cards are seen
        var arrivedAfterTail = false
        for row in rows {
            if row.id == previousTail { arrivedAfterTail = true; continue }
            guard arrivedAfterTail, case .effect(let root) = row.interactive, let id = row.eventID,
                  let request = EffectResolver.resolve(root, eventID: id)
            else { continue }
            effects.arrived(request, sent: row.timestamp)
        }
    }

    /// An effect's card came on screen: it plays by itself if it never has on this device and was sent within a day.
    public func cardAppeared(id: EventID, root: EffectModule.Root, sent: Date?) {
        guard let request = EffectResolver.resolve(root, eventID: id) else { return }
        effects.cardAppeared(request, sent: sent)
    }

    /// The reader tapped an effect's card: it plays again, or stops while it plays.
    public func replay(id: EventID, root: EffectModule.Root) {
        guard let request = EffectResolver.resolve(root, eventID: id) else { return }
        effects.toggle(request)
    }

    /// The player finished (or skipped) `effect`; the next one, if any, starts.
    public func finished(_ effect: EffectRequest) { effects.finished(effect) }

    // MARK: Sending

    /// Rolls `count` dice with `sides` sides and sends the result; `false` with `sendError` set when it couldn't.
    public func rollDice(count: Int, sides: Int) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.rollDice(count: count, sides: sides) }
    }

    /// Sends `effect`; on success it becomes the most recent in the picker.
    public func sendEffect(_ effect: EffectID, text: String? = nil, intensity: EffectIntensity = .normal) async -> Bool {
        let sent = await send { () async throws(HaloError) in try await self.messages.sendEffect(effect, text: text, intensity: intensity) }
        if sent { preferences?.recordRecentEffect(effect.rawValue) }
        return sent
    }

    /// Sends one of the person's own Halo Emoji, its recipe whole and a fresh seed for this send.
    public func sendCustomEffect(_ effect: CustomEffect, text: String? = nil, intensity: EffectIntensity = .normal) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.sendCustomEffect(effect, text: text, intensity: intensity) }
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

    // MARK: Lists

    /// Sends a new list; `false` with `sendError` set when it couldn't.
    public func createList(title: String, mode: ListModule.Mode, items: [InteractiveMessageCoordinator.NewItem]) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.createList(title: title, mode: mode, items: items) }
    }

    public func check(_ item: ListModule.Item, checked: Bool, in root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.check(item: item.id, checked: checked, in: root) }
    }

    public func addItem(_ text: String, due: DueDay? = nil, to root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.addItem(text, due: due, to: root) }
    }

    /// The day due dates are compared with.
    public var today: DueDay { DueDay(now()) }

    /// `day` nil takes the due date away.
    public func setDue(_ day: DueDay?, of item: ListModule.Item, in root: EventID) async {
        await operate(on: root) { () async throws(HaloError) in try await self.messages.setDue(day, item: item.id, in: root) }
    }

    /// The due date `item` has or was asked to have, and whether that change is still on its way.
    public func shownDue(_ item: ListModule.Item, in root: EventID) -> (day: DueDay?, isPending: Bool) {
        if let change = pending[root]?.last(where: { $0.itemID == item.id && $0.failure == nil && $0.due != nil })?.due { return (change.day, true) }
        return (item.dueDay, false)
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

    // MARK: Ledgers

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

    // MARK: Lucky Wheel

    public func createWheel(title: String, description: String?, items: [(label: String, weight: Int, lose: Bool)], maxPlays: Int?) async -> Bool {
        await send { () async throws(HaloError) in
            try await self.messages.createWheel(title: title, description: description, items: items, maxPlays: maxPlays)
        }
    }

    /// Spins the wheel at `root`; the spin's `op_id`, or nil with `listError[root]` set when it couldn't be sent. A failed spin
    /// isn't kept for Retry: tapping Spin again sends a new one, and nothing was counted.
    public func spin(wheel root: EventID) async -> String? {
        listError[root] = nil
        let task = Task { @MainActor () async throws -> String in try await self.messages.spin(wheel: root) }
        await Task.yield()
        await refreshPending(root)
        do {
            let opID = try await task.value
            await refreshPending(root)
            return opID
        } catch {
            listError[root] = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "WHEEL_SPIN"), during: .sendInteractive)
            for failed in await messages.pendingOperations(for: root) where failed.failure != nil { await messages.discard(opID: failed.opID) }
            await refreshPending(root)
            return nil
        }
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

    /// Forgets which effects played (tests only).
    static func resetHandledForTesting() { PlayedEffectsLog.device.reset() }
}
