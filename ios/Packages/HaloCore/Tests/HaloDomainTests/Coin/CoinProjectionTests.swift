import Foundation
@testable import HaloDomain
import HaloFoundation
import Testing

/// The projection's write rules (docs/coin/CLIENT.md §5), which `SearchIndexStore` repeats in SQL.
@Suite("Coin projection (M27-3)")
struct CoinProjectionTests {
    typealias F = CoinFixture

    func ledgerEvents() -> (genesis: CoinEvent, events: [CoinEvent]) {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m1")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "m2")
        return (F.genesis(), chain.events)
    }

    @Test("Lane events build ledgers; a decrypted row is never replaced by an undecryptable copy; redacted wins")
    func applyPrecedence() throws {
        let (genesis, events) = ledgerEvents()
        var projection = CoinProjection()
        for event in [genesis] + events { projection.apply(event) }
        projection.apply(F.undecryptable(events[0]))
        let ledger = try #require(projection.ledgers(in: nil).first)
        #expect(ledger.events.map(\.eventID) == [F.id("m1"), F.id("m2")])
        #expect(ledger.reduced()?.balance(of: CoinAccount(F.bob)) == 15)
        projection.apply(F.redacted(events[1]))
        #expect(projection.ledgers(in: nil).first?.events.last?.payload == .redacted)
        projection.apply(events[1])  // a stale decrypted copy after the redaction
        #expect(projection.ledgers(in: nil).first?.events.last?.payload == .redacted)
        // Without a relation an undecryptable event can't be placed: not kept.
        projection.apply(CoinEvent(eventID: F.id("x"), room: F.room, sender: F.eve, senderDevice: nil, timestamp: 0, type: nil,
                                   relatesTo: nil, payload: .undecryptable))
        #expect(projection.rows[F.room]?[F.id("x")] == nil)
    }

    @Test("A redaction keeps the row without content; a redacted genesis removes the ledger")
    func redaction() throws {
        let (genesis, events) = ledgerEvents()
        var projection = CoinProjection()
        for event in [genesis] + events { projection.apply(event) }
        projection.redact(F.id("m1"), in: F.room)
        let state = try #require(projection.ledgers(in: nil).first?.reduced())
        #expect(state.status == .degraded)
        projection.redact(F.ledger, in: F.room)
        #expect(projection.ledgers(in: nil).isEmpty)
    }

    @Test("A server read replaces the ledger: unlisted rows are redacted, missing ones kept, a truncated read removes nothing")
    func replace() throws {
        let (genesis, events) = ledgerEvents()
        var projection = CoinProjection()
        for event in [genesis] + events { projection.apply(event) }
        var truncated = CoinLedgerRead(genesis: genesis, events: [events[0]], truncated: true)
        projection.replace(ledger: F.ledger, in: F.room, with: truncated)
        #expect(projection.rows[F.room]?[F.id("m2")]?.payload != .redacted)
        truncated.truncated = false
        truncated.missing = [F.id("m2")]
        projection.replace(ledger: F.ledger, in: F.room, with: truncated)
        #expect(projection.rows[F.room]?[F.id("m2")]?.payload != .redacted)
        projection.replace(ledger: F.ledger, in: F.room, with: CoinLedgerRead(genesis: genesis, events: [events[0]]))
        #expect(projection.rows[F.room]?[F.id("m2")]?.payload == .redacted)
        // A read brings what the lanes missed.
        var fresh = CoinProjection()
        fresh.replace(ledger: F.ledger, in: F.room, with: CoinLedgerRead(genesis: genesis, events: events))
        #expect(fresh.ledgers(in: [F.room]).first?.reduced()?.status == .complete)
        #expect(fresh.ledgers(in: [F.otherRoom]).isEmpty)
        fresh.remove(room: F.room)
        #expect(fresh.ledgers(in: nil).isEmpty)
    }

    @Test("Stored form: events and held slices round-trip, and slices written before Coin still decode")
    func codable() throws {
        let (genesis, events) = ledgerEvents()
        for event in [genesis, events[0], F.redacted(events[1]), F.undecryptable(events[0])] {
            let data = try JSONEncoder().encode(event)
            #expect(try JSONDecoder().decode(CoinEvent.self, from: data) == event)
        }
        let slice = SearchHistorySlice(reachedStart: true, coin: events)
        #expect(try JSONDecoder().decode(SearchHistorySlice.self, from: try JSONEncoder().encode(slice)) == slice)
        let old = #"{"entries":[],"undecryptable":[],"other":[],"reachedStart":false}"#
        #expect(try JSONDecoder().decode(SearchHistorySlice.self, from: Data(old.utf8)).coin.isEmpty)
        let operation = SearchIndexOperation.coinLedger(F.room, ledger: F.ledger, CoinLedgerRead(genesis: genesis, events: events, missing: [F.id("z")]))
        #expect(try JSONDecoder().decode(SearchIndexOperation.self, from: try JSONEncoder().encode(operation)) == operation)
    }
}
