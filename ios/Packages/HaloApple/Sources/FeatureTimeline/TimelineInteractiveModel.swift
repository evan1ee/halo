import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Interactive messages in the open room (ADR-0028, M23-4): sending dice and effects through `InteractiveMessageCoordinator`,
/// and which effect plays over the timeline. An effect plays by itself, once per device (D157, amends IMQ-7): when it arrives
/// live in the open room (under two minutes old), or the first time its card comes on screen within a day of being sent, so
/// a celebration sent while the reader was away plays when they open the chat. A tap on the card plays it again. The view
/// skips it with Reduce Motion (ARCHITECTURE §7).
@MainActor @Observable
public final class TimelineInteractiveModel {
    public struct PlayingEffect: Equatable, Sendable, Identifiable {
        public let id: EventID
        public let effect: EffectModule.Effect
        /// The show's seed (`EffectModule.seed(of:eventID:)`): the same on every device.
        public let seed: UInt64

        public init(id: EventID, root: EffectModule.Root) {
            self.id = id
            effect = root.effect
            seed = EffectModule.seed(of: root, eventID: id)
        }
    }

    public enum ActiveSheet: Equatable, Identifiable, Sendable {
        case list(EventID)
        case ledger(EventID)

        public var id: String {
            switch self {
            case .list(let root): "list:\(root.rawValue)"
            case .ledger(let root): "ledger:\(root.rawValue)"
            }
        }
    }

    /// The effect playing now, if any; the overlay calls `finished(_:)` when it is done.
    public private(set) var playing: PlayingEffect?
    /// The list or ledger detail sheet currently open on the timeline (owned above the `List`, so row height changes or scrolling never dismiss it).
    public var activeSheet: ActiveSheet?
    /// Why the last send failed, for the panel to show.
    public internal(set) var sendError: String?
    /// Waiting to play after the current one, oldest first (at most `queueLimit`).
    private var queue: [PlayingEffect] = []
    private static let queueLimit = 3
    private static let liveWindow: TimeInterval = 120
    /// How old an effect may be and still play by itself when its card is first seen.
    static let seenWindow: TimeInterval = 24 * 60 * 60
    /// Effects that already played by themselves on this device, newest last (event IDs only, at most `playedLimit`):
    /// reopening a chat or the app never replays one.
    private static let playedKey = "halo.interactive.playedEffects"
    private static let playedLimit = 400
    private static var played: [String] = UserDefaults.standard.stringArray(forKey: playedKey) ?? []
    private static var playedSet = Set(played)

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
        guard previousTail != nil else { return }  // the first load is history: those play when their cards are seen
        var arrivedAfterTail = false
        for row in rows {
            if row.id == previousTail { arrivedAfterTail = true; continue }
            guard arrivedAfterTail, case .effect(let root) = row.interactive, let id = row.eventID, !Self.playedSet.contains(id.rawValue),
                  let timestamp = row.timestamp, now().timeIntervalSince(timestamp) < Self.liveWindow
            else { continue }
            autoplay(PlayingEffect(id: id, root: root))
        }
    }

    /// An effect's card came on screen: it plays by itself if it never has on this device and was sent within `seenWindow`.
    public func cardAppeared(id: EventID, root: EffectModule.Root, sent: Date?) {
        guard !Self.playedSet.contains(id.rawValue), let sent, now().timeIntervalSince(sent) < Self.seenWindow else { return }
        autoplay(PlayingEffect(id: id, root: root))
    }

    /// The reader tapped an effect's card: it plays again (not while it is already playing or waiting).
    public func replay(id: EventID, root: EffectModule.Root) {
        let again = PlayingEffect(id: id, root: root)
        guard playing != again, !queue.contains(again) else { return }
        enqueue(again)
    }

    /// The overlay finished (or skipped) `effect`; the next one, if any, starts.
    public func finished(_ effect: PlayingEffect) {
        guard playing == effect else { return }
        playing = queue.isEmpty ? nil : queue.removeFirst()
    }

    @discardableResult
    private func enqueue(_ effect: PlayingEffect) -> Bool {
        guard playing != effect, !queue.contains(effect) else { return false }
        if playing == nil { playing = effect } else if queue.count < Self.queueLimit { queue.append(effect) } else { return false }
        return true
    }

    /// Plays `effect` by itself and remembers it, unless the queue is full (it may play when its card is seen again).
    private func autoplay(_ effect: PlayingEffect) {
        guard enqueue(effect) else { return }
        Self.played.append(effect.id.rawValue)
        Self.playedSet.insert(effect.id.rawValue)
        if Self.played.count > Self.playedLimit {
            let dropped = Self.played.prefix(Self.played.count - Self.playedLimit)
            Self.played.removeFirst(dropped.count)
            Self.playedSet.subtract(dropped)
        }
        UserDefaults.standard.set(Self.played, forKey: Self.playedKey)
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

    /// Forgets which effects played (tests only).
    static func resetHandledForTesting() {
        played.removeAll()
        playedSet.removeAll()
        UserDefaults.standard.removeObject(forKey: playedKey)
    }
}
