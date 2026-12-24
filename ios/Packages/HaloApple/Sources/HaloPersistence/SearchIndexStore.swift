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
public final class SearchIndexStore: AccountSearchIndexPort, CardIndexPort, ListIndexPort, CoinIndexPort, CoinOutboxPort {
    /// Any other version is deleted, except 5, which has the same tables (`upgradeFromFive`).
    static let schemaVersion = 6

    private struct State {
        var pool: DatabasePool?
        /// The phone is locked (or the app said so).
        var suspended = false
    }

    private let directory: URL
    private let holding: SearchHoldingFile?
    private let isReadable: @Sendable () -> Bool
    private let now: @Sendable () -> Date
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

    private var path: String { directory.appendingPathComponent("search-index.sqlite").path }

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

    private func database() async throws(HaloError) -> DatabasePool {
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
                let (kept, rooms) = Self.withoutSuspectCoin(operations)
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
        } else if version == 5 {
            try pool.write { try Self.upgradeFromFive($0) }
        } else if version != Self.schemaVersion {
            try pool.close()
            throw OtherVersion()
        }
        protectFiles()
        return pool
    }

    /// Schema 5 also kept Coin events that arrived in cleartext, which the server could have written in anyone's name. Such a row
    /// never has a device, so readable rows without one go, and their rooms are read again: that brings back the ones that were
    /// encrypted. The rest stays: a row with a device was encrypted, a redacted row is all that remembers a deleted entry, and
    /// `coin_outbox` can't be rebuilt (without it the coordinator could write a second entry on one head, which freezes the ledger).
    private static func upgradeFromFive(_ db: Database) throws {
        let suspect = "state = 'content' AND device IS NULL"  // l10n:exempt: SQL
        for table in ["coverage", "gap"] { try db.execute(sql: "DELETE FROM \(table) WHERE room IN (SELECT room FROM coin_event WHERE \(suspect))") }
        try db.execute(sql: "DELETE FROM coin_event WHERE \(suspect)")
        try db.execute(sql: "PRAGMA user_version = \(schemaVersion)")
    }

    /// The same rule for operations an older version held while the phone was locked, and the rooms to read again.
    static func withoutSuspectCoin(_ operations: [SearchIndexOperation]) -> (kept: [SearchIndexOperation], rooms: Set<RoomID>) {
        var rooms: Set<RoomID> = []
        func isSuspect(_ event: CoinEvent) -> Bool {
            guard event.senderDevice == nil, case .content = event.payload else { return false }
            rooms.insert(event.room)
            return true
        }
        let kept = operations.compactMap { operation -> SearchIndexOperation? in
            switch operation {
            case .live(let events):
                return .live(events.filter { if case .coin(let event) = $0 { !isSuspect(event) } else { true } })
            case .slice(var slice, let target):
                slice.coin.removeAll(where: isSuspect)
                return .slice(slice, target)
            case .coinLedger(_, _, let read):
                // Without some of its events the read would redact their rows, so it goes as a whole.
                return ([read.genesis].compactMap { $0 } + read.events).filter(isSuspect).isEmpty ? operation : nil
            case .check, .checked, .blocked, .removeRooms: return operation
            }
        }
        return (kept, rooms)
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
            -- Events known by ID only: 0 no key yet, 1 nothing to search in them.
            CREATE TABLE pending (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, state INTEGER NOT NULL, attempts INTEGER NOT NULL DEFAULT 0, next_at INTEGER NOT NULL DEFAULT 0,
              PRIMARY KEY (room, event_id));
            CREATE INDEX pending_due ON pending(state, next_at);
            -- Card events (ADR-0030), written by the search lanes and deleted with the message: the cross-room card collection reads them.
            CREATE TABLE card_event (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, root_id TEXT NOT NULL, role TEXT NOT NULL, sender TEXT NOT NULL, ts INTEGER NOT NULL,
              kind TEXT NOT NULL, version INTEGER NOT NULL, op TEXT, op_id TEXT, data BLOB NOT NULL, issuer TEXT, recipient TEXT,
              PRIMARY KEY (room, event_id));
            CREATE INDEX card_event_root ON card_event(room, root_id);
            CREATE INDEX card_event_recipient ON card_event(recipient, ts DESC, event_id DESC) WHERE role = 'root';
            CREATE INDEX card_event_issuer ON card_event(issuer, ts DESC, event_id DESC) WHERE role = 'root';
            -- Coin events: the rows a ledger is reduced from, never a balance. `ledger_id` is the relation, or the
            -- event itself for a genesis; `state` is content, redacted or undecryptable; `content` the canonical JSON text.
            CREATE TABLE coin_event (
              room INTEGER NOT NULL, event_id TEXT NOT NULL, ledger_id TEXT NOT NULL, relates_to TEXT, type TEXT, sender TEXT NOT NULL, device TEXT,
              ts INTEGER NOT NULL, state TEXT NOT NULL, content TEXT,
              PRIMARY KEY (room, event_id));
            CREATE INDEX coin_event_ledger ON coin_event(room, ledger_id);
            -- The entry this device queued per ledger and hasn't seen on the chain; written by `CoinService`, not the lanes.
            CREATE TABLE coin_outbox (
              room_id TEXT NOT NULL, ledger_id TEXT NOT NULL, seq INTEGER NOT NULL, hash TEXT NOT NULL, type TEXT NOT NULL, content TEXT NOT NULL,
              sent_at INTEGER NOT NULL,
              PRIMARY KEY (room_id, ledger_id));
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

    private func map(_ error: any Error) -> HaloError {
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
                try db.execute(sql: "DELETE FROM coin_outbox WHERE room_id = ?", arguments: [room.rawValue])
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
        case .step(let step): try upsert(step, room: try roomRow(step.room, db), db)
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
        for step in slice.steps { try upsert(step, room: room, db) }
        for event in slice.other {
            try db.execute(sql: "DELETE FROM event WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
            try db.execute(sql: "DELETE FROM card_event WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
            try db.execute(sql: "DELETE FROM pending WHERE room = ? AND event_id = ? AND state = 0", arguments: [room, event.rawValue])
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
        try db.cachedStatement(sql: "DELETE FROM pending WHERE room = ? AND event_id = ?").execute(arguments: [room, entry.event.rawValue])
        if let envelope = entry.interactive {
            try upsertCard(event: entry.event, sender: entry.sender, timestamp: entry.timestamp, envelope, room: room, db)
        }
    }

    /// The card row of an event: roots name their party, steps the root they belong to. The time is the event's own `origin_server_ts`,
    /// never clamped like the search ordering: card reduction sorts by it and every device must agree. A root that isn't a valid card isn't kept.
    private static func upsert(_ step: SearchInteractiveStep, room: Int64, _ db: Database) throws {
        try db.cachedStatement(sql: "DELETE FROM pending WHERE room = ? AND event_id = ?").execute(arguments: [room, step.event.rawValue])
        try upsertCard(event: step.event, sender: step.sender, timestamp: step.timestamp, step.envelope, room: room, db)
    }

    private static func upsertCard(event: EventID, sender: UserID, timestamp: Date, _ envelope: InteractiveEnvelope, room: Int64, _ db: Database) throws {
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
            INSERT INTO card_event (room, event_id, root_id, role, sender, ts, kind, version, op, op_id, data, issuer, recipient)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (room, event_id) DO UPDATE SET
              root_id = excluded.root_id, role = excluded.role, sender = excluded.sender, ts = excluded.ts, kind = excluded.kind, version = excluded.version,
              op = excluded.op, op_id = excluded.op_id, data = excluded.data, issuer = excluded.issuer, recipient = excluded.recipient
            """).execute(arguments: [
                room, event.rawValue, rootID, envelope.role.rawValue, sender.rawValue, milliseconds(timestamp), envelope.kind.rawValue,
                envelope.version, envelope.op, envelope.opID, envelope.data, issuer, recipient,
            ])
    }

    // MARK: Coin writes: the rules of `CoinProjection`, against the same cases in `SearchIndexCoinTests`.

    private static func coinRank(_ state: String) -> Int { state == "redacted" ? 2 : (state == "content" ? 1 : 0) }

    /// A decrypted row is never replaced by an undecryptable copy; a redacted copy replaces any other. Rows without a ledger aren't kept.
    private static func putCoin(_ event: CoinEvent, room: Int64, _ db: Database) throws {
        guard let ledger = event.ledgerID else { return }
        if let old = try String.fetchOne(db, sql: "SELECT state FROM coin_event WHERE room = ? AND event_id = ?", arguments: [room, event.eventID.rawValue]),
           coinRank(event.storedState) < coinRank(old) { return }
        try db.cachedStatement(sql: """
            INSERT OR REPLACE INTO coin_event (room, event_id, ledger_id, relates_to, type, sender, device, ts, state, content)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """).execute(arguments: [
                room, event.eventID.rawValue, ledger.rawValue, event.relatesTo?.rawValue, event.type, event.sender.rawValue, event.senderDevice?.rawValue,
                event.timestamp, event.storedState, event.storedContent,
            ])
    }

    /// The row keeps sender, type and relation and loses its content; a redacted genesis is deleted, which removes the ledger.
    private static func redactCoin(_ event: EventID, room: Int64, _ db: Database) throws {
        try db.execute(sql: "DELETE FROM coin_event WHERE room = ? AND event_id = ? AND relates_to IS NULL", arguments: [room, event.rawValue])
        try db.execute(sql: "UPDATE coin_event SET state = 'redacted', content = NULL WHERE room = ? AND event_id = ?", arguments: [room, event.rawValue])
    }

    /// A ledger read from the server: rows it no longer relates (and doesn't list as missing) are redacted, unless it was truncated.
    private static func replaceCoin(ledger: EventID, room: Int64, with read: CoinLedgerRead, _ db: Database) throws {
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

    /// Remembers a message without a key; seen again without one, the next attempt comes later.
    private static func pend(_ event: EventID, room: Int64, stamp: Int64, _ db: Database, onlyKnown: Bool = false) throws {
        let attempts = try Int.fetchOne(db, sql: "SELECT attempts FROM pending WHERE room = ? AND event_id = ? AND state = 0", arguments: [room, event.rawValue])
        if attempts == nil, onlyKnown { return }
        let next = (attempts ?? 0) + 1
        try db.execute(
            sql: """
                INSERT INTO pending (room, event_id, state, attempts, next_at) VALUES (?, ?, 0, ?, ?)
                ON CONFLICT (room, event_id) DO UPDATE SET state = 0, attempts = excluded.attempts, next_at = excluded.next_at
                """,
            arguments: [room, event.rawValue, next, stamp + Int64(SearchIndexPolicy.retryDelay(attempts: next) * 1000)])
    }

    private static func isKnown(_ event: EventID, room: Int64, _ db: Database) throws -> Bool {
        try Bool.fetchOne(
            db, sql: "SELECT EXISTS (SELECT 1 FROM event WHERE room = ?1 AND event_id = ?2) OR EXISTS (SELECT 1 FROM pending WHERE room = ?1 AND event_id = ?2)",
            arguments: [room, event.rawValue]) ?? false
    }

    private static func roomRow(_ room: RoomID, _ db: Database) throws -> Int64 {
        if let id = try roomRow(room, create: false, db) { return id }
        try db.execute(sql: "INSERT INTO room (room_id) VALUES (?)", arguments: [room.rawValue])
        return db.lastInsertedRowID
    }

    private static func roomRow(_ room: RoomID, create: Bool, _ db: Database) throws -> Int64? {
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

    private static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    private static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }
    private static func encodeAttachment(_ attachment: SearchAttachment?) -> String? {
        guard let attachment, let data = try? JSONEncoder().encode(attachment) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
    private static func decodeAttachment(_ json: String?) -> SearchAttachment? {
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
                        try Self.redactCoin(recheck.event, room: room, db)
                    }
                }
            }
        } catch { throw map(error) }
    }

    public func retryUndecryptableNow() async throws(HaloError) {
        let pool = try await database()
        do { try await pool.write { try $0.execute(sql: "UPDATE pending SET next_at = 0, attempts = 0 WHERE state = 0") } } catch { throw map(error) }
    }

    public func clear() async throws(HaloError) {
        _ = try await database()
        // Faster than deleting rows one by one, and nothing of them stays.
        discard()
        _ = try await database()
    }

    // MARK: Reading

    public func hits(match: String, room: RoomID?, kinds: Set<SearchKind>, excluding: Set<UserID>, after cursor: SearchCursor?, limit: Int) async throws(HaloError) -> [SearchIndexHit] {
        let pool = try await database()
        // Deferred join: filter, sort and limit on row IDs first so `room`, `sender` and message bodies are read only for the `limit` winning rows.
        var filterSQL = "WHERE event_fts MATCH ?"
        var arguments: [(any DatabaseValueConvertible)?] = [match]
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
                FROM event_fts f JOIN event e ON e.id = f.rowid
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
                    "SELECT r.room_id, p.event_id, max(p.rowid) FROM pending p JOIN room r ON r.id = p.room WHERE p.state = 0 AND p.next_at <= ? GROUP BY p.room LIMIT 100",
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

    // MARK: Cards (CardIndexPort)

    public func cards(involving user: UserID, after cursor: CardIndexCursor?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        guard limit > 0 else { return [] }
        let pool = try await database()
        var filter = "WHERE c.role = 'root' AND (c.issuer = ?1 OR c.recipient = ?1)"
        var arguments: [(any DatabaseValueConvertible)?] = [user.rawValue]
        if let cursor {
            filter += " AND (c.ts, c.event_id) < (?2, ?3)"  // l10n:exempt: SQL
            arguments += [cursor.timestamp, cursor.event.rawValue]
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

    public func listsAndLedgers(limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        guard limit > 0 else { return [] }
        let pool = try await database()
        let sql = "\(Self.cardColumns) WHERE c.role = 'root' AND c.kind IN (?, ?) ORDER BY c.ts DESC, c.event_id DESC LIMIT ?"  // l10n:exempt: SQL
        do {
            return try await pool.read { db in
                let arguments: StatementArguments = [ListModule.kind.rawValue, LedgerModule.kind.rawValue, limit]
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
        SELECT r.room_id, c.event_id, c.root_id, c.role, c.sender, c.ts, c.kind, c.version, c.op, c.op_id, c.data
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
        return (room, rootID, InteractiveEvent(eventID: eventID, sender: sender, timestamp: row["ts"], envelope: envelope))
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

    // MARK: Coin outbox (CoinOutboxPort)

    public func outbox(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinOutboxEntry? {
        let pool = try await database()
        do {
            return try await pool.read { db in
                guard let row = try Row.fetchOne(db, sql: "SELECT seq, hash, type, content, sent_at FROM coin_outbox WHERE room_id = ? AND ledger_id = ?",
                                                 arguments: [room.rawValue, ledger.rawValue]),
                      let type = CoinEventType(rawValue: row["type"]), let outgoing = CoinOutgoing(type: type, contentJSON: Data((row["content"] as String).utf8))
                else { return nil }
                return CoinOutboxEntry(room: room, ledger: ledger, seq: row["seq"], hash: row["hash"], outgoing: outgoing, sentAt: row["sent_at"])
            }
        } catch { throw map(error) }
    }

    public func record(_ entry: CoinOutboxEntry) async throws(HaloError) {
        let pool = try await database()
        do {
            try await pool.write { db in
                try db.execute(
                    sql: "INSERT OR REPLACE INTO coin_outbox (room_id, ledger_id, seq, hash, type, content, sent_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    arguments: [entry.room.rawValue, entry.ledger.rawValue, entry.seq, entry.hash, entry.outgoing.type.rawValue,
                                String(decoding: entry.outgoing.contentJSON, as: UTF8.self), entry.sentAt])
            }
        } catch { throw map(error) }
    }

    public func removeOutbox(ledger: EventID, in room: RoomID) async throws(HaloError) {
        let pool = try await database()
        do {
            try await pool.write { db in
                try db.execute(sql: "DELETE FROM coin_outbox WHERE room_id = ? AND ledger_id = ?", arguments: [room.rawValue, ledger.rawValue])
            }
        } catch { throw map(error) }
    }

    // MARK: Coin (CoinIndexPort)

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
        SELECT r.room_id, c.event_id, c.relates_to, c.type, c.sender, c.device, c.ts, c.state, c.content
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
                                               relatesTo: relatesTo, payload: CoinEvent.payload(state: row["state"], content: row["content"])))
                }
                return projection
            }
        } catch { throw map(error) }
    }
}
