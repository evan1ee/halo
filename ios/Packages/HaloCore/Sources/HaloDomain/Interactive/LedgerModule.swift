import Foundation
import HaloFoundation

/// `manage.ledger`: shared expenses with splits, balances and settle-up.
/// Money is an integer in minor units of the ledger's ISO 4217 currency: no floating point
/// anywhere. Ledgers are additive: an expense or settlement is never edited, only voided (a tombstone). Halo never moves money.
public enum LedgerModule {
    public static let kind = InteractiveKind.ledger
    public static let version = 1
    /// Entries (expenses and settlements, voided ones included) before the composer suggests a new ledger.
    public static let maximumEntries = 500
    public static let maximumTextLength = 200
    public static let maximumParticipants = 50
    /// 10^12 minor units: far beyond any shared bill, and far from `Int64` overflow when summed over 500 entries.
    public static let maximumAmountMinor: Int64 = 1_000_000_000_000

    public struct Root: Codable, Sendable, Equatable {
        public let title: String
        /// ISO 4217, three uppercase letters.
        public let currency: String
        public init(title: String, currency: String) { self.title = title; self.currency = currency }
    }

    /// How an expense is shared. `equal`: evenly between the listed members (the remainder rule is in `shares`).
    /// `amounts`: exact minor units per member, summing to the expense's amount.
    public enum Split: Codable, Sendable, Equatable {
        case equal(between: [String])
        case amounts([String: Int64])

        private enum CodingKeys: String, CodingKey { case type, between, shares }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch try container.decode(String.self, forKey: .type) {
            case "equal": self = .equal(between: try container.decode([String].self, forKey: .between))
            case "amounts": self = .amounts(try container.decode([String: Int64].self, forKey: .shares))
            default: throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "unknown split")  // l10n:exempt: decoding diagnostic, never shown
            }
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .equal(let between):
                try container.encode("equal", forKey: .type)
                try container.encode(between, forKey: .between)
            case .amounts(let shares):
                try container.encode("amounts", forKey: .type)
                try container.encode(shares, forKey: .shares)
            }
        }
    }

    public struct Expense: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let payer: String
        public let amountMinor: Int64
        public let description: String
        public let split: Split

        private enum CodingKeys: String, CodingKey { case id, payer, amountMinor = "amount_minor", description, split }

        public init(id: String, payer: String, amountMinor: Int64, description: String, split: Split) {
            self.id = id
            self.payer = payer
            self.amountMinor = amountMinor
            self.description = description
            self.split = split
        }
    }

    /// A payment made outside Halo, recorded so the balances reflect it: `from` paid `to`.
    public struct Settlement: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let from: String
        public let to: String
        public let amountMinor: Int64

        private enum CodingKeys: String, CodingKey { case id, from, to, amountMinor = "amount_minor" }

        public init(id: String, from: String, to: String, amountMinor: Int64) {
            self.id = id
            self.from = from
            self.to = to
            self.amountMinor = amountMinor
        }
    }

    public enum Op: String, Sendable, CaseIterable {
        case addExpense = "expense.add", voidExpense = "expense.void", addSettlement = "settle.add", voidSettlement = "settle.void"
    }

    /// One entry in order, with who added it and whether it was voided.
    public struct Entry: Sendable, Equatable, Identifiable {
        public enum Value: Sendable, Equatable { case expense(Expense), settlement(Settlement) }
        public let value: Value
        public let addedBy: UserID
        public let timestamp: Int64
        public internal(set) var isVoided = false

        public init(value: Value, addedBy: UserID, timestamp: Int64, isVoided: Bool = false) {
            self.value = value
            self.addedBy = addedBy
            self.timestamp = timestamp
            self.isVoided = isVoided
        }

        public var id: String {
            switch value {
            case .expense(let expense): "e:" + expense.id
            case .settlement(let settlement): "s:" + settlement.id
            }
        }
    }

    /// Someone pays someone `amountMinor` to settle up.
    public struct Transfer: Sendable, Equatable {
        public let from: UserID
        public let to: UserID
        public let amountMinor: Int64
        public init(from: UserID, to: UserID, amountMinor: Int64) { self.from = from; self.to = to; self.amountMinor = amountMinor }
    }

    public struct State: Sendable, Equatable {
        public let title: String
        public let currency: String
        public let creator: UserID
        /// Every entry in the protocol's order, voided ones included (they show struck through).
        public internal(set) var entries: [Entry] = []
        /// Positive: is owed; negative: owes. Members at zero are left out. Always sums to zero.
        public internal(set) var balances: [UserID: Int64] = [:]

        /// The sum of live expenses.
        public var totalSpentMinor: Int64 {
            entries.reduce(0) { sum, entry in
                guard !entry.isVoided, case .expense(let expense) = entry.value else { return sum }
                return sum + expense.amountMinor
            }
        }

        public var isFull: Bool { entries.count >= LedgerModule.maximumEntries }

        /// Who pays whom to settle everything (at most one fewer transfer than people with a balance).
        public var settleUp: [Transfer] { LedgerModule.settleUp(balances) }
    }

    /// Where one person stands in a ledger.
    public enum Standing: Sendable, Equatable {
        case settled
        /// Nothing to pay or receive, while others still have.
        case square
        case owed(Int64)
        /// `to` is nil when it is owed to more than one person.
        case owes(Int64, to: UserID?)
    }

    public static func standing(of user: UserID, balances: [UserID: Int64]) -> Standing {
        let balance = balances[user] ?? 0
        if balance > 0 { return .owed(balance) }
        if balance < 0 {
            let creditors = settleUp(balances).filter { $0.from == user }
            return .owes(-balance, to: creditors.count == 1 ? creditors.first?.to : nil)
        }
        return balances.values.allSatisfy { $0 == 0 } ? .settled : .square
    }

    // MARK: Splits and balances (pure integer math)

    /// Each member's share of `expense`, or nil when the split is invalid. Equal splits give the remainder (amount mod
    /// count) one minor unit at a time to members in user-ID order, so every client computes the same shares.
    public static func shares(of expense: Expense) -> [UserID: Int64]? {
        guard (1...maximumAmountMinor).contains(expense.amountMinor) else { return nil }
        switch expense.split {
        case .equal(let between):
            let members = Set(between)
            guard members.count == between.count, (1...maximumParticipants).contains(members.count) else { return nil }
            let ids = members.compactMap { try? UserID($0) }
            guard ids.count == members.count else { return nil }
            let count = Int64(ids.count)
            let base = expense.amountMinor / count, remainder = expense.amountMinor % count
            var result: [UserID: Int64] = [:]
            for (index, id) in ids.sorted(by: { Array($0.rawValue.utf8).lexicographicallyPrecedes(Array($1.rawValue.utf8)) }).enumerated() {
                result[id] = base + (Int64(index) < remainder ? 1 : 0)
            }
            return result
        case .amounts(let raw):
            guard (1...maximumParticipants).contains(raw.count) else { return nil }
            var result: [UserID: Int64] = [:]
            var sum: Int64 = 0
            for (key, value) in raw {
                guard let id = try? UserID(key), (0...maximumAmountMinor).contains(value) else { return nil }
                result[id] = value
                sum += value
            }
            return sum == expense.amountMinor ? result : nil
        }
    }

    /// Settles `balances` with greedy matching of the largest debt to the largest credit; ties by user ID, so it is
    /// deterministic. Gives at most n − 1 transfers for n people with a balance.
    public static func settleUp(_ balances: [UserID: Int64]) -> [Transfer] {
        func order(_ lhs: (UserID, Int64), _ rhs: (UserID, Int64)) -> Bool {
            lhs.1 != rhs.1 ? lhs.1 > rhs.1 : Array(lhs.0.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.0.rawValue.utf8))
        }
        var creditors = balances.filter { $0.value > 0 }.map { ($0.key, $0.value) }.sorted(by: order)
        var debtors = balances.filter { $0.value < 0 }.map { ($0.key, -$0.value) }.sorted(by: order)
        var transfers: [Transfer] = []
        while let creditor = creditors.first, let debtor = debtors.first {
            let amount = min(creditor.1, debtor.1)
            transfers.append(Transfer(from: debtor.0, to: creditor.0, amountMinor: amount))
            creditors.removeFirst()
            debtors.removeFirst()
            if creditor.1 > amount { creditors.append((creditor.0, creditor.1 - amount)); creditors.sort(by: order) }
            if debtor.1 > amount { debtors.append((debtor.0, debtor.1 - amount)); debtors.sort(by: order) }
        }
        return transfers
    }

    // MARK: Reading

    public static func decodeRoot(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version,
              let root = InteractiveCodec.data(Root.self, from: envelope),
              isValidText(root.title), isValidCurrency(root.currency) else { return nil }
        return root
    }

    /// The ledger after its operations. `operations` must come from `InteractiveReducer.operations`.
    public static func reduce(_ root: Root, creator: UserID, operations: [InteractiveEvent]) -> State {
        var state = State(title: root.title, currency: root.currency, creator: creator)
        var usedExpenseIDs = Set<String>(), usedSettlementIDs = Set<String>()
        for event in operations {
            guard let name = event.envelope.op, let op = Op(rawValue: name) else { continue }
            let sender = event.sender
            switch op {
            case .addExpense:
                guard !state.isFull, let data = InteractiveCodec.data(ExpenseData.self, from: event.envelope),
                      isValidID(data.expense.id), !usedExpenseIDs.contains(data.expense.id),
                      isValidText(data.expense.description), let payer = try? UserID(data.expense.payer),
                      let shares = shares(of: data.expense) else { continue }
                usedExpenseIDs.insert(data.expense.id)
                state.entries.append(Entry(value: .expense(data.expense), addedBy: sender, timestamp: event.timestamp))
                apply(payer: payer, amount: data.expense.amountMinor, shares: shares, sign: 1, to: &state.balances)
            case .addSettlement:
                guard !state.isFull, let data = InteractiveCodec.data(SettlementData.self, from: event.envelope) else { continue }
                let settlement = data.settlement
                guard isValidID(settlement.id), !usedSettlementIDs.contains(settlement.id),
                      (1...maximumAmountMinor).contains(settlement.amountMinor),
                      let from = try? UserID(settlement.from), let to = try? UserID(settlement.to), from != to,
                      sender == from || sender == to else { continue }
                usedSettlementIDs.insert(settlement.id)
                state.entries.append(Entry(value: .settlement(settlement), addedBy: sender, timestamp: event.timestamp))
                apply(payer: from, amount: settlement.amountMinor, shares: [to: settlement.amountMinor], sign: 1, to: &state.balances)
            case .voidExpense, .voidSettlement:
                guard let data = InteractiveCodec.data(VoidData.self, from: event.envelope) else { continue }
                let prefix = op == .voidExpense ? "e:" : "s:"
                guard let at = state.entries.firstIndex(where: { $0.id == prefix + data.id }), !state.entries[at].isVoided,
                      sender == state.entries[at].addedBy || sender == state.creator else { continue }
                state.entries[at].isVoided = true
                switch state.entries[at].value {
                case .expense(let expense):
                    if let payer = try? UserID(expense.payer), let shares = shares(of: expense) {
                        apply(payer: payer, amount: expense.amountMinor, shares: shares, sign: -1, to: &state.balances)
                    }
                case .settlement(let settlement):
                    if let from = try? UserID(settlement.from), let to = try? UserID(settlement.to) {
                        apply(payer: from, amount: settlement.amountMinor, shares: [to: settlement.amountMinor], sign: -1, to: &state.balances)
                    }
                }
            }
        }
        return state
    }

    /// The payer is owed the amount; each member owes their share. `sign` -1 undoes it (a void).
    private static func apply(payer: UserID, amount: Int64, shares: [UserID: Int64], sign: Int64, to balances: inout [UserID: Int64]) {
        balances[payer, default: 0] += sign * amount
        for (member, share) in shares { balances[member, default: 0] -= sign * share }
        for (member, value) in balances where value == 0 { balances.removeValue(forKey: member) }
    }

    private struct ExpenseData: Codable { let expense: Expense }
    private struct SettlementData: Codable { let settlement: Settlement }
    private struct VoidData: Decodable {
        let id: String
        private enum CodingKeys: String, CodingKey { case expense, settlement }
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            guard let id = try container.decodeIfPresent(String.self, forKey: .expense) ?? container.decodeIfPresent(String.self, forKey: .settlement)
            else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "no id")) }  // l10n:exempt: decoding diagnostic, never shown
            self.id = id
        }
    }

    public static func isValidText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= maximumTextLength
    }

    public static func isValidCurrency(_ code: String) -> Bool {
        code.count == 3 && code.unicodeScalars.allSatisfy { ("A"..."Z").contains($0) }
    }

    static func isValidID(_ id: String) -> Bool {
        (1...16).contains(id.count) && id.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
    }

    // MARK: Writing

    /// What other clients show for a new ledger (English).
    public static func fallback(_ root: Root) -> String {
        "💰 Shared expenses: \(root.title) (\(root.currency))"  // l10n:exempt: message body sent to other clients
    }

    public static func outgoingRoot(_ root: Root) throws(HaloError) -> OutgoingInteractive {
        guard isValidText(root.title), isValidCurrency(root.currency) else { throw .invalidInput("LEDGER") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }

    public static func outgoingExpense(_ expense: Expense, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        guard isValidID(expense.id), isValidText(expense.description), (try? UserID(expense.payer)) != nil, shares(of: expense) != nil else {
            throw .invalidInput("LEDGER_EXPENSE")
        }
        return try operation(.addExpense, data: ExpenseData(expense: expense), root: root, opID: opID)
    }

    public static func outgoingSettlement(_ settlement: Settlement, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        guard isValidID(settlement.id), (1...maximumAmountMinor).contains(settlement.amountMinor), settlement.from != settlement.to,
              (try? UserID(settlement.from)) != nil, (try? UserID(settlement.to)) != nil else { throw .invalidInput("LEDGER_SETTLEMENT") }
        return try operation(.addSettlement, data: SettlementData(settlement: settlement), root: root, opID: opID)
    }

    public static func outgoingVoid(_ entry: Entry, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        switch entry.value {
        case .expense(let expense):
            struct Data: Encodable { let expense: String }
            return try operation(.voidExpense, data: Data(expense: expense.id), root: root, opID: opID)
        case .settlement(let settlement):
            struct Data: Encodable { let settlement: String }
            return try operation(.voidSettlement, data: Data(settlement: settlement.id), root: root, opID: opID)
        }
    }

    private static func operation<Payload: Encodable>(_ op: Op, data: Payload, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        OutgoingInteractive(role: .update, relatesTo: root,
                            payload: try InteractiveCodec.encode(kind: kind, version: version, op: op.rawValue, opID: opID, data: data))
    }
}
