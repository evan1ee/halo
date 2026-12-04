import Foundation
@testable import HaloDomain
import HaloFoundation
import Testing

/// The coordinator's decision (docs/coin/CLIENT.md §6): every entry it builds is checked by appending it and reducing again.
@Suite("CoinSettler (M27-4)")
struct CoinSettlerTests {
    typealias F = CoinFixture
    let now: Int64 = 10_000

    /// Bob holds 100.
    func funded() -> CoinChain {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 100), id: "mint")
        return chain
    }

    func state(_ chain: CoinChain, _ intents: [CoinEvent]) throws -> CoinLedgerState {
        try #require(CoinReducer.reduce(genesis: F.genesis(), events: chain.events + intents))
    }

    /// Decides, appends what was decided, and reduces again.
    func settle(_ chain: inout CoinChain, _ intents: [CoinEvent], at time: Int64? = nil) throws -> (CoinWire.Entry, CoinLedgerState) {
        let before = try state(chain, intents)
        let entry = try #require(CoinSettler.next(state: before, events: chain.events + intents, me: F.coordinator, now: time ?? now))
        #expect(entry.seq == chain.seq + 1 && entry.prev == chain.head && entry.epoch == before.epoch)
        chain.append(entry.operation, id: "s\(entry.seq)")
        let after = try state(chain, intents)
        #expect(after.issues.isEmpty)
        #expect(after.status == .complete)
        return (entry, after)
    }

    @Test("A covered transfer is settled and applies; then nothing is pending")
    func transfer() throws {
        var chain = funded()
        let intents = [F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 30)]
        let (entry, after) = try settle(&chain, intents)
        #expect(entry.operation == .transfer(intent: F.id("i1"), from: F.bob, to: F.carol, amount: 30))
        #expect(after.balance(of: CoinAccount(F.bob)) == 70 && after.balance(of: CoinAccount(F.carol)) == 30)
        #expect(after.pendingIntents.isEmpty)
        #expect(CoinSettler.next(state: after, events: chain.events + intents, me: F.coordinator, now: now) == nil)
    }

    @Test("Intents are settled oldest first; an uncovered one is rejected, a burn lowers the supply")
    func order() throws {
        var chain = funded()
        let intents = [
            F.intent("late", from: F.bob, .burn, amount: 40, at: 3_000),
            F.intent("early", from: F.bob, .transfer(to: F.carol), amount: 80, at: 2_000),
        ]
        let (first, _) = try settle(&chain, intents)
        #expect(first.operation == .transfer(intent: F.id("early"), from: F.bob, to: F.carol, amount: 80))
        let (second, after) = try settle(&chain, intents)
        #expect(second.operation == .reject(intent: F.id("late"), reason: .insufficientBalance))
        #expect(after.supply == 100)
        let burn = [F.intent("burn", from: F.carol, .burn, amount: 30)]
        let (third, burned) = try settle(&chain, intents + burn)
        #expect(third.operation == .burn(intent: F.id("burn"), from: F.carol, amount: 30))
        #expect(burned.supply == 70)
    }

    @Test("An intent that expires within the margin is rejected as expired")
    func expiry() throws {
        var chain = funded()
        let intents = [F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 1, expiresAt: now + CoinSettler.expiryMargin - 1)]
        let (entry, _) = try settle(&chain, intents)
        #expect(entry.operation == .reject(intent: F.id("i1"), reason: .expired))
        var open = funded()
        let later = [F.intent("i2", from: F.bob, .transfer(to: F.carol), amount: 1, expiresAt: now + CoinSettler.expiryMargin + 1)]
        #expect(try settle(&open, later).0.operation == .transfer(intent: F.id("i2"), from: F.bob, to: F.carol, amount: 1))
    }

    @Test("A transfer to someone who isn't a joined member is rejected; unknown membership doesn't reject")
    func nonMember() throws {
        var chain = funded()
        let intents = [F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 5)]
        let before = try state(chain, intents)
        let entry = try #require(CoinSettler.next(state: before, events: chain.events + intents, me: F.coordinator, now: now,
                                                  isMember: { $0 != F.carol }))
        #expect(entry.operation == .reject(intent: F.id("i1"), reason: .notMember))
        chain.append(entry.operation, id: "s")
        let after = try state(chain, intents)
        #expect(after.issues.isEmpty && after.pendingIntents.isEmpty && after.balance(of: CoinAccount(F.bob)) == 100)
        let burn = [F.intent("b", from: F.bob, .burn, amount: 1)]
        #expect(CoinSettler.next(state: try state(funded(), burn), events: funded().events + burn, me: F.coordinator, now: now,
                                 isMember: { _ in false })?.operation == .burn(intent: F.id("b"), from: F.bob, amount: 1))
    }

    @Test("Only the epoch's coordinator device writes, and only on a complete ledger")
    func whoWrites() throws {
        let chain = funded()
        let intents = [F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 1)]
        let ready = try state(chain, intents)
        #expect(CoinSettler.next(state: ready, events: chain.events + intents, me: CoinCoordinator(user: F.alice, device: F.aliceOtherDevice), now: now) == nil)
        #expect(CoinSettler.next(state: ready, events: chain.events + intents, me: CoinCoordinator(user: F.bob, device: F.bobDevice), now: now) == nil)
        // A gap (the mint is missing): incomplete, so nothing is written.
        var gapped = funded()
        gapped.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "m2")
        let events = Array(gapped.events.dropFirst()) + intents
        let incomplete = try #require(CoinReducer.reduce(genesis: F.genesis(), events: events))
        #expect(incomplete.status != .complete)
        #expect(CoinSettler.next(state: incomplete, events: events, me: F.coordinator, now: now) == nil)
    }

    @Test("Entries on top of the head: authority and takeover start the next epoch")
    func epochs() throws {
        let state = try state(funded(), [])
        let next = CoinCoordinator(user: F.bob, device: F.bobDevice)
        #expect(CoinSettler.entry(state, .authority(next)).epoch == state.epoch + 1)
        #expect(CoinSettler.entry(state, .takeover(next, abandon: [])).epoch == state.epoch + 1)
        #expect(CoinSettler.entry(state, .mint(to: .treasury, amount: 1)).epoch == state.epoch)
        #expect(CoinSettler.entry(state, .mint(to: .treasury, amount: 1)).seq == state.head.seq + 1)
    }
}

@Suite("CoinNotice (D190)")
struct CoinNoticeTests {
    @Test("Only transfers get a notice; amounts show the currency's decimals; the content mentions the recipient")
    func notice() throws {
        let cents = CoinCurrency(code: "EUR", name: "Euro points", decimals: 2)
        let notice = try #require(CoinNotice.after(.transfer(intent: CoinFixture.id("i"), from: CoinFixture.bob, to: CoinFixture.carol, amount: 5), currency: cents))
        #expect(notice.body == "🪙 @bob:x.org sent @carol:y.org 0.05 EUR")
        #expect(CoinNotice.format(1234, decimals: 2) == "12.34" && CoinNotice.format(7, decimals: 0) == "7")
        #expect(CoinNotice.after(.burn(intent: CoinFixture.id("i"), from: CoinFixture.bob, amount: 1), currency: cents) == nil)
        let content = try CanonicalJSON.parse(notice.contentJSON)
        #expect(content.object?["m.mentions"] == .object(["user_ids": .array([.string("@carol:y.org")])]))
        #expect(content.object?["msgtype"] == .string("m.text"))
    }
}
