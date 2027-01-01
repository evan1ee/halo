import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// What search and the indexer read: hits, the next work and the coverage.
extension SearchIndexStore {
    public func hits(match: String, spoken: [SpokenMatch], room: RoomID?, kinds: Set<SearchKind>, excluding: Set<UserID>, after cursor: SearchCursor?, limit: Int) async throws(HaloError) -> [SearchIndexHit] {
        let pool = try await database()
        // Deferred join: filter, sort and limit on row IDs first so `room`, `sender` and message bodies are read only for the `limit` winning rows.
        var source = "event_fts f JOIN event e ON e.id = f.rowid"  // l10n:exempt: SQL
        var filterSQL = "WHERE event_fts MATCH ?"
        var arguments: [(any DatabaseValueConvertible)?] = [match]
        if !spoken.isEmpty {
            let (found, values) = Self.spokenSQL(spoken)
            source = "event e"  // l10n:exempt: SQL
            filterSQL = "WHERE e.id IN (SELECT rowid FROM event_fts WHERE event_fts MATCH ? UNION \(found))"  // l10n:exempt: SQL
            arguments += values
        }
        if let room {
            filterSQL += " AND e.room = (SELECT id FROM room WHERE room_id = ?)"
            arguments.append(room.rawValue)
        }
        if kinds.count < SearchKind.allCases.count {
            filterSQL += " AND e.kind IN (\(kinds.map { String($0.rawValue) }.sorted().joined(separator: ",")))"  // l10n:exempt: SQL
        }
        if !excluding.isEmpty {
            filterSQL += " AND e.sender NOT IN (SELECT id FROM sender WHERE user_id IN (\(databaseQuestionMarks(count: excluding.count))))"
            for user in excluding { arguments.append(user.rawValue) }
        }
        if let cursor {
            filterSQL += " AND (e.ts, e.id) < (?, ?)"  // l10n:exempt: SQL
            arguments.append(cursor.timestamp)
            arguments.append(cursor.row)
        }
        arguments.append(limit)
        let statement = """
            WITH matched AS (
                SELECT e.id
                FROM \(source)
                \(filterSQL)
                ORDER BY e.ts DESC, e.id DESC
                LIMIT ?
            )
            SELECT e.id, r.room_id, s.user_id, s.name, e.event_id, e.thread_root, e.ts, e.kind, e.body, e.attachment, e.checked_at
            FROM matched m
            JOIN event e ON e.id = m.id
            JOIN room r ON r.id = e.room
            JOIN sender s ON s.id = e.sender
            ORDER BY e.ts DESC, e.id DESC
            """
        let values = StatementArguments(arguments)
        do {
            return try await pool.read { db in
                try Row.fetchAll(db, sql: statement, arguments: values).compactMap { row -> SearchIndexHit? in
                    guard let room = try? RoomID(row["room_id"]), let event = try? EventID(row["event_id"]), let sender = try? UserID(row["user_id"]) else { return nil }
                    let thread: String? = row["thread_root"]
                    let attachmentJSON: String? = row["attachment"]
                    return SearchIndexHit(
                        entry: SearchIndexEntry(
                            room: room, event: event, sender: sender, senderName: row["name"], threadRoot: thread.flatMap { try? EventID($0) }, timestamp: Self.date(row["ts"]),
                            content: SearchableContent(
                                kind: SearchKind(rawValue: row["kind"]) ?? .message,
                                body: row["body"],
                                attachment: Self.decodeAttachment(attachmentJSON))),
                        cursor: SearchCursor(timestamp: row["ts"], row: row["id"]), checkedAt: Self.date(row["checked_at"]))
                }
            }
        } catch { throw map(error) }
    }

    /// The rows of voice messages by what they say, one part for each set of words that is left for the index to answer.
    private static func spokenSQL(_ spoken: [SpokenMatch]) -> (sql: String, arguments: [(any DatabaseValueConvertible)?]) {
        var parts: [String] = [], arguments: [(any DatabaseValueConvertible)?] = []
        for (rest, messages) in Dictionary(grouping: spoken, by: \.rest) {
            let ids = (try? JSONEncoder().encode(messages.map { [$0.room.rawValue, $0.event.rawValue] })) ?? Data("[]".utf8)
            var part = """
                SELECT s.id FROM json_each(?) j
                JOIN room sr ON sr.room_id = json_extract(j.value, '$[0]')
                JOIN event s ON s.room = sr.id AND s.event_id = json_extract(j.value, '$[1]')
                """
            arguments.append(String(decoding: ids, as: UTF8.self))
            if let rest {
                part += " WHERE s.id IN (SELECT rowid FROM event_fts WHERE event_fts MATCH ?)"  // l10n:exempt: SQL
                arguments.append(rest)
            }
            parts.append(part)
        }
        return (parts.joined(separator: " UNION "), arguments)
    }

    public func nextWork(rooms: [RoomID], limit: Int) async throws(HaloError) -> [SearchHistoryWork] {
        let pool: DatabasePool
        do { pool = try await database() } catch {
            guard error == .storage(.unavailable), let holding else { throw error }
            return Array(holding.plan().prefix(limit))
        }
        let stamp = Self.milliseconds(now())
        do {
            return try await pool.read { db in
                let joined = Set(rooms)
                func works(_ sql: String, _ arguments: StatementArguments = [], _ make: (RoomID, EventID?) -> SearchHistoryWork?) throws -> [SearchHistoryWork] {
                    try Row.fetchAll(db, sql: sql, arguments: arguments).compactMap { row in
                        guard let room = try? RoomID(row["room_id"]), joined.contains(room) else { return nil }
                        let event: String? = row["event_id"]
                        return make(room, event.flatMap { try? EventID($0) })
                    }
                }
                var result = try works("SELECT r.room_id, NULL AS event_id FROM gap g JOIN room r ON r.id = g.room WHERE g.newer_event_id = '' LIMIT 100") { room, _ in .check(room) }
                result += try works("SELECT r.room_id, g.newer_event_id AS event_id FROM gap g JOIN room r ON r.id = g.room WHERE g.newer_event_id <> '' LIMIT 100") { room, event in
                    event.map { .gap(room, before: $0) }
                }
                // One per room: a slice around it usually answers for its neighbours too.
                result += try works(
                    "SELECT r.room_id, p.event_id, max(p.rowid) FROM pending p JOIN room r ON r.id = p.room WHERE p.state IN (0, 2) AND p.next_at <= ? GROUP BY p.room LIMIT 100",
                    [stamp]) { room, event in event.map { .retry(room, around: $0) } }
                if result.count >= limit { return Array(result.prefix(limit)) }
                let coverage = try Self.coverage(db)
                for room in rooms where result.count < limit {
                    switch coverage[room]?.state {
                    case nil: result.append(.start(room))
                    case .partial?: result.append(coverage[room]?.anchor.map { .history(room, before: $0) } ?? .start(room))
                    case .complete?, .blocked?: break
                    }
                }
                return result
            }
        } catch { throw map(error) }
    }

    public func known(_ events: [EventID], in room: RoomID) async throws(HaloError) -> Set<EventID> {
        guard !events.isEmpty else { return [] }
        let pool = try await database()
        do {
            return try await pool.read { db in
                guard let id = try Self.roomRow(room, create: false, db) else { return [] }
                return Set(try events.filter { try Self.isKnown($0, room: id, db) })
            }
        } catch { throw map(error) }
    }

    public func lacking(_ newest: [RoomID: Date]) async throws(HaloError) -> Set<RoomID> {
        guard !newest.isEmpty else { return [] }
        let pool = try await database()
        do {
            return try await pool.read { db in
                // A room never read starts at its newest event anyway.
                let statement = try db.cachedStatement(sql: """
                    SELECT EXISTS (SELECT 1 FROM coverage c JOIN room r ON r.id = c.room WHERE r.room_id = ?1)
                      AND NOT EXISTS (SELECT 1 FROM event e JOIN room r ON r.id = e.room WHERE r.room_id = ?1 AND e.ts = ?2)
                    """)
                return Set(try newest.filter { try Bool.fetchOne(statement, arguments: [$0.key.rawValue, Self.milliseconds($0.value)]) ?? false }.keys)
            }
        } catch { throw map(error) }
    }

    public func coverage() async throws(HaloError) -> [RoomID: RoomSearchCoverage] {
        let pool = try await database()
        do { return try await pool.read { try Self.coverage($0) } } catch { throw map(error) }
    }

    private static func coverage(_ db: Database) throws -> [RoomID: RoomSearchCoverage] {
        var result: [RoomID: RoomSearchCoverage] = [:]
        for row in try Row.fetchAll(db, sql: "SELECT r.room_id, c.state, c.anchor, c.oldest FROM coverage c JOIN room r ON r.id = c.room") {
            guard let room = try? RoomID(row["room_id"]) else { continue }
            let anchor: String? = row["anchor"], oldest: Int64? = row["oldest"]
            result[room] = RoomSearchCoverage(
                room: room, state: RoomSearchState(rawValue: row["state"]) ?? .partial, anchor: anchor.flatMap { try? EventID($0) }, oldest: oldest.map(date))
        }
        return result
    }

    public func statistics() async throws(HaloError) -> SearchIndexStatistics {
        let pool = try await database()
        do {
            var result = try await pool.read { db in
                SearchIndexStatistics(
                    messages: try Int.fetchOne(db, sql: "SELECT count(*) FROM event") ?? 0,
                    undecryptable: try Int.fetchOne(db, sql: "SELECT count(*) FROM pending WHERE state = 0") ?? 0)
            }
            for suffix in ["", "-wal"] {
                result.bytes += ((try? FileManager.default.attributesOfItem(atPath: path + suffix))?[.size] as? NSNumber)?.int64Value ?? 0
            }
            return result
        } catch { throw map(error) }
    }

    public func indexedRooms() async throws(HaloError) -> Set<RoomID> {
        let pool = try await database()
        do { return try await pool.read { Set(try String.fetchAll($0, sql: "SELECT room_id FROM room").compactMap { try? RoomID($0) }) } } catch { throw map(error) }
    }
}
