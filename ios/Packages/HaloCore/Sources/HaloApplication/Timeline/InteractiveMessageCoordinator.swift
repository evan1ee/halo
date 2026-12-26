import Foundation
import HaloDomain
import HaloFoundation

/// Turns what a person does with an interactive card into messages (ADR-0028): builds the envelope with a fresh
/// `op_id`, sends it through the open timeline, and remembers own operations as
/// pending until their update item is in the timeline, so a tick looks pending (not done) until it is.
public actor InteractiveMessageCoordinator {
    public struct PendingOperation: Sendable, Equatable {
        public let opID: String
        public let root: EventID
        /// The operation's wire name (`item.check`, `expense.add`, …).
        public let op: String
        public let itemID: String?
        /// The intended value for checks (`true` = ticked), so the card can show the pending tick.
        public let checked: Bool?
        /// The intended due date, for `item.due`.
        public let due: DueChange?
        public internal(set) var failure: HaloError?
        let sequence: Int

        public var listOp: ListModule.Op? { ListModule.Op(rawValue: op) }
    }

    public enum DueChange: Sendable, Equatable {
        case set(DueDay), clear

        public var day: DueDay? { if case .set(let day) = self { day } else { nil } }
    }

    /// An item of a list that isn't sent yet.
    public struct NewItem: Sendable, Equatable {
        public var text: String
        public var due: DueDay?
        public init(text: String, due: DueDay? = nil) {
            self.text = text
            self.due = due
        }
    }

    private let sendMessage: @Sendable (OutgoingInteractive) async throws(HaloError) -> Void
    private var random: AnyGenerator
    private let makeOpID: @Sendable () -> String
    private var pending: [String: PendingOperation] = [:]
    private var sequence = 0

    /// `send` queues a message into the room: the collection has no open timeline of it.
    public init(send: @escaping @Sendable (OutgoingInteractive) async throws(HaloError) -> Void,
                random: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator(),
                makeOpID: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }) {
        self.sendMessage = send
        self.random = AnyGenerator(base: random)
        self.makeOpID = makeOpID
    }

    /// `session` gives the room's open timeline each time it sends: the view model reopens it after a gap.
    public init(session: @escaping @Sendable () async throws(HaloError) -> any TimelineSession,
                random: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator(),
                makeOpID: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }) {
        self.init(send: { message throws(HaloError) in try await session().sendInteractive(message) }, random: random, makeOpID: makeOpID)
    }

    // MARK: Roots

    @discardableResult
    public func rollDice(count: Int, sides: Int) async throws(HaloError) -> DiceModule.Roll {
        let roll = try DiceModule.roll(count: count, sides: sides, using: &random)
        try await sendMessage(try DiceModule.outgoing(roll))
        return roll
    }

    /// Sends `effect` with a fresh seed, so every client plays the same show; `intensity` travels with it.
    public func sendEffect(_ effect: EffectID, text: String?, intensity: EffectIntensity = .normal) async throws(HaloError) {
        let seed = UInt32.random(in: .min ... .max, using: &random)
        try await sendMessage(try EffectModule.outgoing(effect, text: text, intensity: intensity, seed: seed))
    }

    /// Sends a custom Halo Emoji's recipe whole, with its own fresh seed: each send is a take of its own, and every client
    /// plays that take the same (halo-emoji ADR-0013, ADR-0031).
    public func sendCustomEffect(_ effect: CustomEffect, text: String?, intensity: EffectIntensity = .normal) async throws(HaloError) {
        let seed = UInt32.random(in: .min ... .max, using: &random)
        try await sendMessage(try EffectModule.outgoingCustomRecipe(effect.id, recipeJSON: effect.recipe, text: text,
                                                                                  intensity: intensity, seed: seed))
    }

    public func createList(title: String, mode: ListModule.Mode, items: [NewItem]) async throws(HaloError) {
        var used = Set<String>()
        var rootItems: [ListModule.RootItem] = []
        for item in items {
            let text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            var id = ListModule.newItemID(using: &random)
            while !used.insert(id).inserted { id = ListModule.newItemID(using: &random) }
            rootItems.append(.init(id: id, text: text, due: item.due?.wire))
        }
        let root = ListModule.Root(title: title.trimmingCharacters(in: .whitespacesAndNewlines), mode: mode, items: rootItems)
        try await sendMessage(try ListModule.outgoingRoot(root))
    }

    // MARK: Lucky Wheel

    /// Sends a new wheel; items get their IDs here. `maxPlays` nil is unlimited.
    public func createWheel(title: String, description: String?, items: [(label: String, weight: Int, lose: Bool)], maxPlays: Int?) async throws(HaloError) {
        var used = Set<String>()
        var wheelItems: [WheelModule.Item] = []
        for item in items {
            let label = item.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else { continue }
            var id = ListModule.newItemID(using: &random)
            while !used.insert(id).inserted { id = ListModule.newItemID(using: &random) }
            wheelItems.append(.init(id: id, label: label, weight: item.weight, lose: item.lose))
        }
        let text = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = WheelModule.Root(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                    description: text?.isEmpty == false ? text : nil, items: wheelItems, maxPlays: maxPlays)
        try await sendMessage(try WheelModule.outgoingRoot(root))
    }

    /// Spins the wheel at `wheel` and returns the spin's `op_id`: its result is known once the spin is in the timeline (the
    /// server gives it its event ID). Refused while an earlier spin of this wheel is still on its way, so a double tap can't
    /// send two; the fold enforces the play limit for everything else (other devices, modified clients).
    @discardableResult
    public func spin(wheel: EventID) async throws(HaloError) -> String {
        guard !pending.values.contains(where: { $0.root == wheel && $0.op == WheelModule.Op.spin.rawValue && $0.failure == nil }) else {
            throw .invalidInput("WHEEL_SPINNING")
        }
        let opID = makeOpID()
        let message = try WheelModule.outgoingSpin(wheel: wheel, opID: opID)
        try await track(opID, root: wheel, op: WheelModule.Op.spin.rawValue, item: nil, checked: nil) { () async throws(HaloError) in
            try await sendMessage(message)
        }
        return opID
    }

    // MARK: List operations

    private struct ItemData: Encodable { let item: String }
    private struct CheckData: Encodable { let item: String; let checked: Bool }
    private struct EditData: Encodable { let item: String; let text: String }
    private struct AddData: Encodable { let item: ListModule.RootItem }
    private struct AssignData: Encodable { let item: String; let assignee: String? }
    private struct DueData: Encodable { let item: String; let due: String? }
    private struct EmptyData: Encodable {}

    public func check(item: String, checked: Bool, in root: EventID) async throws(HaloError) {
        try await send(.check, data: CheckData(item: item, checked: checked), root: root, item: item, checked: checked)
    }

    public func addItem(_ text: String, due: DueDay? = nil, to root: EventID) async throws(HaloError) {
        let item = ListModule.RootItem(id: ListModule.newItemID(using: &random), text: text.trimmingCharacters(in: .whitespacesAndNewlines), due: due?.wire)
        try await send(.add, data: AddData(item: item), root: root, item: item.id)
    }

    public func editItem(_ item: String, text: String, in root: EventID) async throws(HaloError) {
        try await send(.edit, data: EditData(item: item, text: text.trimmingCharacters(in: .whitespacesAndNewlines)), root: root, item: item)
    }

    public func removeItem(_ item: String, from root: EventID) async throws(HaloError) {
        try await send(.remove, data: ItemData(item: item), root: root, item: item)
    }

    /// Assigning someone else sends a message that notifies them; taking an item or giving it back is silent.
    public func assign(_ item: ListModule.Item, to assignee: UserID?, assigneeName: String, me: UserID, in root: EventID) async throws(HaloError) {
        if let assignee, assignee != me {
            let opID = makeOpID()
            try await track(opID, root: root, op: ListModule.Op.assign.rawValue, item: item.id, checked: nil) { () async throws(HaloError) in
                try await sendMessage(try ListModule.outgoingAssignment(item: item, to: assignee, assigneeName: assigneeName, root: root, opID: opID))
            }
        } else {
            try await send(.assign, data: AssignData(item: item.id, assignee: assignee?.rawValue), root: root, item: item.id)
        }
    }

    /// `day` nil takes the due date away. Only the list's or the item's creator may; anyone else's is ignored everywhere.
    public func setDue(_ day: DueDay?, item: String, in root: EventID) async throws(HaloError) {
        try await send(.due, data: DueData(item: item, due: day?.wire), root: root, item: item, due: day.map { .set($0) } ?? .clear)
    }

    public func setClosed(_ closed: Bool, list root: EventID) async throws(HaloError) {
        try await send(closed ? .close : .reopen, data: EmptyData(), root: root, item: nil)
    }

    // MARK: Pending state

    /// Own operations on `root` that aren't in the timeline yet, oldest first; failed ones carry their error.
    public func pendingOperations(for root: EventID) -> [PendingOperation] {
        pending.values.filter { $0.root == root }.sorted { $0.sequence < $1.sequence }
    }

    /// Drops pending operations whose update is now in the timeline (by `op_id`). Call with each snapshot's events.
    public func reconcile(with events: [InteractiveEvent]) {
        guard !pending.isEmpty else { return }
        for event in events { if let opID = event.envelope.opID { pending.removeValue(forKey: opID) } }
    }

    public func discard(opID: String) { pending.removeValue(forKey: opID) }

    private func send<Payload: Encodable>(_ op: ListModule.Op, data: Payload, root: EventID, item: String?, checked: Bool? = nil,
                                          due: DueChange? = nil) async throws(HaloError) {
        let opID = makeOpID()
        let message = try ListModule.outgoingOperation(op, data: data, root: root, opID: opID)
        try await track(opID, root: root, op: op.rawValue, item: item, checked: checked, due: due) { () async throws(HaloError) in
            try await sendMessage(message)
        }
    }

    // MARK: Ledgers

    public func createLedger(title: String, currency: String) async throws(HaloError) {
        let root = LedgerModule.Root(title: title.trimmingCharacters(in: .whitespacesAndNewlines), currency: currency.uppercased())
        try await sendMessage(try LedgerModule.outgoingRoot(root))
    }

    /// Adds an expense paid by `payer`, split as `split`; its ID is made here.
    public func addExpense(payer: UserID, amountMinor: Int64, description: String, split: LedgerModule.Split, to root: EventID) async throws(HaloError) {
        let expense = LedgerModule.Expense(id: ListModule.newItemID(using: &random), payer: payer.rawValue, amountMinor: amountMinor,
                                           description: description.trimmingCharacters(in: .whitespacesAndNewlines), split: split)
        let opID = makeOpID()
        let message = try LedgerModule.outgoingExpense(expense, root: root, opID: opID)
        try await track(opID, root: root, op: LedgerModule.Op.addExpense.rawValue, item: expense.id, checked: nil) { () async throws(HaloError) in
            try await sendMessage(message)
        }
    }

    /// Records that `from` paid `to` outside Halo.
    public func settle(from: UserID, to: UserID, amountMinor: Int64, in root: EventID) async throws(HaloError) {
        let settlement = LedgerModule.Settlement(id: ListModule.newItemID(using: &random), from: from.rawValue, to: to.rawValue, amountMinor: amountMinor)
        let opID = makeOpID()
        let message = try LedgerModule.outgoingSettlement(settlement, root: root, opID: opID)
        try await track(opID, root: root, op: LedgerModule.Op.addSettlement.rawValue, item: settlement.id, checked: nil) { () async throws(HaloError) in
            try await sendMessage(message)
        }
    }

    public func void(_ entry: LedgerModule.Entry, in root: EventID) async throws(HaloError) {
        let opID = makeOpID()
        let message = try LedgerModule.outgoingVoid(entry, root: root, opID: opID)
        let op: LedgerModule.Op = if case .expense = entry.value { .voidExpense } else { .voidSettlement }
        try await track(opID, root: root, op: op.rawValue, item: entry.id, checked: nil) { () async throws(HaloError) in
            try await sendMessage(message)
        }
    }

    private func track(_ opID: String, root: EventID, op: String, item: String?, checked: Bool?, due: DueChange? = nil,
                       _ body: () async throws(HaloError) -> Void) async throws(HaloError) {
        sequence += 1
        pending[opID] = PendingOperation(opID: opID, root: root, op: op, itemID: item, checked: checked, due: due, sequence: sequence)
        do {
            try await body()
        } catch {
            pending[opID]?.failure = error
            throw error
        }
    }
}

/// A concrete generator over any generator, so it can be passed `inout` to the generic random APIs.
private struct AnyGenerator: RandomNumberGenerator, Sendable {
    var base: any RandomNumberGenerator & Sendable
    mutating func next() -> UInt64 { base.next() }
}
