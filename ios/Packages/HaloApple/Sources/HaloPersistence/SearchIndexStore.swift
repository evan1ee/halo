import Dispatch
import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Synchronization

/// `LocalSearchIndexPort` over `search-index.sqlite`: one file per account in the app's private folder, with
/// `complete` protection and no backup. It is derived data: a damaged file or one of another version is deleted and filled again.
/// While the phone is locked the file can't be opened; writes then go, encrypted, to the holding file and move over at the next opening.
///
/// Rationale (ADR-0024): Halo maintains its own FTS5 index instead of enabling `matrix-rust-sdk`'s built-in Tantivy index
/// because 1,000-room benchmarks measured `42.1 s` first sync with the SDK index vs `11.8 s` without it, and the SDK's
/// `runSearchBackfill` cannot be throttled independently of sync. Do not switch back without re-measuring at scale.
public final class SearchIndexStore: AccountSearchIndexPort, CardIndexPort, ListIndexPort, CoinIndexPort {
    /// Any other version is deleted, except 5 to 7 (`upgrade`).
    static let schemaVersion = 8

    private struct State {
        var pool: DatabasePool?
        /// The phone is locked (or the app said so).
        var suspended = false
    }

    private let directory: URL
    let holding: SearchHoldingFile?
    private let isReadable: @Sendable () -> Bool
    let now: @Sendable () -> Date
    private let state = Mutex(State())

    /// - Parameters:
    ///   - directory: the account's own folder; created when needed.
    ///   - cipher: encrypts the holding file; without one, nothing is kept while the index can't be opened.
    ///   - isReadable: whether protected files can be opened now.
    public init(directory: URL, cipher: FieldCipher?, isReadable: @escaping @Sendable () -> Bool = { true }, now: @escaping @Sendable () -> Date = { Date() }) {
        self.directory = directory
        self.isReadable = isReadable
        self.now = now
        holding = cipher.map { SearchHoldingFile(directory: directory, cipher: $0) }
    }

    var path: String { directory.appendingPathComponent("search-index.sqlite").path }

    // MARK: Opening and locking

    /// The phone is about to lock: nothing may touch the file until `resume`. Keeps what is to be read next for a processing task.
    public func suspend(rooms: [RoomID]) async {
        if let holding, let work = try? await nextWork(rooms: rooms, limit: SearchHoldingFile.plannedWork) { holding.save(plan: work) }  // best-effort: the index repairs itself: the next pass redoes what is missing
        let pool = state.withLock { state in
            state.suspended = true
            defer { state.pool = nil }
            return state.pool
        }
        pool?.interrupt()
        try? pool?.close()
    }

    /// The phone was unlocked: opens the file and applies what was held meanwhile.
    public func resume() async {
        state.withLock { $0.suspended = false }
        _ = try? await database()  // best-effort: the index repairs itself: the next pass redoes what is missing
    }

    /// Deletes the index and the holding file of every account (sign-out, revocation).
    public static func removeAll(in parent: URL) { try? FileManager.default.removeItem(at: parent) }

    /// Closes the file and deletes this account's folder.
    public func destroy() {
        let pool = state.withLock { state in
            state.suspended = true
            defer { state.pool = nil }
            return state.pool
        }
        pool?.interrupt()
        try? pool?.close()
        try? FileManager.default.removeItem(at: directory)
    }

    func database() async throws(HaloError) -> DatabasePool {
        let opened: (pool: DatabasePool, isNew: Bool) = try state.withLock { state throws(HaloError) in
            if let pool = state.pool { return (pool, false) }
            guard !state.suspended, isReadable() else { throw .storage(.unavailable) }
            let pool = try open()
            state.pool = pool
            return (pool, true)
        }
        if opened.isNew, let holding {
            var suspects: Set<RoomID> = []
            for operations in holding.takeUnchecked() {
                let (kept, rooms) = Self.withoutSuspects(operations)
                suspects.formUnion(rooms)
                try await write(kept, to: opened.pool)
            }
            try await readAgain(suspects, in: opened.pool)
            for operations in holding.take() { try await write(operations, to: opened.pool) }
            holding.clear()
        }
        return opened.pool
    }

    private func open() throws(HaloError) -> DatabasePool {
        do {
            try prepareDirectory()
            do { return try openFile() } catch where Self.isDamaged(error) {
                // Derived data: never migrated, never repaired.
                removeFiles()
                return try openFile()
            }
        } catch let error as HaloError { throw error } catch { throw .storage(.unavailable) }
    }

    /// Only what the file itself says: one that iOS doesn't let us open now (locked phone, no space) is kept.
    private static func isDamaged(_ error: any Error) -> Bool {
        if error is OtherVersion { return true }
        guard let error = error as? DatabaseError else { return false }
        return [.SQLITE_CORRUPT, .SQLITE_NOTADB].contains(error.resultCode.primaryResultCode)
    }

    private struct OtherVersion: Error {}

    private func openFile() throws -> DatabasePool {
        var configuration = Configuration()
        configuration.label = "search-index"
        // Interactive search queries run on `.userInitiated` reader connections while background indexing writes stay on `.utility`.
        configuration.qos = .userInitiated
        configuration.writeTargetQueue = DispatchQueue(label: "one.mbm.halo.search-index.write", qos: .utility)
        configuration.busyMode = .timeout(5)
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA synchronous = NORMAL")
            // Deleted messages leave no text behind in free pages.
            try db.execute(sql: "PRAGMA secure_delete = ON")
        }
        let pool = try DatabasePool(path: path, configuration: configuration)
        let version = try pool.read { try Int.fetchOne($0, sql: "PRAGMA user_version") ?? 0 }
        if version == 0 {
            try pool.write { try Self.createSchema($0) }
        } else if (5..<Self.schemaVersion).contains(version) {
            try pool.write { try Self.upgrade($0, from: version) }
        } else if version != Self.schemaVersion {
            try pool.close()
            throw OtherVersion()
        }
        protectFiles()
        return pool
    }

    /// Before schema 7 a Coin row didn't say whether its sender was proven, and schema 5 also kept cleartext ones; before schema 8 a
    /// card row didn't. So every readable one of them goes, and its room is read again, which asks the SDK. The rest stays: a
    /// redacted Coin row is all that remembers a deleted entry, and a `coin_outbox` table still waits for `CoinOutboxStore` to take it
    /// over (`handOverCoinOutbox`).
    private static func upgrade(_ db: Database, from version: Int) throws {
        if version < 7 {
            try forget("coin_event", where: "state = 'content'", db)  // l10n:exempt: SQL
            try db.execute(sql: "ALTER TABLE coin_event ADD COLUMN proven INTEGER NOT NULL DEFAULT 0")
        }
        try forget("card_event", where: "TRUE", db)
        try db.execute(sql: "ALTER TABLE card_event ADD COLUMN origin TEXT NOT NULL DEFAULT 'unproven'")
        try db.execute(sql: "PRAGMA user_version = \(schemaVersion)")
    }

    /// Deletes these rows and forgets how far their rooms were read, so the history lane reads them again.
    private static func forget(_ table: String, where condition: String, _ db: Database) throws {
        for position in ["coverage", "gap"] { try db.execute(sql: "DELETE FROM \(position) WHERE room IN (SELECT room FROM \(table) WHERE \(condition))") }
        try db.execute(sql: "DELETE FROM \(table) WHERE \(condition)")
    }

    /// Forgets how far these rooms were read, so the history lane starts again; what the index has of them stays.
    private func readAgain(_ rooms: Set<RoomID>, in pool: DatabasePool) async throws(HaloError) {
        guard !rooms.isEmpty else { return }
        do {
            try await pool.write { db in
                for room in rooms {
                    guard let id = try Self.roomRow(room, create: false, db) else { continue }
                    for table in ["coverage", "gap"] { try db.execute(sql: "DELETE FROM \(table) WHERE room = ?", arguments: [id]) }
                }
            }
        } catch { throw map(error) }
    }

    private static func createSchema(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE room (id INTEGER PRIMARY KEY, room_id TEXT NOT NULL UNIQUE);
            CREATE TABLE sender (id INTEGER PRIMARY KEY, user_id TEXT NOT NULL UNIQUE, name TEXT);
            CREATE TABLE event (
              id INTEGER PRIMARY KEY, room INTEGER NOT NULL, sender INTEGER NOT NULL, event_id TEXT NOT NULL, thread_root TEXT,
              ts INTEGER NOT NULL, kind INTEGER NOT NULL, body TEXT NOT NULL, attachment TEXT, searchable TEXT NOT NULL, checked_at INTEGER NOT NULL,
              UNIQUE (room, event_id));
            CREATE INDEX event_room ON event(room, ts DESC);
            CREATE INDEX event_kind ON event(kind, ts DESC);
            CREATE INDEX event_time ON event(ts DESC);
            CREATE TABLE coverage (room INTEGER PRIMARY KEY, state INTEGER NOT NULL, anchor TEXT, oldest INTEGER, updated_at INTEGER NOT NULL);
            -- newer_event_id '' asks for a comparison with the server first.
            CREATE TABLE gap (room INTEGER NOT NULL, newer_event_id TEXT NOT NULL, PRIMARY KEY (room, newer_event_id));
            -- Events to come back to: 0 no key yet, 1 nothing to search in them, 2 a card event whose sender isn't proven yet.
            CREATE TABLE pending (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, state INTEGER NOT NULL, attempts INTEGER NOT NULL DEFAULT 0, next_at INTEGER NOT NULL DEFAULT 0,
              PRIMARY KEY (room, event_id));
            CREATE INDEX pending_due ON pending(state, next_at);
            -- Card events (ADR-0030), written by the search lanes and deleted with the message: the cross-room card collection reads them.
            -- `origin` is `EventOrigin` as the SDK said it when the event was read.
            CREATE TABLE card_event (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, root_id TEXT NOT NULL, role TEXT NOT NULL, sender TEXT NOT NULL, ts INTEGER NOT NULL,
              kind TEXT NOT NULL, version INTEGER NOT NULL, op TEXT, op_id TEXT, data BLOB NOT NULL, issuer TEXT, recipient TEXT,
              origin TEXT NOT NULL DEFAULT 'unproven',
              PRIMARY KEY (room, event_id));
            CREATE INDEX card_event_root ON card_event(room, root_id);
            CREATE INDEX card_event_recipient ON card_event(recipient, ts DESC, event_id DESC) WHERE role = 'root';
            CREATE INDEX card_event_issuer ON card_event(issuer, ts DESC, event_id DESC) WHERE role = 'root';
            -- Coin events: the rows a ledger is reduced from, never a balance. `ledger_id` is the relation, or the
            -- event itself for a genesis; `state` is content, redacted or undecryptable; `content` the canonical JSON text;
            -- `proven` whether the SDK vouched for the sending device.
            CREATE TABLE coin_event (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, ledger_id TEXT NOT NULL, relates_to TEXT, type TEXT, sender TEXT NOT NULL, device TEXT,
              ts INTEGER NOT NULL, state TEXT NOT NULL, content TEXT, proven INTEGER NOT NULL DEFAULT 0,
              PRIMARY KEY (room, event_id));
            CREATE INDEX coin_event_ledger ON coin_event(room, ledger_id);
            """)
        // The tokeniser of HaloDomain has already folded the text; marks stay part of their word. Own triggers instead of GRDB's: taking a
        // row out of the full-text index costs 3 ms (secure-delete), so it only happens when the words change.
        try db.execute(sql: """
            CREATE VIRTUAL TABLE event_fts USING fts5(
              searchable, content='event', content_rowid='id', prefix='1 2 3', tokenize="unicode61 remove_diacritics 0 categories 'L* N* M* Co'");
            INSERT INTO event_fts(event_fts, rank) VALUES ('secure-delete', 1);
            CREATE TRIGGER event_added AFTER INSERT ON event BEGIN
              INSERT INTO event_fts(rowid, searchable) VALUES (new.id, new.searchable);
            END;
            CREATE TRIGGER event_removed AFTER DELETE ON event BEGIN
              INSERT INTO event_fts(event_fts, rowid, searchable) VALUES ('delete', old.id, old.searchable);
            END;
            CREATE TRIGGER event_changed AFTER UPDATE OF searchable ON event WHEN old.searchable <> new.searchable BEGIN
              INSERT INTO event_fts(event_fts, rowid, searchable) VALUES ('delete', old.id, old.searchable);
              INSERT INTO event_fts(rowid, searchable) VALUES (new.id, new.searchable);
            END;
            """)
        try db.execute(sql: "PRAGMA user_version = \(schemaVersion)")
    }

    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    /// `complete`: unreadable while the phone is locked.
    private func protectFiles() {
        for suffix in ["", "-wal", "-shm"] where FileManager.default.fileExists(atPath: path + suffix) {
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: path + suffix)
        }
    }

    private func removeFiles() {
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
    }

    /// Deletes the file after SQLite said it is damaged; the next call starts an empty one.
    private func discard() {
        let pool = state.withLock { state in
            defer { state.pool = nil }
            return state.pool
        }
        try? pool?.close()
        removeFiles()
    }

    func map(_ error: any Error) -> HaloError {
        switch error {
        case let error as HaloError: return error
        case is CancellationError: return .cancelled
        case let error as DatabaseError:
            switch error.resultCode.primaryResultCode {
            case .SQLITE_CORRUPT, .SQLITE_NOTADB:
                discard()
                return .storage(.corrupted)
            case .SQLITE_INTERRUPT, .SQLITE_ABORT: return .cancelled
            case .SQLITE_FULL: return .storage(.unavailable)
            default: return .storage(.unavailable)
            }
        default: return .storage(.unavailable)
        }
    }

    // MARK: Writing

    public func apply(_ operations: [SearchIndexOperation]) async throws(HaloError) {
        let pool: DatabasePool
        do { pool = try await database() } catch {
            guard error == .storage(.unavailable), let holding else { throw error }
            try holding.append(operations)
            return
        }
        try await write(operations, to: pool)
    }

    private func write(_ operations: [SearchIndexOperation], to pool: DatabasePool) async throws(HaloError) {
        let stamp = Self.milliseconds(now())
        do {
            var rest = operations[...]
            while let first = rest.first {
                if case .removeRooms(let rooms) = first {
                    rest = rest.dropFirst()
                    for room in rooms { try await remove(room, from: pool) }
                    continue
                }
                let part = rest.prefix { if case .removeRooms = $0 { false } else { true } }
                rest = rest.dropFirst(part.count)
                try await pool.write { db in
                    for operation in part { try Self.apply(operation, stamp: stamp, db) }
                }
            }
        } catch { throw map(error) }
    }

    /// In small steps, so other writes aren't held up: a large room takes a while. Interrupted, it is taken up again at the next start.
    private func remove(_ room: RoomID, from pool: DatabasePool) async throws {
        while true {
            let left = try await pool.write { db -> Bool in
                guard let id = try Self.roomRow(room, create: false, db) else { return false }
                try db.execute(sql: "DELETE FROM event WHERE id IN (SELECT id FROM event WHERE room = ? LIMIT 100)", arguments: [id])
                if db.changesCount > 0 { return true }
                for table in ["coverage", "gap", "pending", "card_event", "coin_event"] { try db.execute(sql: "DELETE FROM \(table) WHERE room = ?", arguments: [id]) }
                try db.execute(sql: "DELETE FROM room WHERE id = ?", arguments: [id])
                return false
            }
            if !left { return }
        }
    }

    private static func apply(_ operation: SearchIndexOperation, stamp: Int64, _ db: Database) throws {
        switch operation {
        case .live(let events):
            for event in events { try apply(event, stamp: stamp, db) }
        case .slice(let slice, let target):
            try apply(slice, target: target, stamp: stamp, db)
        case .check(let rooms):
            for room in rooms {
                // Never read: starts at its newest event anyway.
                guard let id = try roomRow(room, create: false, db), try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM coverage WHERE room = ?)", arguments: [id]) ?? false else { continue }
                try db.execute(sql: "INSERT OR IGNORE INTO gap (room, newer_event_id) VALUES (?, '')", arguments: [id])
            }
        case .checked(let room, let gapFrom):
            guard let id = try roomRow(room, create: false, db) else { return }
            try db.execute(sql: "DELETE FROM gap WHERE room = ? AND newer_event_id = ''", arguments: [id])
            if let gapFrom { try db.execute(sql: "INSERT OR IGNORE INTO gap (room, newer_event_id) VALUES (?, ?)", arguments: [id, gapFrom.rawValue]) }
        case .blocked(let room):
            let id = try roomRow(room, db)
            try db.execute(sql: "DELETE FROM gap WHERE room = ?", arguments: [id])
            try db.execute(
                sql: "INSERT INTO coverage (room, state, updated_at) VALUES (?, ?, ?) ON CONFLICT (room) DO UPDATE SET state = excluded.state, updated_at = excluded.updated_at",
                arguments: [id, RoomSearchState.blocked.rawValue, stamp])
        case .removeRooms: break  // `remove`
        case .coinLedger(let room, let ledger, let read):
            try replaceCoin(ledger: ledger, room: try roomRow(room, db), with: read, db)
        }
    }

    private static func apply(_ event: SearchLiveEvent, stamp: Int64, _ db: Database) throws {
        switch event {
        case .message(let entry): try upsert(entry, stamp: stamp, db)
        case .edit(let room, let target, let sender, let content):
            guard let id = try roomRow(room, create: false, db) else { return }
            try db.execute(
                sql: """
                    UPDATE event SET body = ?, kind = ?, attachment = ?, checked_at = ?, searchable = ? || ' ' || coalesce((SELECT name FROM sender WHERE id = event.sender), '')
                    WHERE room = ? AND event_id = ? AND sender = (SELECT id FROM sender WHERE user_id = ?)
                    """,
                arguments: [content.body, content.kind.rawValue, encodeAttachment(content.attachment), stamp, SearchTokeniser.indexText([content.body] + content.extra), id, target.rawValue, sender.rawValue])
        case .undecryptable(let room, let event): try pend(event, room: try roomRow(room, db), stamp: stamp, db)
        case .removed(let room, let event):
            guard let id = try roomRow(room, create: false, db) else { return }
            try db.execute(sql: "DELETE FROM event WHERE room = ? AND event_id = ?", arguments: [id, event.rawValue])
            try db.execute(sql: "DELETE FROM card_event WHERE room = ? AND event_id = ?", arguments: [id, event.rawValue])
            try db.execute(sql: "DELETE FROM pending WHERE room = ? AND event_id = ?", arguments: [id, event.rawValue])
            try redactCoin(event, room: id, db)
        case .coin(let event): try putCoin(event, room: try roomRow(event.room, db), db)
        case .step(let step): try upsert(step, room: try roomRow(step.room, db), stamp: stamp, db)
        }
    }

    private static func apply(_ slice: SearchHistorySlice, target: SearchIndexOperation.SliceTarget, stamp: Int64, _ db: Database) throws {
        let room = try roomRow(target.room, db)
        let anchor = try String.fetchOne(db, sql: "SELECT anchor FROM coverage WHERE room = ?", arguments: [room])
        // Before anything of the slice is written: whether it reaches messages the index knew.
        var meetsKnown = false
        if case .gap = target, let oldest = slice.entries.first?.event ?? slice.undecryptable.first {
            meetsKnown = try isKnown(oldest, room: room, db) || (anchor.map { known in (slice.entries.map(\.event) + slice.steps.map(\.event) + slice.undecryptable + slice.other).contains { $0.rawValue == known } } ?? false)
        }
        for entry in slice.entries { try upsert(entry, stamp: stamp, db) }
        for event in slice.undecryptable { try pend(event, room: room, stamp: stamp, db) }
        for event in slice.coin { try putCoin(event, room: room, db) }
        for step in slice.steps { try upsert(step, room: room, stamp: stamp, db) }
        for event in slice.other {
            try db.execute(sql: "DELETE FROM event WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
            try db.execute(sql: "DELETE FROM card_event WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
            try db.execute(sql: "DELETE FROM pending WHERE room = ? AND event_id = ? AND state IN (0, 2)", arguments: [room, event.rawValue])
        }
        switch target {
        case .history:
            let stuck = !slice.reachedStart && (slice.oldest == nil || slice.oldest?.rawValue == anchor)
            let state: RoomSearchState = slice.reachedStart ? .complete : (stuck ? .blocked : .partial)
            try db.execute(
                sql: """
                    INSERT INTO coverage (room, state, anchor, oldest, updated_at) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT (room) DO UPDATE SET state = excluded.state, anchor = coalesce(excluded.anchor, anchor), oldest = coalesce(excluded.oldest, oldest), updated_at = excluded.updated_at
                    """,
                arguments: [room, state.rawValue, slice.oldest?.rawValue, slice.oldestTime.map(milliseconds), stamp])
        case .gap(_, let before):
            try db.execute(sql: "DELETE FROM gap WHERE room = ? AND newer_event_id = ?", arguments: [room, before.rawValue])
            for event in slice.other {
                try db.execute(sql: "INSERT OR IGNORE INTO pending (room, event_id, state) VALUES (?, ?, 1)", arguments: [room, event.rawValue])
            }
            if !meetsKnown, !slice.reachedStart, let oldest = slice.oldest, oldest != before {
                try db.execute(sql: "INSERT OR IGNORE INTO gap (room, newer_event_id) VALUES (?, ?)", arguments: [room, oldest.rawValue])
            }
        case .retry(_, let around):
            // Asked for and not in the answer: it is gone or not readable any more; later attempts come less often.
            if !slice.undecryptable.contains(around), !slice.entries.contains(where: { $0.event == around }), !slice.steps.contains(where: { $0.event == around }) { try pend(around, room: room, stamp: stamp, db, onlyKnown: true) }
        }
    }

    private static func upsert(_ entry: SearchIndexEntry, stamp: Int64, _ db: Database) throws {
        let room = try roomRow(entry.room, db)
        let sender = try senderRow(entry.sender, name: entry.senderName, db)
        // A wrong clock must not put a message on top forever.
        let timestamp = min(milliseconds(entry.timestamp), stamp)
        try db.cachedStatement(sql: """
            INSERT INTO event (room, sender, event_id, thread_root, ts, kind, body, attachment, searchable, checked_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (room, event_id) DO UPDATE SET
              thread_root = excluded.thread_root, ts = excluded.ts, kind = excluded.kind, body = excluded.body, attachment = excluded.attachment, searchable = excluded.searchable, checked_at = excluded.checked_at
            """).execute(arguments: [
                room, sender, entry.event.rawValue, entry.threadRoot?.rawValue, timestamp, entry.content.kind.rawValue, entry.content.body, encodeAttachment(entry.content.attachment), entry.indexText, stamp,
            ])
        try settle(entry.event, room: room, isProven: entry.interactive == nil || entry.origin.counts, stamp: stamp, db)
        if let envelope = entry.interactive {
            try upsertCard(event: entry.event, sender: entry.sender, timestamp: entry.timestamp, envelope, origin: entry.origin, room: room, db)
        }
    }

    /// A read event leaves the waiting ones, unless its sender isn't proven: the device may be signed later, or the news of it arrive
    /// after the event.
    static func settle(_ event: EventID, room: Int64, isProven: Bool, stamp: Int64, _ db: Database) throws {
        if isProven {
            try db.cachedStatement(sql: "DELETE FROM pending WHERE room = ? AND event_id = ?").execute(arguments: [room, event.rawValue])
        } else {
            try pend(event, room: room, stamp: stamp, db, state: 2)
        }
    }

    /// Remembers a message without a key (`state` 0) or without a proven sender (2); seen again like that, the next attempt comes later.
    private static func pend(_ event: EventID, room: Int64, stamp: Int64, _ db: Database, state: Int = 0, onlyKnown: Bool = false) throws {
        let known = try Row.fetchOne(db, sql: "SELECT attempts, state FROM pending WHERE room = ? AND event_id = ? AND state IN (0, 2)", arguments: [room, event.rawValue])
        let attempts: Int? = known?["attempts"], state = onlyKnown ? known?["state"] ?? state : state
        if attempts == nil, onlyKnown { return }
        let next = (attempts ?? 0) + 1
        try db.execute(
            sql: """
                INSERT INTO pending (room, event_id, state, attempts, next_at) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (room, event_id) DO UPDATE SET state = excluded.state, attempts = excluded.attempts, next_at = excluded.next_at
                """,
            arguments: [room, event.rawValue, state, next, stamp + Int64(SearchIndexPolicy.retryDelay(attempts: next) * 1000)])
    }

    static func isKnown(_ event: EventID, room: Int64, _ db: Database) throws -> Bool {
        try Bool.fetchOne(
            db, sql: "SELECT EXISTS (SELECT 1 FROM event WHERE room = ?1 AND event_id = ?2) OR EXISTS (SELECT 1 FROM pending WHERE room = ?1 AND event_id = ?2)",
            arguments: [room, event.rawValue]) ?? false
    }

    static func roomRow(_ room: RoomID, _ db: Database) throws -> Int64 {
        if let id = try roomRow(room, create: false, db) { return id }
        try db.execute(sql: "INSERT INTO room (room_id) VALUES (?)", arguments: [room.rawValue])
        return db.lastInsertedRowID
    }

    static func roomRow(_ room: RoomID, create: Bool, _ db: Database) throws -> Int64? {
        try Int64.fetchOne(db.cachedStatement(sql: "SELECT id FROM room WHERE room_id = ?"), arguments: [room.rawValue])
    }

    private static func senderRow(_ user: UserID, name: String?, _ db: Database) throws -> Int64 {
        if let row = try Row.fetchOne(db.cachedStatement(sql: "SELECT id, name FROM sender WHERE user_id = ?"), arguments: [user.rawValue]) {
            let id: Int64 = row["id"]
            let known: String? = row["name"]
            if let name, name != known { try db.execute(sql: "UPDATE sender SET name = ? WHERE id = ?", arguments: [name, id]) }
            return id
        }
        try db.execute(sql: "INSERT INTO sender (user_id, name) VALUES (?, ?)", arguments: [user.rawValue, name])
        return db.lastInsertedRowID
    }

    static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }
    private static func encodeAttachment(_ attachment: SearchAttachment?) -> String? {
        guard let attachment, let data = try? JSONEncoder().encode(attachment) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
    static func decodeAttachment(_ json: String?) -> SearchAttachment? {
        guard let json, !json.isEmpty else { return nil }
        return try? JSONDecoder().decode(SearchAttachment.self, from: Data(json.utf8))
    }

    public func record(_ rechecks: [(room: RoomID, event: EventID, result: SearchRecheck)]) async throws(HaloError) {
        let pool = try await database()
        let stamp = Self.milliseconds(now())
        do {
            try await pool.write { db in
                for recheck in rechecks {
                    guard let room = try Self.roomRow(recheck.room, create: false, db) else { continue }
                    switch recheck.result {
                    case .unchecked: continue
                    case .unchanged:
                        try db.execute(sql: "UPDATE event SET checked_at = ? WHERE room = ? AND event_id = ?", arguments: [stamp, room, recheck.event.rawValue])
                    case .edited(let content):
                        try db.execute(
                            sql: """
                                UPDATE event SET body = ?, kind = ?, attachment = ?, checked_at = ?, searchable = ? || ' ' || coalesce((SELECT name FROM sender WHERE id = event.sender), '')
                                WHERE room = ? AND event_id = ?
                                """,
                            arguments: [content.body, content.kind.rawValue, Self.encodeAttachment(content.attachment), stamp, SearchTokeniser.indexText([content.body] + content.extra), room, recheck.event.rawValue])
                    case .gone:
                        try db.execute(sql: "DELETE FROM event WHERE room = ? AND event_id = ?", arguments: [room, recheck.event.rawValue])
                        try db.execute(sql: "DELETE FROM card_event WHERE room = ? AND event_id = ?", arguments: [room, recheck.event.rawValue])
                        try db.execute(sql: "DELETE FROM pending WHERE room = ? AND event_id = ? AND state = 2", arguments: [room, recheck.event.rawValue])
                        try Self.redactCoin(recheck.event, room: room, db)
                    }
                }
            }
        } catch { throw map(error) }
    }

    public func retryUndecryptableNow() async throws(HaloError) {
        let pool = try await database()
        do { try await pool.write { try $0.execute(sql: "UPDATE pending SET next_at = 0, attempts = 0 WHERE state IN (0, 2)") } } catch { throw map(error) }
    }

    public func clear() async throws(HaloError) {
        _ = try await database()
        // Faster than deleting rows one by one, and nothing of them stays.
        discard()
        _ = try await database()
    }
}
