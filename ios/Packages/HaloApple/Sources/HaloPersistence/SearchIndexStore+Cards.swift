import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// Cards, lists and ledgers (`CardIndexPort`, `ListIndexPort`).
extension SearchIndexStore {
    // MARK: Writing

    /// The card row of an event: roots name their party, steps the root they belong to. The time is the event's own `origin_server_ts`,
    /// never clamped like the search ordering: card reduction sorts by it and every device must agree. A root that isn't a valid card isn't kept.
    static func upsert(_ step: SearchInteractiveStep, room: Int64, stamp: Int64, _ db: Database) throws {
        try settle(step.event, room: room, isProven: step.origin.counts, stamp: stamp, db)
        try upsertCard(event: step.event, sender: step.sender, timestamp: step.timestamp, step.envelope, origin: step.origin, room: room, db)
    }

    /// A row that counts is never replaced by a doubtful copy.
    static func upsertCard(event: EventID, sender: UserID, timestamp: Date, _ envelope: InteractiveEnvelope, origin: EventOrigin, room: Int64, _ db: Database) throws {
        let rootID: String, issuer: String?, recipient: String?
        if envelope.role == .root, envelope.kind != CardModule.kind {
            // Lists and ledgers belong to the chat, not to two parties: no issuer or recipient, so card queries never see them.
            guard ListModule.decodeRoot(envelope) != nil || LedgerModule.decodeRoot(envelope) != nil else { return }
            (rootID, issuer, recipient) = (event.rawValue, nil, nil)
        } else if envelope.role == .root {
            // A card to oneself is invalid: the reducer would show fallback text, so nothing is kept.
            guard let root = CardModule.decodeRoot(envelope), root.recipient != sender.rawValue else { return }
            (rootID, issuer, recipient) = (event.rawValue, sender.rawValue, root.recipient)
        } else {
            guard let related = envelope.relatesTo else { return }
            (rootID, issuer, recipient) = (related.rawValue, nil, nil)
        }
        try db.cachedStatement(sql: """
            INSERT INTO card_event (room, event_id, root_id, role, sender, ts, kind, version, op, op_id, data, issuer, recipient, origin)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (room, event_id) DO UPDATE SET
              root_id = excluded.root_id, role = excluded.role, sender = excluded.sender, ts = excluded.ts, kind = excluded.kind, version = excluded.version,
              op = excluded.op, op_id = excluded.op_id, data = excluded.data, issuer = excluded.issuer, recipient = excluded.recipient, origin = excluded.origin
            WHERE excluded.origin <> 'unproven' OR card_event.origin = 'unproven'
            """).execute(arguments: [
                room, event.rawValue, rootID, envelope.role.rawValue, sender.rawValue, milliseconds(timestamp), envelope.kind.rawValue,
                envelope.version, envelope.op, envelope.opID, envelope.data, issuer, recipient, origin.rawValue,
            ])
    }

    // MARK: Reading

    public func cards(involving user: UserID, in room: RoomID?, after cursor: CardIndexCursor?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        guard limit > 0 else { return [] }
        let pool = try await database()
        var filter = "WHERE c.role = 'root' AND (c.issuer = ?1 OR c.recipient = ?1)"
        var arguments: [(any DatabaseValueConvertible)?] = [user.rawValue]
        if let cursor {
            filter += " AND (c.ts, c.event_id) < (?2, ?3)"  // l10n:exempt: SQL
            arguments += [cursor.timestamp, cursor.event.rawValue]
        }
        if let room {
            arguments.append(room.rawValue)
            filter += " AND r.room_id = ?\(arguments.count)"  // l10n:exempt: SQL
        }
        arguments.append(limit)
        let sql = "\(Self.cardColumns) \(filter) ORDER BY c.ts DESC, c.event_id DESC LIMIT ?\(arguments.count)"  // l10n:exempt: SQL
        let values = StatementArguments(arguments)
        do {
            return try await pool.read { db in
                let roots = try Row.fetchAll(db, sql: sql, arguments: values).compactMap(Self.cardEvent)
                return try Self.assemble(roots, db)
            }
        } catch { throw map(error) }
    }

    public func listsAndLedgers(in room: RoomID?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        guard limit > 0 else { return [] }
        let pool = try await database()
        let only = room == nil ? "" : " AND r.room_id = ?"  // l10n:exempt: SQL
        let sql = "\(Self.cardColumns) WHERE c.role = 'root' AND c.kind IN (?, ?)\(only) ORDER BY c.ts DESC, c.event_id DESC LIMIT ?"  // l10n:exempt: SQL
        do {
            return try await pool.read { db in
                var arguments: StatementArguments = [ListModule.kind.rawValue, LedgerModule.kind.rawValue]
                if let room { arguments += [room.rawValue] }
                arguments += [limit]
                return try Self.assemble(try Row.fetchAll(db, sql: sql, arguments: arguments).compactMap(Self.cardEvent), db)
            }
        } catch { throw map(error) }
    }

    public func card(room: RoomID, root: EventID) async throws(HaloError) -> IndexedCardEvents? {
        let pool = try await database()
        let sql = "\(Self.cardColumns) WHERE c.role = 'root' AND r.room_id = ? AND c.event_id = ?"
        do {
            return try await pool.read { db in
                guard let row = try Row.fetchOne(db, sql: sql, arguments: [room.rawValue, root.rawValue]), let found = Self.cardEvent(row) else { return nil }
                return try Self.assemble([found], db).first
            }
        } catch { throw map(error) }
    }

    private static let cardColumns = """
        SELECT r.room_id, c.event_id, c.root_id, c.role, c.sender, c.ts, c.kind, c.version, c.op, c.op_id, c.data, c.origin
        FROM card_event c JOIN room r ON r.id = c.room
        """

    private typealias CardRow = (room: RoomID, root: EventID, event: InteractiveEvent)

    private static func cardEvent(_ row: Row) -> CardRow? {
        guard let room = try? RoomID(row["room_id"]), let eventID = try? EventID(row["event_id"]), let rootID = try? EventID(row["root_id"]),
              let sender = try? UserID(row["sender"]), let role = InteractiveRole(rawValue: row["role"])
        else { return nil }
        let data: Data = row["data"]
        let envelope = InteractiveEnvelope(
            role: role, kind: InteractiveKind(rawValue: row["kind"]), version: row["version"], op: row["op"], opID: row["op_id"], data: data,
            relatesTo: role == .root ? nil : rootID)
        return (room, rootID, InteractiveEvent(eventID: eventID, sender: sender, timestamp: row["ts"], envelope: envelope,
                                               origin: EventOrigin(rawValue: row["origin"]) ?? .unproven))
    }

    /// The operations of every root in one query per few hundred roots, matched on room and root ID.
    private static func assemble(_ roots: [CardRow], _ db: Database) throws -> [IndexedCardEvents] {
        var steps: [String: [InteractiveEvent]] = [:]
        for chunk in stride(from: 0, to: roots.count, by: 200).map({ Array(roots[$0..<min($0 + 200, roots.count)]) }) {
            let pairs = Array(repeating: "(?, ?)", count: chunk.count).joined(separator: ", ")
            let sql = "\(cardColumns) WHERE c.role <> 'root' AND (r.room_id, c.root_id) IN (VALUES \(pairs)) ORDER BY c.ts, c.event_id"
            let values = StatementArguments(chunk.flatMap { [$0.room.rawValue, $0.root.rawValue] })
            for row in try Row.fetchAll(db, sql: sql, arguments: values) {
                guard let step = cardEvent(row) else { continue }
                steps[step.room.rawValue + "\u{0}" + step.root.rawValue, default: []].append(step.event)
            }
        }
        return roots.map {
            IndexedCardEvents(room: $0.room, root: $0.event, operations: steps[$0.room.rawValue + "\u{0}" + $0.root.rawValue] ?? [])
        }
    }
}
