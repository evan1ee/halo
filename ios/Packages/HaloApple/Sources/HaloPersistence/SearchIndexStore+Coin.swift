import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// The Coin events of every ledger (`CoinIndexPort`).
extension SearchIndexStore {
    // MARK: Coin writes: the rules of `CoinProjection`, against the same cases in `SearchIndexCoinTests`.

    private static func coinRank(_ state: String, proven: Bool) -> Int { state == "redacted" ? 3 : (state == "content" ? (proven ? 2 : 1) : 0) }

    /// A decrypted row is never replaced by an undecryptable copy, nor a proven one by an unproven one; a redacted copy replaces any
    /// other. Rows without a ledger aren't kept.
    static func putCoin(_ event: CoinEvent, room: Int64, _ db: Database) throws {
        guard let ledger = event.ledgerID else { return }
        if let old = try Row.fetchOne(db, sql: "SELECT state, proven FROM coin_event WHERE room = ? AND event_id = ?", arguments: [room, event.eventID.rawValue]),
           coinRank(event.storedState, proven: event.isProven) < coinRank(old["state"], proven: old["proven"]) { return }
        try db.cachedStatement(sql: """
            INSERT OR REPLACE INTO coin_event (room, event_id, ledger_id, relates_to, type, sender, device, ts, state, content, proven)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """).execute(arguments: [
                room, event.eventID.rawValue, ledger.rawValue, event.relatesTo?.rawValue, event.type, event.sender.rawValue, event.senderDevice?.rawValue,
                event.timestamp, event.storedState, event.storedContent, event.isProven,
            ])
    }

    /// The row keeps sender, type and relation and loses its content; a redacted genesis is deleted, which removes the ledger.
    static func redactCoin(_ event: EventID, room: Int64, _ db: Database) throws {
        try db.execute(sql: "DELETE FROM coin_event WHERE room = ? AND event_id = ? AND relates_to IS NULL", arguments: [room, event.rawValue])
        try db.execute(sql: "UPDATE coin_event SET state = 'redacted', content = NULL WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
    }

    /// A ledger read from the server: rows it no longer relates (and doesn't list as missing) are redacted, unless it was truncated.
    static func replaceCoin(ledger: EventID, room: Int64, with read: CoinLedgerRead, _ db: Database) throws {
        if let genesis = read.genesis { try putCoin(genesis, room: room, db) }
        for event in read.events where event.relatesTo == ledger { try putCoin(event, room: room, db) }
        guard !read.truncated else { return }
        let listed = Set(read.events.map(\.eventID.rawValue)).union(read.missing.map(\.rawValue))
        let rows = try String.fetchAll(db, sql: "SELECT event_id FROM coin_event WHERE room = ? AND relates_to = ? AND state <> 'redacted'",
                                       arguments: [room, ledger.rawValue])
        for id in rows where !listed.contains(id) {
            try db.execute(sql: "UPDATE coin_event SET state = 'redacted', content = NULL WHERE room = ? AND event_id = ?", arguments: [room, id])
        }
    }

    /// The rule of `upgrade` for operations an older version held while the phone was locked, and the rooms to read again. An entry
    /// loses its interactive object and stays findable.
    static func withoutSuspects(_ operations: [SearchIndexOperation]) -> (kept: [SearchIndexOperation], rooms: Set<RoomID>) {
        var rooms: Set<RoomID> = []
        func isSuspect(_ event: CoinEvent) -> Bool {
            guard case .content = event.payload else { return false }
            rooms.insert(event.room)
            return true
        }
        func withoutCard(_ entry: SearchIndexEntry) -> SearchIndexEntry {
            guard entry.interactive != nil else { return entry }
            rooms.insert(entry.room)
            return entry.withoutInteractive()
        }
        let kept = operations.compactMap { operation -> SearchIndexOperation? in
            switch operation {
            case .live(let events):
                return .live(events.compactMap { event -> SearchLiveEvent? in
                    switch event {
                    case .coin(let coin): return isSuspect(coin) ? nil : event
                    case .message(let entry): return .message(withoutCard(entry))
                    case .step(let step):
                        rooms.insert(step.room)
                        return nil
                    case .edit, .undecryptable, .removed: return event
                    }
                })
            case .slice(var slice, let target):
                slice.coin.removeAll(where: isSuspect)
                slice.entries = slice.entries.map(withoutCard)
                rooms.formUnion(slice.steps.map(\.room))
                slice.steps = []
                return .slice(slice, target)
            case .coinLedger(_, _, let read):
                // Without some of its events the read would redact their rows, so it goes as a whole.
                return ([read.genesis].compactMap { $0 } + read.events).filter(isSuspect).isEmpty ? operation : nil
            case .check, .checked, .blocked, .removeRooms: return operation
            }
        }
        return (kept, rooms)
    }

    // MARK: Coin outbox of earlier versions

    /// Hands over the outbox that versions before `CoinOutboxStore` kept in this file, then deletes it here. `keep` runs again after
    /// an interruption, so it must accept the same entries twice.
    func handOverCoinOutbox(_ keep: @Sendable ([CoinOutboxEntry]) async throws -> Void) async throws(HaloError) {
        let pool = try await database()
        do {
            let entries: [CoinOutboxEntry]? = try await pool.read { db in
                guard try db.tableExists("coin_outbox") else { return nil }
                return try Row.fetchAll(db, sql: "SELECT room_id, ledger_id, seq, hash, type, content, sent_at FROM coin_outbox").compactMap { row in
                    guard let room = try? RoomID(row["room_id"]), let ledger = try? EventID(row["ledger_id"]), let type = CoinEventType(rawValue: row["type"]),
                          let outgoing = CoinOutgoing(type: type, contentJSON: Data((row["content"] as String).utf8)) else { return nil }
                    return CoinOutboxEntry(room: room, ledger: ledger, seq: row["seq"], hash: row["hash"], outgoing: outgoing, sentAt: row["sent_at"])
                }
            }
            guard let entries else { return }
            try await keep(entries)
            try await pool.write { try $0.execute(sql: "DROP TABLE IF EXISTS coin_outbox") }
        } catch { throw map(error) }
    }

    // MARK: Reading

    public func coinLedgers(in rooms: Set<RoomID>?) async throws(HaloError) -> [CoinIndexedLedger] {
        if let rooms, rooms.isEmpty { return [] }
        var sql = Self.coinColumns
        var values: [String] = []
        if let rooms {
            sql += " WHERE r.room_id IN (\(Array(repeating: "?", count: rooms.count).joined(separator: ", ")))"  // l10n:exempt: SQL
            values = rooms.map(\.rawValue)
        }
        return try await coinProjection(sql: sql, arguments: StatementArguments(values)).ledgers(in: rooms)
    }

    public func coinLedger(_ ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinIndexedLedger? {
        let sql = "\(Self.coinColumns) WHERE r.room_id = ? AND c.ledger_id = ?"  // l10n:exempt: SQL
        return try await coinProjection(sql: sql, arguments: [room.rawValue, ledger.rawValue]).ledgers(in: [room]).first { $0.ledgerID == ledger }
    }

    private static let coinColumns = """
        SELECT r.room_id, c.event_id, c.relates_to, c.type, c.sender, c.device, c.ts, c.state, c.content, c.proven
        FROM coin_event c JOIN room r ON r.id = c.room
        """

    /// The rows read into the projection value, which groups and orders them as the fake does.
    private func coinProjection(sql: String, arguments: StatementArguments) async throws(HaloError) -> CoinProjection {
        let pool = try await database()
        do {
            return try await pool.read { db in
                var projection = CoinProjection()
                for row in try Row.fetchAll(db, sql: sql, arguments: arguments) {
                    guard let room = try? RoomID(row["room_id"]), let id = try? EventID(row["event_id"]), let sender = try? UserID(row["sender"]) else { continue }
                    let relatesTo = (row["relates_to"] as String?).flatMap { try? EventID($0) }
                    let device = (row["device"] as String?).flatMap { try? DeviceID($0) }
                    projection.apply(CoinEvent(eventID: id, room: room, sender: sender, senderDevice: device, timestamp: row["ts"], type: row["type"],
                                               relatesTo: relatesTo, payload: CoinEvent.payload(state: row["state"], content: row["content"]),
                                               isProven: row["proven"]))
                }
                return projection
            }
        } catch { throw map(error) }
    }
}
