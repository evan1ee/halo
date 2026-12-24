import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

/// The `coin_event` table of `SearchIndexStore` (docs/coin/CLIENT.md §5): the same rules as `CoinProjectionTests`, in SQL.
@Suite("SearchIndexStore Coin (M27-3)")
struct SearchIndexCoinTests {
    // swiftlint:disable force_try
    let room = try! RoomID("!coin:x.org")
    let otherRoom = try! RoomID("!other:x.org")
    let alice = try! UserID("@alice:x.org")
    let device = try! DeviceID("ALICEDEV")
    let ledger = try! EventID("$g")
    // swiftlint:enable force_try

    private final class Stage: Sendable {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-coin-\(UUID().uuidString)")
        let cipher: FieldCipher
        init() throws { cipher = try FieldCipher(keyData: Data(repeating: 7, count: 32)) }
        func store() -> SearchIndexStore { SearchIndexStore(directory: directory, cipher: cipher) }
        deinit { try? FileManager.default.removeItem(at: directory) }
    }

    /// A genesis and two mints of 10 and 5 to Alice, built as writers build them.
    func ledgerEvents() throws -> (genesis: CoinEvent, events: [CoinEvent]) {
        let out = CoinOutgoing.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil,
                                                        coordinator: CoinCoordinator(user: alice, device: device)))
        let genesis = try #require(CoinEvent.decoded(eventID: ledger, room: room, sender: alice, senderDevice: device, timestamp: 1,
                                                     type: out.type.rawValue, contentJSON: out.contentJSON))
        var prev = out.hash(sender: alice, room: room, ledger: nil), events: [CoinEvent] = []
        for (seq, amount) in [(Int64(1), Int64(10)), (2, 5)] {
            let entry = CoinOutgoing.entry(CoinWire.Entry(seq: seq, prev: prev, epoch: 0, operation: .mint(to: CoinAccount(alice), amount: amount)),
                                           ledger: ledger)
            events.append(try #require(CoinEvent.decoded(eventID: try EventID("$m\(seq)"), room: room, sender: alice, senderDevice: device,
                                                         timestamp: seq + 1, type: entry.type.rawValue, contentJSON: entry.contentJSON)))
            prev = entry.hash(sender: alice, room: room, ledger: ledger)
        }
        return (genesis, events)
    }

    func copy(_ event: CoinEvent, _ payload: CoinEvent.Payload) -> CoinEvent {
        CoinEvent(eventID: event.eventID, room: event.room, sender: event.sender, senderDevice: payload == .undecryptable ? nil : event.senderDevice,
                  timestamp: event.timestamp, type: payload == .undecryptable ? nil : event.type, relatesTo: event.relatesTo, payload: payload)
    }

    func live(_ events: [CoinEvent]) -> [SearchIndexOperation] { [.live(events.map { .coin($0) })] }

    @Test("Lane events build ledgers; a decrypted row is never replaced by an undecryptable copy; redacted wins; rows survive reopening")
    func applyPrecedence() async throws {
        let stage = try Stage()
        let store = stage.store()
        let (genesis, events) = try ledgerEvents()
        try await store.apply(live([genesis, events[0]]))
        try await store.apply([.slice(SearchHistorySlice(reachedStart: true, coin: [events[1]]), .history(room))])
        try await store.apply(live([copy(events[0], .undecryptable)]))
        let read = try #require(try await store.coinLedgers(in: nil).first)
        #expect(read.genesis == genesis)
        #expect(read.events == events)
        #expect(read.reduced()?.balance(of: CoinAccount(alice)) == 15)
        try await store.apply(live([copy(events[1], .redacted), events[1]]))  // a stale decrypted copy after the redaction
        #expect(try await store.coinLedger(ledger, in: room)?.events.last?.payload == .redacted)
        let orphan = CoinEvent(eventID: try EventID("$x"), room: room, sender: alice, senderDevice: nil, timestamp: 0, type: nil, relatesTo: nil,
                               payload: .undecryptable)
        try await store.apply(live([orphan]))
        #expect(try await store.coinLedger(try EventID("$x"), in: room) == nil)
        #expect(try await stage.store().coinLedgers(in: [room]).count == 1)
        #expect(try await store.coinLedgers(in: [otherRoom]).isEmpty)
        #expect(try await store.coinLedgers(in: []).isEmpty)
    }

    @Test("A redaction or a recheck that finds the event gone keeps the row without content; a redacted genesis removes the ledger")
    func redaction() async throws {
        let stage = try Stage()
        let store = stage.store()
        let (genesis, events) = try ledgerEvents()
        try await store.apply(live([genesis] + events))
        try await store.apply([.live([.removed(room, events[0].eventID)])])
        #expect(try await store.coinLedger(ledger, in: room)?.reduced()?.status == .degraded)
        try await store.record([(room: room, event: events[1].eventID, result: .gone)])
        #expect(try await store.coinLedger(ledger, in: room)?.events.map(\.payload) == [.redacted, .redacted])
        try await store.apply([.live([.removed(room, ledger)])])
        #expect(try await store.coinLedgers(in: nil).isEmpty)
    }

    @Test("A server read replaces the ledger: unlisted rows are redacted, missing ones kept, a truncated read removes nothing")
    func replace() async throws {
        let stage = try Stage()
        let store = stage.store()
        let (genesis, events) = try ledgerEvents()
        try await store.apply(live([genesis] + events))
        var read = CoinLedgerRead(genesis: genesis, events: [events[0]], truncated: true)
        try await store.apply([.coinLedger(room, ledger: ledger, read)])
        #expect(try await store.coinLedger(ledger, in: room)?.events.last?.payload != .redacted)
        read.truncated = false
        read.missing = [events[1].eventID]
        try await store.apply([.coinLedger(room, ledger: ledger, read)])
        #expect(try await store.coinLedger(ledger, in: room)?.events.last?.payload != .redacted)
        try await store.apply([.coinLedger(room, ledger: ledger, CoinLedgerRead(genesis: genesis, events: [events[0]]))])
        #expect(try await store.coinLedger(ledger, in: room)?.events.last?.payload == .redacted)

        let fresh = try Stage().store()
        try await fresh.apply([.coinLedger(room, ledger: ledger, CoinLedgerRead(genesis: genesis, events: events))])
        #expect(try await fresh.coinLedger(ledger, in: room)?.reduced()?.status == .complete)
        try await fresh.apply([.removeRooms([room])])
        #expect(try await fresh.coinLedgers(in: nil).isEmpty)
    }

    /// The same content as a cleartext event was stored: readable, with no device.
    func forged(_ event: CoinEvent, _ id: String) throws -> CoinEvent {
        CoinEvent(eventID: try EventID(id), room: event.room, sender: event.sender, senderDevice: nil, timestamp: event.timestamp,
                  type: event.type, relatesTo: event.relatesTo, payload: event.payload)
    }

    @Test("Upgrading from schema 5 drops readable rows without a device and reads their rooms again; everything else stays")
    func upgrade() async throws {
        let stage = try Stage()
        var store = stage.store()
        let (genesis, events) = try ledgerEvents()
        let other = CoinEvent(eventID: try EventID("$o"), room: otherRoom, sender: alice, senderDevice: device, timestamp: 1,
                              type: genesis.type, relatesTo: nil, payload: genesis.payload)
        let locked = CoinEvent(eventID: try EventID("$u"), room: room, sender: alice, senderDevice: nil, timestamp: 9, type: nil,
                               relatesTo: ledger, payload: .undecryptable)
        try await store.apply([.slice(SearchHistorySlice(reachedStart: true, coin: [genesis] + events), .history(room)),
                               .slice(SearchHistorySlice(reachedStart: true, coin: [other]), .history(otherRoom))])
        let deleted = CoinEvent(eventID: events[1].eventID, room: room, sender: alice, senderDevice: nil, timestamp: 3, type: events[1].type,
                                relatesTo: ledger, payload: .redacted)
        try await store.apply(live([try forged(events[0], "$forged"), try forged(genesis, "$g2"), locked, deleted]))
        let outgoing = CoinOutgoing.entry(CoinWire.Entry(seq: 3, prev: "abc", epoch: 0, operation: .mint(to: CoinAccount(alice), amount: 3)), ledger: ledger)
        let queued = CoinOutboxEntry(room: room, ledger: ledger, seq: 3, hash: "h", outgoing: outgoing, sentAt: 5)
        try await store.record(queued)
        await store.suspend(rooms: [])
        do {
            let queue = try DatabaseQueue(path: stage.directory.appendingPathComponent("search-index.sqlite").path)
            try await queue.write { try $0.execute(sql: "PRAGMA user_version = 5") }
            try queue.close()
        }

        store = stage.store()
        #expect(try await store.coinLedgers(in: [room]).map(\.ledgerID) == [ledger])
        let rows = try #require(try await store.coinLedger(ledger, in: room))
        #expect(rows.genesis == genesis)
        #expect(Set(rows.events) == [events[0], deleted, locked])
        #expect(try await store.coinLedger(other.eventID, in: otherRoom) != nil)
        #expect(try await store.outbox(ledger: ledger, in: room) == queued)
        #expect(try await store.nextWork(rooms: [room, otherRoom], limit: 5) == [.start(room)])
        await store.suspend(rooms: [])
        // An encrypted event without a known device is kept from now on.
        store = stage.store()
        try await store.apply(live([try forged(genesis, "$g2")]))
        await store.suspend(rooms: [])
        #expect(try await stage.store().coinLedgers(in: [room]).count == 2)
    }

    @Test("What an older version held while the phone was locked is checked the same way before it is applied")
    func heldByOlderVersion() async throws {
        let stage = try Stage()
        let (genesis, events) = try ledgerEvents()
        let bad = try forged(events[0], "$forged")
        let holding = SearchHoldingFile(directory: stage.directory, cipher: stage.cipher)
        try holding.append([.slice(SearchHistorySlice(reachedStart: true, coin: [genesis, bad]), .history(room)), .live([.coin(events[0]), .coin(bad)]),
                            .coinLedger(room, ledger: ledger, CoinLedgerRead(genesis: genesis, events: [bad]))])
        // Before schema 6 the file had this name.
        try FileManager.default.moveItem(at: stage.directory.appendingPathComponent("search-holding-6"),
                                         to: stage.directory.appendingPathComponent("search-holding"))
        let store = stage.store()
        #expect(try await store.coinLedger(ledger, in: room)?.events == [events[0]])
        #expect(try await store.nextWork(rooms: [room], limit: 5) == [.start(room)])
        #expect(holding.takeUnchecked().isEmpty)
        // This version only holds events that were encrypted, so theirs are applied as they are.
        await store.suspend(rooms: [])
        try holding.append([.live([.coin(bad)])])
        #expect(try await stage.store().coinLedger(ledger, in: room)?.events.contains(bad) == true)
    }

    @Test("The outbox keeps one entry per ledger with its exact content, across reopening")
    func outbox() async throws {
        let stage = try Stage()
        let store = stage.store()
        let (genesis, _) = try ledgerEvents()
        #expect(try await store.outbox(ledger: ledger, in: room) == nil)
        let outgoing = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: "abc", epoch: 0, operation: .mint(to: CoinAccount(alice), amount: 3)), ledger: ledger)
        var entry = CoinOutboxEntry(room: room, ledger: ledger, seq: 1, hash: outgoing.hash(sender: alice, room: room, ledger: ledger), outgoing: outgoing, sentAt: 5)
        try await store.record(entry)
        entry.sentAt = 9
        try await store.record(entry)
        #expect(try await stage.store().outbox(ledger: ledger, in: room) == entry)
        #expect(try await store.outbox(ledger: genesis.eventID, in: otherRoom) == nil)
        try await store.removeOutbox(ledger: ledger, in: room)
        #expect(try await store.outbox(ledger: ledger, in: room) == nil)
    }
}
