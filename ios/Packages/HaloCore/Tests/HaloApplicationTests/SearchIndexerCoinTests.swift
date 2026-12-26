import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

/// The search indexer as the Coin projection's only writer.
@Suite("SearchIndexer Coin (M27-3)", .timeLimit(.minutes(1)))
struct SearchIndexerCoinTests {
    let room = try! RoomID("!coin:x.org")  // swiftlint:disable:this force_try
    let alice = try! UserID("@alice:x.org")  // swiftlint:disable:this force_try
    let device = try! DeviceID("ALICEDEV")  // swiftlint:disable:this force_try

    func genesis() throws -> (CoinEvent, String) {
        let out = CoinOutgoing.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil,
                                                        coordinator: CoinCoordinator(user: alice, device: device)))
        let event = try #require(CoinEvent.decoded(eventID: try EventID("$g"), room: room, sender: alice, senderDevice: device, timestamp: 1,
                                                   type: out.type.rawValue, contentJSON: out.contentJSON, isProven: true))
        return (event, out.hash(sender: alice, room: room, ledger: nil))
    }

    func mint(_ id: String, seq: Int64, prev: String, amount: Int64) throws -> (CoinEvent, String) {
        let ledger = try EventID("$g")
        let out = CoinOutgoing.entry(CoinWire.Entry(seq: seq, prev: prev, epoch: 0, operation: .mint(to: CoinAccount(alice), amount: amount)),
                                     ledger: ledger)
        let event = try #require(CoinEvent.decoded(eventID: try EventID(id), room: room, sender: alice, senderDevice: device, timestamp: seq + 1,
                                                   type: out.type.rawValue, contentJSON: out.contentJSON, isProven: true))
        return (event, out.hash(sender: alice, room: room, ledger: ledger))
    }

    func indexer(_ index: FakeSearchIndex, _ source: FakeMessageIndexSource, coin: FakeCoinLedgerSource?) -> SearchIndexer {
        SearchIndexer(index: index, source: source, rooms: { [] }, conditions: { SearchIndexPolicy.Conditions() },
                      coin: coin.map { SearchIndexer.Coin(source: $0, index: index) },
                      sleep: { duration in
                          if duration >= SearchIndexer.busyInterval, duration != SearchIndexer.settleDelay { try await Task.sleep(for: .seconds(60)) } else { await Task.yield() }
                      })
    }

    @Test("Live Coin events are written; a new genesis gives its room the Coin listeners")
    func liveLane() async throws {
        let index = FakeSearchIndex(), source = FakeMessageIndexSource()
        let indexer = indexer(index, source, coin: FakeCoinLedgerSource())
        await indexer.begin()
        let (genesis, hash) = try genesis()
        let (mint, _) = try mint("$m", seq: 1, prev: hash, amount: 7)
        source.yield(SearchLiveBatch(events: [.coin(genesis), .coin(mint)], touched: [room]))
        while index.coinProjection.ledgers(in: nil).first?.events.count != 1 { await Task.yield() }
        while !source.coinFollowed.contains(room) { await Task.yield() }
        let state = try #require(try await index.coinLedgers(in: nil).first?.reduced())
        #expect(state.status == .complete && state.balance(of: CoinAccount(alice)) == 7)
        await indexer.stop()
    }

    @Test("Repair replaces a ledger's rows with the server's read and follows the room")
    func repair() async throws {
        let index = FakeSearchIndex(), source = FakeMessageIndexSource(), coin = FakeCoinLedgerSource()
        let indexer = indexer(index, source, coin: coin)
        let (genesis, hash) = try genesis()
        let (m1, hash1) = try mint("$m1", seq: 1, prev: hash, amount: 7)
        let (m2, _) = try mint("$m2", seq: 2, prev: hash1, amount: 3)
        try await index.apply([.live([.coin(genesis), .coin(m2)])])  // the live lane missed m1: a gap
        #expect(try await index.coinLedger(genesis.eventID, in: room)?.reduced()?.status == .incomplete)
        coin.set(CoinLedgerRead(genesis: genesis, events: [m1, m2]), for: genesis.eventID)
        try await indexer.repairCoin(ledger: genesis.eventID, in: room)
        let state = try #require(try await index.coinLedger(genesis.eventID, in: room)?.reduced())
        #expect(state.status == .complete && state.balance(of: CoinAccount(alice)) == 10)
        #expect(coin.readCalls == [genesis.eventID] && source.coinFollowed == [room])
    }

    /// A read that lasts until the test lets it go.
    private final class HeldLedgerSource: CoinLedgerSourcePort {
        let started = AsyncStream.makeStream(of: Void.self), release = AsyncStream.makeStream(of: Void.self)
        func read(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinLedgerRead {
            started.continuation.finish()
            for await _ in release.stream {}
            throw .network(retryable: true)
        }
    }

    @Test("A nudge while a repair reads doesn't leave the history lane spinning: it kept the actor, so the repair never ended")
    func nudgedDuringRepair() async throws {
        let index = FakeSearchIndex(), held = HeldLedgerSource()
        let indexer = SearchIndexer(index: index, source: FakeMessageIndexSource(), rooms: { [] }, conditions: { SearchIndexPolicy.Conditions() },
                                    coin: SearchIndexer.Coin(source: held, index: index),
                                    sleep: { if $0 == SearchIndexer.idleInterval { try await Task.sleep(for: .seconds(60)) } else { await Task.yield() } })
        await indexer.begin()
        for await status in await indexer.statuses() where status.phase == .done { break }
        let ledger = try EventID("$g")
        let repair = Task { try await indexer.repairCoin(ledger: ledger, in: room) }
        for await _ in held.started.stream {}
        await indexer.conditionsChanged()
        for _ in 0..<100 { await Task.yield() }
        held.release.continuation.finish()
        await #expect(throws: HaloError.network(retryable: true)) { try await repair.value }
        await indexer.stop()
    }

    @Test("A failed read changes nothing; without Coin wiring repair does nothing")
    func repairFailures() async throws {
        let index = FakeSearchIndex(), source = FakeMessageIndexSource(), coin = FakeCoinLedgerSource()
        let (genesis, _) = try genesis()
        try await index.apply([.live([.coin(genesis)])])
        coin.fail(with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) {
            try await indexer(index, source, coin: coin).repairCoin(ledger: genesis.eventID, in: room)
        }
        try await indexer(index, source, coin: nil).repairCoin(ledger: genesis.eventID, in: room)
        #expect(index.operations.count == 1)
    }
}
