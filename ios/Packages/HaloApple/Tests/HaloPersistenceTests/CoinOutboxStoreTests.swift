import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloPersistence

@Suite("CoinOutboxStore")
struct CoinOutboxStoreTests {
    // swiftlint:disable force_try
    private let room = try! RoomID("!coin:x.org")
    private let otherRoom = try! RoomID("!other:x.org")
    private let alice = try! UserID("@alice:x.org")
    private let bob = try! UserID("@bob:x.org")
    private let ledger = try! EventID("$g")
    // swiftlint:enable force_try

    private final class Stage: Sendable {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-coin-outbox-\(UUID().uuidString)")
        let cipher: FieldCipher
        let database: HaloDatabase
        let isReadable = Mutex(true)

        init() throws {
            cipher = try FieldCipher(keyData: Data(repeating: 7, count: 32))
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            database = try HaloDatabase(path: directory.appendingPathComponent("halo.sqlite").path, observesSuspensionNotifications: false)
        }

        var indexFile: URL { directory.appendingPathComponent("index/search-index.sqlite") }
        func index() -> SearchIndexStore {
            SearchIndexStore(directory: directory.appendingPathComponent("index"), cipher: cipher, isReadable: { self.isReadable.withLock { $0 } })
        }
        func outbox(_ account: UserID, movingFrom index: SearchIndexStore? = nil) -> CoinOutboxStore {
            CoinOutboxStore(database: database, account: account, cipher: cipher, movingFrom: index)
        }
        deinit {
            try? database.pool.close()
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func entry(seq: Int64 = 1, sentAt: Int64 = 5) -> CoinOutboxEntry {
        let outgoing = CoinOutgoing.entry(CoinWire.Entry(seq: seq, prev: "abc", epoch: 0, operation: .mint(to: CoinAccount(alice), amount: 3)), ledger: ledger)
        return CoinOutboxEntry(room: room, ledger: ledger, seq: seq, hash: outgoing.hash(sender: alice, room: room, ledger: ledger), outgoing: outgoing, sentAt: sentAt)
    }

    /// An index file as the version before this store left it, with `entry` in its outbox.
    private func olderIndex(_ stage: Stage, holding entry: CoinOutboxEntry) async throws {
        let index = stage.index()
        _ = try await index.coinLedgers(in: nil)
        await index.suspend(rooms: [])
        let queue = try DatabaseQueue(path: stage.indexFile.path)
        try await queue.write { db in
            try db.execute(sql: """
                CREATE TABLE coin_outbox (
                  room_id TEXT NOT NULL, ledger_id TEXT NOT NULL, seq INTEGER NOT NULL, hash TEXT NOT NULL, type TEXT NOT NULL, content TEXT NOT NULL,
                  sent_at INTEGER NOT NULL,
                  PRIMARY KEY (room_id, ledger_id))
                """)
            try db.execute(sql: "INSERT INTO coin_outbox VALUES (?, ?, ?, ?, ?, ?, ?)",
                           arguments: [entry.room.rawValue, entry.ledger.rawValue, entry.seq, entry.hash, entry.outgoing.type.rawValue,
                                       String(decoding: entry.outgoing.contentJSON, as: UTF8.self), entry.sentAt])
            try db.execute(sql: "ALTER TABLE coin_event DROP COLUMN proven")
            try db.execute(sql: "ALTER TABLE card_event DROP COLUMN origin")
            try db.execute(sql: "PRAGMA user_version = 5")  // so the index upgrade runs first and must leave the table
        }
        try queue.close()
    }

    @Test("Keeps one entry per ledger with its exact content, across reopening")
    func roundTrip() async throws {
        let stage = try Stage()
        let store = stage.outbox(alice)
        #expect(try await store.outbox(ledger: ledger, in: room) == nil)
        try await store.record(entry())
        try await store.record(entry(sentAt: 9))
        #expect(try await stage.outbox(alice).outbox(ledger: ledger, in: room) == entry(sentAt: 9))
        #expect(try await store.outbox(ledger: ledger, in: otherRoom) == nil)
        try await store.removeOutbox(ledger: ledger, in: room)
        #expect(try await store.outbox(ledger: ledger, in: room) == nil)
    }

    @Test("Survives clearing the search index, a damaged one, and leaving the room")
    func outlivesTheIndex() async throws {
        let stage = try Stage()
        let index = stage.index()
        let store = stage.outbox(alice, movingFrom: index)
        try await store.record(entry())
        try await index.apply([.removeRooms([room])])
        #expect(try await store.outbox(ledger: ledger, in: room) == entry())
        try await index.clear()
        #expect(try await store.outbox(ledger: ledger, in: room) == entry())
        await index.suspend(rooms: [])
        try Data(repeating: 1, count: 8192).write(to: stage.indexFile)
        let reopened = stage.index()
        #expect(try await reopened.coinLedgers(in: nil).isEmpty)
        #expect(try await stage.outbox(alice, movingFrom: reopened).outbox(ledger: ledger, in: room) == entry())
    }

    @Test("Takes over an entry the search index held, once")
    func movesFromTheIndex() async throws {
        let stage = try Stage()
        try await olderIndex(stage, holding: entry())
        let index = stage.index()
        let store = stage.outbox(alice, movingFrom: index)
        async let first = store.outbox(ledger: ledger, in: room)
        async let second = store.outbox(ledger: ledger, in: room)
        #expect(try await first == entry())
        #expect(try await second == entry())
        try await store.removeOutbox(ledger: ledger, in: room)
        // The next start finds nothing left to move: an entry that landed doesn't come back.
        #expect(try await stage.outbox(alice, movingFrom: index).outbox(ledger: ledger, in: room) == nil)
    }

    @Test("A move that was interrupted doesn't replace what is here")
    func repeatedMove() async throws {
        let stage = try Stage()
        try await stage.outbox(alice).record(entry(sentAt: 9))
        try await olderIndex(stage, holding: entry(sentAt: 5))
        #expect(try await stage.outbox(alice, movingFrom: stage.index()).outbox(ledger: ledger, in: room) == entry(sentAt: 9))
    }

    @Test("Throws instead of answering that there is no entry while the index can't be opened, and tries again")
    func lockedPhone() async throws {
        let stage = try Stage()
        try await olderIndex(stage, holding: entry())
        stage.isReadable.withLock { $0 = false }
        let store = stage.outbox(alice, movingFrom: stage.index())
        await #expect(throws: HaloError.storage(.unavailable)) { try await store.outbox(ledger: ledger, in: room) }
        await #expect(throws: HaloError.storage(.unavailable)) { try await store.record(entry(seq: 2)) }
        stage.isReadable.withLock { $0 = true }
        #expect(try await store.outbox(ledger: ledger, in: room) == entry())
    }

    @Test("Throws for an entry it can't read, and without a database")
    func unreadable() async throws {
        let stage = try Stage()
        try await stage.outbox(alice).record(entry())
        let otherKey = CoinOutboxStore(database: stage.database, account: alice, cipher: try FieldCipher(keyData: Data(repeating: 8, count: 32)))
        await #expect(throws: HaloError.storage(.corrupted)) { try await otherKey.outbox(ledger: ledger, in: room) }
        await #expect(throws: HaloError.storage(.unavailable)) { try await CoinOutboxStore(database: nil, account: alice).outbox(ledger: ledger, in: room) }
    }

    @Test("Entries are scoped by account, encrypted at rest, and go with the account")
    func scopedAndEncrypted() async throws {
        let stage = try Stage()
        try await stage.outbox(alice).record(entry())
        try await stage.outbox(bob).record(entry())
        let contents = try await stage.database.pool.read { try String.fetchAll($0, sql: "SELECT content FROM coin_outbox") }
        #expect(contents.count == 2 && contents.allSatisfy { $0.hasPrefix(FieldCipher.versionPrefix) })
        try await stage.database.deleteAccount(alice)
        #expect(try await stage.outbox(alice).outbox(ledger: ledger, in: room) == nil)
        #expect(try await stage.outbox(bob).outbox(ledger: ledger, in: room) == entry())
    }
}
