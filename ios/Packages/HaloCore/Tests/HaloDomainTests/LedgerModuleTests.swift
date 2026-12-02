import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

/// `manage.ledger` (M23-8, PROTOCOL §5–§7): integer splits, balances that always sum to zero, settle-up, permissions, and the
/// same state whatever order the events arrive in.
@Suite("Ledger (M23-8)")
struct LedgerModuleTests {
    static let ids = ["@ann:x.org", "@bob:x.org", "@cy:x.org", "@dee:x.org", "@ed:x.org", "@flo:x.org", "@gus:x.org", "@hal:x.org", "@ivy:x.org"]
    static func user(_ index: Int) -> UserID { try! UserID(ids[index]) }  // swiftlint:disable:this force_try
    let root = LedgerModule.Root(title: "Lisbon trip", currency: "EUR")
    let rootID = try! EventID("$ledger")  // swiftlint:disable:this force_try

    func event(_ number: Int, _ op: LedgerModule.Op, _ data: some Encodable, by sender: UserID, at timestamp: Int64? = nil,
               opID: String? = nil) throws -> InteractiveEvent {
        InteractiveEvent(eventID: try EventID("$op\(number)"), sender: sender, timestamp: timestamp ?? Int64(number),
                         envelope: InteractiveEnvelope(role: .update, kind: .ledger, version: 1, op: op.rawValue, opID: opID ?? "op-\(number)",
                                                       data: try JSONEncoder().encode(data), relatesTo: rootID))
    }
    struct ExpenseData: Encodable { let expense: LedgerModule.Expense }
    struct SettlementData: Encodable { let settlement: LedgerModule.Settlement }
    struct VoidExpense: Encodable { let expense: String }
    struct VoidSettlement: Encodable { let settlement: String }

    func expense(_ id: String, payer: Int, _ amount: Int64, between: [Int]) -> LedgerModule.Expense {
        .init(id: id, payer: Self.ids[payer], amountMinor: amount, description: "Dinner", split: .equal(between: between.map { Self.ids[$0] }))
    }

    func reduce(_ operations: [InteractiveEvent], creator: UserID = user(0)) throws -> LedgerModule.State {
        let rootEvent = InteractiveEvent(eventID: rootID, sender: creator, timestamp: 0, envelope: InteractiveEnvelope(
            role: .root, kind: .ledger, version: 1, data: try JSONEncoder().encode(root)))
        guard case .ledger(let state) = InteractiveTimelineState([rootEvent] + operations)[rootID] else {
            Issue.record("no ledger")
            return LedgerModule.reduce(root, creator: creator, operations: [])
        }
        return state
    }

    // MARK: Splits

    @Test("equal splits, exhaustively for 1…600 minor units and 1…9 members: shares sum to the amount, differ by at most one, and the extra units go to the lowest user IDs")
    func equalSplitsExhaustive() throws {
        for count in 1...9 {
            let members = Array(Self.ids.prefix(count))
            for amount in Int64(1)...600 {
                let shares = try #require(LedgerModule.shares(of: .init(id: "x", payer: Self.ids[0], amountMinor: amount, description: "d",
                                                                         split: .equal(between: members.reversed()))))
                #expect(shares.values.reduce(0, +) == amount)
                let sorted = members.map { shares[try! UserID($0)]! }  // swiftlint:disable:this force_try force_unwrapping
                #expect(sorted.max()! - sorted.min()! <= 1)  // swiftlint:disable:this force_unwrapping
                #expect(sorted == sorted.sorted(by: >), "the remainder goes to members in user-ID order: \(amount) / \(count)")
            }
        }
    }

    @Test("amount splits must sum to the expense; duplicates, empty, negative and oversize splits are invalid")
    func splitValidation() {
        func shares(_ amount: Int64, _ split: LedgerModule.Split) -> [UserID: Int64]? {
            LedgerModule.shares(of: .init(id: "x", payer: Self.ids[0], amountMinor: amount, description: "d", split: split))
        }
        #expect(shares(1000, .amounts([Self.ids[0]: 700, Self.ids[1]: 300])) == [Self.user(0): 700, Self.user(1): 300])
        #expect(shares(1000, .amounts([Self.ids[0]: 700, Self.ids[1]: 299])) == nil, "must sum to the amount")
        #expect(shares(1000, .amounts([Self.ids[0]: 1100, Self.ids[1]: -100])) == nil, "no negative shares")
        #expect(shares(1000, .equal(between: [Self.ids[0], Self.ids[0]])) == nil, "no duplicate members")
        #expect(shares(1000, .equal(between: [])) == nil)
        #expect(shares(0, .equal(between: [Self.ids[0]])) == nil, "no zero expense")
        #expect(shares(-5, .equal(between: [Self.ids[0]])) == nil)
        #expect(shares(LedgerModule.maximumAmountMinor + 1, .equal(between: [Self.ids[0]])) == nil)
        #expect(shares(1000, .equal(between: ["not a user"])) == nil)
    }

    // MARK: Balances and settle-up

    /// A random ledger: expenses (equal and by amounts), settlements between members, and voids, from a seed.
    func randomOperations(seed: UInt64, count: Int) throws -> [InteractiveEvent] {
        var random = SeededGenerator(seed: seed)
        var events: [InteractiveEvent] = []
        var expenses: [(String, UserID)] = [], settlements: [(String, UserID)] = []
        for number in 0..<count {
            let roll = Int.random(in: 0..<10, using: &random)
            let payer = Int.random(in: 0..<6, using: &random)
            if roll < 6 {
                let amount = Int64.random(in: 1...250_000, using: &random)
                let members = Array(Set((0..<Int.random(in: 1...6, using: &random)).map { _ in Int.random(in: 0..<6, using: &random) }))
                let split: LedgerModule.Split
                if roll < 4 {
                    split = .equal(between: members.map { Self.ids[$0] })
                } else {
                    var left = amount, shares: [String: Int64] = [:]
                    for (index, member) in members.enumerated() {
                        let share = index == members.count - 1 ? left : Int64.random(in: 0...left, using: &random)
                        shares[Self.ids[member]] = share
                        left -= share
                    }
                    split = .amounts(shares)
                }
                let id = "e\(number)"
                expenses.append((id, Self.user(payer)))
                events.append(try event(number, .addExpense, ExpenseData(expense: .init(id: id, payer: Self.ids[payer], amountMinor: amount,
                                                                                      description: "x", split: split)), by: Self.user(payer)))
            } else if roll < 8 {
                let to = (payer + Int.random(in: 1..<6, using: &random)) % 6
                let id = "s\(number)"
                settlements.append((id, Self.user(payer)))
                events.append(try event(number, .addSettlement, SettlementData(settlement: .init(
                    id: id, from: Self.ids[payer], to: Self.ids[to], amountMinor: Int64.random(in: 1...90_000, using: &random))), by: Self.user(payer)))
            } else if roll == 8, let (id, by) = expenses.randomElement(using: &random) {
                events.append(try event(number, .voidExpense, VoidExpense(expense: id), by: by))
            } else if let (id, by) = settlements.randomElement(using: &random) {
                events.append(try event(number, .voidSettlement, VoidSettlement(settlement: id), by: by))
            }
        }
        return events
    }

    @Test("balances always sum to zero, and settle-up clears them in at most n − 1 transfers (300 random ledgers)")
    func balancesSumToZero() throws {
        for seed in UInt64(1)...300 {
            let state = try reduce(try randomOperations(seed: seed, count: Int(seed % 60) + 1))
            #expect(state.balances.values.reduce(0, +) == 0, "seed \(seed)")
            #expect(!state.balances.values.contains(0), "members at zero are left out")
            let transfers = state.settleUp
            #expect(transfers.count <= max(0, state.balances.count - 1), "seed \(seed)")
            var after = state.balances
            for transfer in transfers {
                #expect(transfer.amountMinor > 0)
                after[transfer.from, default: 0] += transfer.amountMinor
                after[transfer.to, default: 0] -= transfer.amountMinor
            }
            #expect(after.values.allSatisfy { $0 == 0 }, "settle-up clears every balance, seed \(seed)")
        }
    }

    @Test("permutations: the same events in any arrival order, with duplicates, give the same ledger (100 ledgers × 5 orders)")
    func permutationInvariance() throws {
        for seed in UInt64(1)...100 {
            let events = try randomOperations(seed: seed, count: 40)
            let expected = try reduce(events)
            var random = SeededGenerator(seed: seed &* 7919)
            for _ in 0..<5 {
                var shuffled = events
                shuffled.shuffle(using: &random)
                shuffled += shuffled.prefix(3)  // a retried send delivered twice
                #expect(try reduce(shuffled) == expected, "seed \(seed)")
            }
        }
    }

    @Test("an example: Ann pays 42.00 for three; Bob settles 14.00; Cy owes Ann 14.00")
    func example() throws {
        let state = try reduce([
            try event(1, .addExpense, ExpenseData(expense: expense("e1", payer: 0, 4200, between: [0, 1, 2])), by: Self.user(0)),
            try event(2, .addSettlement, SettlementData(settlement: .init(id: "s1", from: Self.ids[1], to: Self.ids[0], amountMinor: 1400)), by: Self.user(1)),
        ])
        #expect(state.balances == [Self.user(0): 1400, Self.user(2): -1400])
        #expect(state.settleUp == [.init(from: Self.user(2), to: Self.user(0), amountMinor: 1400)])
        #expect(state.totalSpentMinor == 4200)
    }

    // MARK: Permissions, voids, limits

    @Test("voids: by whoever added the entry or the ledger's creator, never twice; a void undoes the entry's effect")
    func voids() throws {
        let add = try event(1, .addExpense, ExpenseData(expense: expense("e1", payer: 1, 900, between: [1, 2, 3])), by: Self.user(1))
        let byStranger = try event(2, .voidExpense, VoidExpense(expense: "e1"), by: Self.user(2))
        #expect(try reduce([add, byStranger]).entries[0].isVoided == false, "Cy neither added it nor made the ledger")
        let byCreator = try event(3, .voidExpense, VoidExpense(expense: "e1"), by: Self.user(0))
        let voided = try reduce([add, byCreator])
        #expect(voided.entries[0].isVoided && voided.balances.isEmpty && voided.totalSpentMinor == 0)
        let twice = try event(4, .voidExpense, VoidExpense(expense: "e1"), by: Self.user(1))
        #expect(try reduce([add, byCreator, twice]).balances.isEmpty, "a second void changes nothing")
    }

    @Test("settlements: only by `from` or `to`, never to oneself; duplicate expense IDs and invalid expenses are ignored")
    func permissionsAndValidation() throws {
        let third = try event(1, .addSettlement, SettlementData(settlement: .init(id: "s1", from: Self.ids[1], to: Self.ids[0], amountMinor: 100)), by: Self.user(2))
        let toSelf = try event(2, .addSettlement, SettlementData(settlement: .init(id: "s2", from: Self.ids[1], to: Self.ids[1], amountMinor: 100)), by: Self.user(1))
        let first = try event(3, .addExpense, ExpenseData(expense: expense("e1", payer: 0, 300, between: [0, 1])), by: Self.user(0))
        let sameID = try event(4, .addExpense, ExpenseData(expense: expense("e1", payer: 1, 999, between: [0, 1])), by: Self.user(1))
        let badSplit = try event(5, .addExpense, ExpenseData(expense: .init(id: "e2", payer: Self.ids[0], amountMinor: 100, description: "x",
                                                                              split: .amounts([Self.ids[1]: 99]))), by: Self.user(0))
        let state = try reduce([third, toSelf, first, sameID, badSplit])
        #expect(state.entries.map(\.id) == ["e:e1"])
        #expect(state.balances == [Self.user(0): 150, Self.user(1): -150])
    }

    @Test("a ledger stops taking entries at 500 (PROTOCOL §7)")
    func limit() throws {
        var events: [InteractiveEvent] = []
        for number in 0..<505 {
            events.append(try event(number, .addExpense, ExpenseData(expense: expense("e\(number)", payer: 0, 2, between: [0, 1])), by: Self.user(0)))
        }
        let state = try reduce(events)
        #expect(state.entries.count == 500 && state.isFull)
        #expect(state.balances == [Self.user(0): 500, Self.user(1): -500])
    }

    @Test("roots: an invalid currency or title is the fallback; the wire format matches PROTOCOL §5")
    func rootsAndWire() throws {
        func object(_ root: LedgerModule.Root) throws -> InteractiveTimelineState.Object? {
            InteractiveTimelineState([InteractiveEvent(eventID: rootID, sender: Self.user(0), timestamp: 0, envelope: InteractiveEnvelope(
                role: .root, kind: .ledger, version: 1, data: try JSONEncoder().encode(root)))])[rootID]
        }
        #expect(try object(.init(title: "Trip", currency: "eur")) == .fallback(.invalid))
        #expect(try object(.init(title: " ", currency: "EUR")) == .fallback(.invalid))
        let outgoing = try LedgerModule.outgoingRoot(root)
        #expect(outgoing.body == "💰 Shared expenses: Lisbon trip (EUR)")

        let message = try LedgerModule.outgoingExpense(expense("e9x2", payer: 0, 4200, between: [0, 1, 2]), root: rootID, opID: "c1")
        let json = try #require(try JSONSerialization.jsonObject(with: message.payload) as? [String: Any])
        let data = try #require(json["data"] as? [String: Any])
        let sent = try #require(data["expense"] as? [String: Any])
        #expect(json["op"] as? String == "expense.add" && json["kind"] as? String == "manage.ledger")
        #expect(sent["amount_minor"] as? Int == 4200 && sent["payer"] as? String == Self.ids[0])
        #expect((sent["split"] as? [String: Any])?["type"] as? String == "equal")
        #expect(throws: HaloError.self) { try LedgerModule.outgoingExpense(expense("e1", payer: 0, 0, between: [0]), root: rootID, opID: "c2") }
    }
}

/// SplitMix64: a seedable generator, so property tests are reproducible.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
