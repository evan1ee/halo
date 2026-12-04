import Foundation
@testable import HaloDomain
import HaloFoundation
import Testing

/// Coin transfer notices as IMP cards (D190, amended; CLIENT §6a): built from the verified chain only, checked by every reader
/// against its own ledger, never a ledger record.
@Suite("Coin transfer notice (D190)")
struct CoinTransferNoticeTests {
    typealias F = CoinFixture

    /// Bob holds 100, then Alice (the coordinator) settles a transfer of 30 to Carol at seq 2.
    func settled() throws -> (CoinLedgerState, CoinAppliedEntry, [CoinEvent]) {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 100), id: "mint")
        let intent = F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 30)
        chain.append(.transfer(intent: F.id("i1"), from: F.bob, to: F.carol, amount: 30), id: "s2")
        let events = chain.events + [intent]
        let state = try #require(CoinReducer.reduce(genesis: F.genesis(), events: events))
        let entry = try #require(state.history.last)
        return (state, entry, events)
    }

    func card(_ state: CoinLedgerState, _ entry: CoinAppliedEntry) throws -> CoinTransferModule.Notice {
        try #require(CoinTransferModule.notice(for: entry, in: state))
    }

    @Test("Only a transfer on the verified chain gets a notice, built from the entry; the content is an IMP root with a mention")
    func built() throws {
        let (state, entry, _) = try settled()
        let notice = try #require(CoinNotice.after(entry, in: state))
        #expect(notice.mention == F.carol)
        #expect(notice.body == "🪙 @bob:x.org sent @carol:y.org 30 STAR")
        #expect(notice.card == CoinTransferModule.Notice(ledger: F.ledger, seq: entry.position.seq, hash: entry.position.hash,
                                                          from: F.bob, to: F.carol, amount: 30, code: "STAR", decimals: 0))
        // A mint is no transfer; an entry the chain doesn't hold (here: from another history) gets nothing.
        let mint = try #require(state.history.first)
        #expect(CoinNotice.after(mint, in: state) == nil)
        let foreign = CoinAppliedEntry(position: CoinChainPosition(seq: 9, hash: String(repeating: "a", count: 64), eventID: F.id("x")),
                                       type: .settlement, op: "transfer", sender: F.alice, timestamp: 1,
                                       operation: .transfer(intent: F.id("i9"), from: F.bob, to: F.carol, amount: 99))
        #expect(CoinNotice.after(foreign, in: state) == nil)

        // The content other clients read: m.text, the sentence, the mention, no relation; Halo reads the card from it.
        let content = try #require(try JSONSerialization.jsonObject(with: notice.contentJSON) as? [String: Any])
        #expect(content["msgtype"] as? String == "m.text" && content["m.relates_to"] == nil)
        #expect((content["m.mentions"] as? [String: Any])?["user_ids"] as? [String] == ["@carol:y.org"])
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
        #expect(envelope.role == .root && envelope.kind == .coinTransfer)
        let root = InteractiveEvent(eventID: F.id("notice"), sender: F.alice, timestamp: 5_000, envelope: envelope)
        #expect(InteractiveTimelineState([root])[F.id("notice")] == .coinTransfer(notice.card))
        #expect(CoinNotice.format(1234, decimals: 2) == "12.34" && CoinNotice.format(7, decimals: 0) == "7")
    }

    @Test("Invalid payloads show the fallback text, never a card")
    func invalid() throws {
        let (state, entry, _) = try settled()
        let good = try card(state, entry)
        func encoded(_ change: (inout [String: Any]) -> Void, version: Int = 1) throws -> InteractiveTimelineState.Object? {
            var data = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(good)) as? [String: Any])
            change(&data)
            let content: [String: Any] = ["msgtype": "m.text", "body": "🪙",
                                          InteractiveCodec.contentKey: ["kind": "manage.coin", "v": version, "data": data]]
            guard let envelope = InteractiveCodec.decode(type: "m.room.message", content: content) else { return nil }
            let root = InteractiveEvent(eventID: F.id("n"), sender: F.alice, timestamp: 1, envelope: envelope)
            return InteractiveTimelineState([root])[F.id("n")]
        }
        #expect(try encoded { _ in } == .coinTransfer(good))
        let broken: [(String, (inout [String: Any]) -> Void)] = [
            ("zero", { $0["amount"] = 0 }), ("negative", { $0["amount"] = -5 }),
            ("too much", { $0["amount"] = CoinProtocol.maximumAmount + 1 }), ("amount as text", { $0["amount"] = "30" }),
            ("short hash", { $0["hash"] = "abc" }), ("upper-case hash", { $0["hash"] = String(repeating: "A", count: 64) }),
            ("no ledger", { $0["ledger"] = nil }), ("bad ledger", { $0["ledger"] = "genesis" }),
            ("bad sender", { $0["from"] = "bob" }), ("to self", { $0["to"] = $0["from"] }),
            ("seq 0", { $0["seq"] = 0 }), ("lower-case code", { $0["code"] = "star" }), ("7 decimals", { $0["decimals"] = 7 }),
        ]
        for (name, change) in broken {
            #expect(try encoded(change) == .fallback(.invalid), "\(name)")
        }
        #expect(try encoded({ _ in }, version: 2) == .fallback(.newerVersion))
        // As an operation (a relation to some root) it is no notice.
        let update = InteractiveEnvelope(role: .notifyUpdate, kind: .coinTransfer, version: 1, op: "x", opID: "y",
                                         data: try JSONEncoder().encode(good), relatesTo: F.ledger)
        #expect(CoinTransferModule.decode(update) == nil)
    }

    @Test("A reader calls a notice settled only when its own ledger has the same transfer, written by the notice's sender")
    func verify() throws {
        let (state, entry, _) = try settled()
        let good = try card(state, entry)
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: state) == .settled)
        // Sent by someone who didn't write the entry (a member copying a notice).
        #expect(CoinTransferModule.verify(good, sender: F.eve, ledger: state) == .mismatch)
        func changed(_ amount: Int64 = 30, to: UserID = F.carol, hash: String? = nil, code: String = "STAR") -> CoinTransferModule.Notice {
            CoinTransferModule.Notice(ledger: F.ledger, seq: good.seq, hash: hash ?? good.hash, from: F.bob, to: to, amount: amount,
                                      code: code, decimals: 0)
        }
        #expect(CoinTransferModule.verify(changed(300), sender: F.alice, ledger: state) == .mismatch)
        #expect(CoinTransferModule.verify(changed(to: F.eve), sender: F.alice, ledger: state) == .mismatch)
        #expect(CoinTransferModule.verify(changed(hash: String(repeating: "0", count: 64)), sender: F.alice, ledger: state) == .mismatch)
        #expect(CoinTransferModule.verify(changed(code: "GOLD"), sender: F.alice, ledger: state) == .mismatch)
        // A notice about the mint's position claims a transfer that isn't there.
        let atMint = CoinTransferModule.Notice(ledger: F.ledger, seq: 1, hash: try #require(state.history.first).position.hash,
                                               from: F.bob, to: F.carol, amount: 30, code: "STAR", decimals: 0)
        #expect(CoinTransferModule.verify(atMint, sender: F.alice, ledger: state) == .mismatch)
        // Another ledger, or none here: nothing is claimed.
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: nil) == .checking)
    }

    @Test("A notice that arrives before its settlement waits, then settles; without the settlement it never settles")
    func ordering() throws {
        let (state, entry, events) = try settled()
        let good = try card(state, entry)
        // This device has read the chain only up to the mint: the settlement isn't here yet.
        let before = try #require(CoinReducer.reduce(genesis: F.genesis(), events: events.filter { $0.eventID != F.id("s2") }))
        #expect(before.head.seq < good.seq)
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: before) == .checking)
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: state) == .settled)
        // A notice for a position the chain has already filled with something else.
        var other = CoinChain()
        other.append(.mint(to: CoinAccount(F.bob), amount: 100), id: "mint")
        other.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "s2")
        let forked = try #require(CoinReducer.reduce(genesis: F.genesis(), events: other.events))
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: forked) == .mismatch)
    }

    @Test("A ledger read only in part can't check a notice; a missing notice changes nothing")
    func unverifiableAndMissing() throws {
        let (state, entry, events) = try settled()
        let good = try card(state, entry)
        // Without the mint (undecryptable here) the chain stops before the settlement: incomplete.
        let partial = try #require(CoinReducer.reduce(genesis: F.genesis(), events: events.filter { $0.eventID != F.id("mint") }))
        #expect(partial.status == .incomplete)
        #expect(CoinTransferModule.verify(good, sender: F.alice, ledger: partial) == .unverifiable)
        // No notice at all: the ledger is the same as with one (notices are never read by HCP).
        let again = try #require(CoinReducer.reduce(genesis: F.genesis(), events: events))
        #expect(again == state && again.balance(of: CoinAccount(F.carol)) == 30)
    }

    @Test("Duplicate notices point at the same single entry; the ledger and its balances don't change")
    func duplicates() throws {
        let (state, entry, events) = try settled()
        let notice = try #require(CoinNotice.after(entry, in: state))
        let content = try #require(try JSONSerialization.jsonObject(with: notice.contentJSON) as? [String: Any])
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
        let roots = (1...3).map { InteractiveEvent(eventID: F.id("n\($0)"), sender: F.alice, timestamp: Int64($0), envelope: envelope) }
        let timeline = InteractiveTimelineState(roots)
        #expect(roots.allSatisfy { timeline[$0.eventID] == .coinTransfer(notice.card) })
        #expect(roots.allSatisfy { _ in CoinTransferModule.verify(notice.card, sender: F.alice, ledger: state) == .settled })
        // Notices aren't Coin events: the reducer is given the same events and nothing more, so one transfer stays one.
        #expect(state.history.filter { $0.op == "transfer" }.count == 1)
        #expect(state.balance(of: CoinAccount(F.bob)) == 70 && state.balance(of: CoinAccount(F.carol)) == 30 && state.supply == 100)
        #expect(CoinWire.entry(type: .settlement, .object([:]), ledger: F.ledger) == nil)
        _ = events
    }
}
