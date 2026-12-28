import Foundation
import GRDB
import HaloFoundation

/// Halo's SQLite database. Opens a WAL `DatabasePool` and applies append-only migrations.
public struct HaloDatabase: Sendable {
    let pool: DatabasePool

    /// - Parameters:
    ///   - path: the database file; its directory must exist.
    ///   - observesSuspensionNotifications: subscribes to GRDB's `Database.suspendNotification` / `resumeNotification`
    ///     so the pool acquires no SQLite locks while iOS suspends the process (prevents `0xdead10cc`).
    public init(path: String, observesSuspensionNotifications: Bool = true) throws(HaloError) {
        do {
            var configuration = Configuration()
            configuration.label = "halo.sqlite"
            configuration.busyMode = .timeout(5)
            configuration.observesSuspensionNotifications = observesSuspensionNotifications
            pool = try DatabasePool(path: path, configuration: configuration)
            try Self.migrator.migrate(pool)
        } catch {
            throw Self.failure(of: error)
        }
        try Self.protect(path: path)
    }

    /// How a database was opened by `openRecovering`.
    public enum Opened: Sendable, Equatable {
        case clean
        /// The file was damaged or couldn't be migrated: it was kept at `keptCopy` and a new, empty database made.
        /// What was only in it is lost: drafts, read receipts not yet sent, notification records.
        case recovered(keptCopy: URL)
    }

    /// Opens the database; if the file is damaged (or a migration can't run on it), keeps it as `<name>.damaged` (replacing an
    /// earlier copy) and starts a new one, so the app never loops on an unopenable file. A file that is only locked or
    /// unreadable for now (before first unlock, disk full) is left alone and reported as `.storage(.unavailable)`.
    public static func openRecovering(path: String, observesSuspensionNotifications: Bool = true) throws(HaloError) -> (HaloDatabase, Opened) {
        do {
            return (try HaloDatabase(path: path, observesSuspensionNotifications: observesSuspensionNotifications), .clean)
        } catch {
            guard error == .storage(.corrupted) || error == .storage(.migrationFailed) else { throw error }
            let manager = FileManager.default
            let kept = URL(fileURLWithPath: path + ".damaged")
            try? manager.removeItem(at: kept)
            do { try manager.moveItem(atPath: path, toPath: kept.path) } catch { throw .storage(.corrupted) }
            for suffix in ["-wal", "-shm"] { try? manager.removeItem(atPath: path + suffix) }
            return (try HaloDatabase(path: path, observesSuspensionNotifications: observesSuspensionNotifications), .recovered(keptCopy: kept))
        }
    }

    /// Only a damaged file or a migration that can't run is `corrupted` / `migrationFailed`; a file that is busy, locked, on a
    /// full disk or unreadable until the first unlock is `unavailable` and must not be thrown away.
    static func failure(of error: any Error) -> HaloError {
        guard let error = error as? DatabaseError else { return .storage(.migrationFailed) }
        switch error.resultCode {
        case .SQLITE_CORRUPT, .SQLITE_NOTADB: return .storage(.corrupted)
        case .SQLITE_BUSY, .SQLITE_LOCKED, .SQLITE_IOERR, .SQLITE_CANTOPEN, .SQLITE_FULL, .SQLITE_PERM, .SQLITE_READONLY, .SQLITE_NOMEM, .SQLITE_AUTH, .SQLITE_PROTOCOL:
            return .storage(.unavailable)
        default: return .storage(.migrationFailed)
        }
    }

    /// Suspends all open `HaloDatabase` pools in this process so SQLite acquires no new locks while iOS suspends
    /// the app in the shared App Group container (prevents `0xdead10cc`).
    public static func suspendAll() {
        NotificationCenter.default.post(name: Database.suspendNotification, object: nil)
    }

    /// Resumes all open `HaloDatabase` pools in this process when returning to the foreground.
    public static func resumeAll() {
        NotificationCenter.default.post(name: Database.resumeNotification, object: nil)
    }

    /// Sets `completeUntilFirstUserAuthentication` on the database and its WAL/shared-memory files, and on the
    /// directory so files SQLite creates later inherit it (the NSE must read it while locked).
    static func protect(path: String) throws(HaloError) {
        let manager = FileManager.default
        let directory = (path as NSString).deletingLastPathComponent
        do {
            for item in [directory, path, path + "-wal", path + "-shm"] where manager.fileExists(atPath: item) {
                try manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: item)
            }
        } catch { throw .storage(.corrupted) }
    }

    /// Every table that holds one account's rows (each has `account` as its first key column).
    static let accountTables = [
        "read_intent", "draft", "audit_event", "notification_record", "life_share_policy", "life_share_record",
        "halo_badge_outbox", "coin_outbox", "identity_change", "message_reminder", "scheduled_message", "scheduled_send_limits",
        "voice_transcript",
    ]

    /// Deletes one account's rows and leaves the other accounts' rows (removing one of several accounts, ADR-0031).
    public func deleteAccount(_ account: AccountID) async throws(HaloError) {
        do {
            try await pool.write { db in
                for table in Self.accountTables where try db.tableExists(table) {
                    try db.execute(sql: "DELETE FROM \(table) WHERE account = ?", arguments: [account.rawValue])
                }
            }
        } catch { throw Self.failure(of: error) }
    }

    /// The SQLite library GRDB runs on, e.g. `3.51.0`. Used by diagnostics.
    public func sqliteVersion() throws(HaloError) -> String {
        do {
            return try pool.read { try String.fetchOne($0, sql: "SELECT sqlite_version()") } ?? ""
        } catch { throw .storage(.corrupted) }
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        // Append-only: never edit a registered migration. v1 creates the schema bookkeeping table
        // that later migrations extend.
        migrator.registerMigration("v1-meta") { db in
            try db.create(table: "halo_meta") { table in
                table.column("key", .text).primaryKey()
                table.column("value", .text).notNull()
            }
        }
        migrator.registerMigration("v2-read-intent") { db in
            try db.execute(sql: """
                CREATE TABLE read_intent (
                  account TEXT NOT NULL, room_id TEXT NOT NULL,
                  event_id TEXT NOT NULL, event_ts INTEGER NOT NULL,
                  created_at INTEGER NOT NULL, state TEXT NOT NULL CHECK (state IN ('pending','sent')),
                  attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT,
                  receipt_type TEXT NOT NULL CHECK (receipt_type IN ('read','read_private')),
                  PRIMARY KEY (account, room_id)
                )
                """)
        }
        migrator.registerMigration("v3-draft") { db in
            try db.execute(sql: """
                CREATE TABLE draft (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, body TEXT NOT NULL, updated_at INTEGER NOT NULL,
                  PRIMARY KEY (account, room_id)
                )
                """)
        }
        migrator.registerMigration("v4-audit-event") { db in
            try db.execute(sql: """
                CREATE TABLE audit_event (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, account TEXT NOT NULL, at INTEGER NOT NULL,
                  room_hash TEXT NOT NULL, kind TEXT NOT NULL CHECK (kind IN ('explained','unexplained')),
                  reason TEXT NOT NULL, inputs_json TEXT NOT NULL, app_version TEXT NOT NULL
                )
                """)
        }
        migrator.registerMigration("v5-bot-task") { db in
            try db.execute(sql: """
                CREATE TABLE bot_task (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, bot_sender TEXT NOT NULL,
                  entity_type TEXT NOT NULL CHECK (entity_type IN ('todo','reminder')), entity_id TEXT NOT NULL,
                  source_event_id TEXT, title TEXT, detail TEXT,
                  status TEXT NOT NULL CHECK (status IN ('open','completed','deleted')),
                  as_of_ts INTEGER NOT NULL, updated_at INTEGER NOT NULL,
                  PRIMARY KEY (account, room_id, bot_sender, entity_type, entity_id)
                )
                """)
        }
        migrator.registerMigration("v6-bot-task-source-redacted") { db in
            try db.execute(sql: "ALTER TABLE bot_task ADD COLUMN source_redacted INTEGER NOT NULL DEFAULT 0")
        }
        migrator.registerMigration("v7-notification-record") { db in
            try db.execute(sql: """
                CREATE TABLE notification_record (
                  account TEXT NOT NULL, event_id TEXT NOT NULL, room_id TEXT NOT NULL,
                  event_ts INTEGER NOT NULL, is_mention INTEGER NOT NULL, delivered_at INTEGER NOT NULL,
                  source TEXT NOT NULL CHECK (source IN ('nse','app')),
                  PRIMARY KEY (account, event_id)
                )
                """)
            try db.execute(sql: "CREATE INDEX notification_record_room ON notification_record(account, room_id, event_ts)")
        }
        migrator.registerMigration("v8-read-intent-order") { db in
            try db.execute(sql: "ALTER TABLE read_intent ADD COLUMN timeline_order INTEGER NOT NULL DEFAULT 0")
        }
        migrator.registerMigration("v9-bot-action") { db in
            try db.execute(sql: """
                CREATE TABLE bot_action (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, bot_sender TEXT NOT NULL,
                  item_id TEXT NOT NULL, state TEXT NOT NULL CHECK (state IN ('pending','no_response')),
                  updated_at INTEGER NOT NULL,
                  PRIMARY KEY (account, room_id, bot_sender, item_id)
                )
                """)
        }
        migrator.registerMigration("v10-life-share") { db in
            // LifeShare (ADR-0029): the person's sharing policy and the send ledger (local intents, not Matrix state).
            try db.execute(sql: """
                CREATE TABLE life_share_policy (
                  account TEXT NOT NULL PRIMARY KEY, policy_json TEXT NOT NULL, updated_at INTEGER NOT NULL
                )
                """)
            try db.execute(sql: """
                CREATE TABLE life_share_record (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, snapshot_id TEXT NOT NULL, revision INTEGER NOT NULL,
                  fingerprint TEXT NOT NULL, sent_at INTEGER NOT NULL,
                  origin TEXT NOT NULL CHECK (origin IN ('manual','automatic')),
                  state TEXT NOT NULL CHECK (state IN ('reserved','queued')),
                  PRIMARY KEY (account, room_id, snapshot_id, revision)
                )
                """)
            try db.execute(sql: "CREATE INDEX life_share_record_sent ON life_share_record(account, sent_at)")
        }
        migrator.registerMigration("v11-halo-badge-outbox") { db in
            // Halo Badge (ADR-0033): writes this device started and hasn't finished (send → anchor → notify). Local intents,
            // never Matrix state; `content` is encrypted with the account's field cipher when one is configured.
            try db.execute(sql: """
                CREATE TABLE halo_badge_outbox (
                  account TEXT NOT NULL, id TEXT NOT NULL, room_id TEXT NOT NULL, type TEXT NOT NULL, content TEXT NOT NULL,
                  anchor_key TEXT, notify TEXT NOT NULL, step TEXT NOT NULL CHECK (step IN ('send','anchor','notify')),
                  event_id TEXT, attempted_at INTEGER NOT NULL,
                  PRIMARY KEY (account, id)
                )
                """)
        }
        migrator.registerMigration("v12-halo-badge-outbox-attempts") { db in
            // A write that keeps failing is given up after enough tries over enough time (HaloBadgeOutboxEntry.isExhausted).
            try db.execute(sql: "ALTER TABLE halo_badge_outbox ADD COLUMN failures INTEGER NOT NULL DEFAULT 0")
            try db.execute(sql: "ALTER TABLE halo_badge_outbox ADD COLUMN created_at INTEGER")
            try db.execute(sql: "UPDATE halo_badge_outbox SET created_at = attempted_at")
        }
        migrator.registerMigration("v13-drop-bot-tables") { db in
            // The bot features are gone; both tables only held data derived from Matrix messages.
            try db.execute(sql: "DROP TABLE bot_task")
            try db.execute(sql: "DROP TABLE bot_action")
        }
        migrator.registerMigration("v14-coin-outbox") { db in
            // Halo Coin (ADR-0032): the entry this device queued per ledger and hasn't seen on the chain. A local intent, never a
            // balance; `content` is encrypted with the account's field cipher when one is configured.
            try db.execute(sql: """
                CREATE TABLE coin_outbox (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, ledger_id TEXT NOT NULL, seq INTEGER NOT NULL, hash TEXT NOT NULL,
                  type TEXT NOT NULL, content TEXT NOT NULL, sent_at INTEGER NOT NULL,
                  PRIMARY KEY (account, room_id, ledger_id)
                )
                """)
        }
        migrator.registerMigration("v15-identity-change") { db in
            // Contacts whose identity changed and wasn't accepted, and where that was seen (`IdentityChangeStore`).
            try db.execute(sql: """
                CREATE TABLE identity_change (
                  account TEXT NOT NULL, user_id TEXT NOT NULL, room_id TEXT NOT NULL, PRIMARY KEY (account, user_id, room_id)
                )
                """)
        }
        migrator.registerMigration("v16-message-reminder") { db in
            // "Remind me about this message" (`MessageReminderStore`); `sender_name` and `preview` are encrypted.
            try db.execute(sql: """
                CREATE TABLE message_reminder (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, event_id TEXT NOT NULL, thread_root TEXT, sender_name TEXT, preview TEXT,
                  fire_at INTEGER NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY (account, room_id, event_id)
                )
                """)
        }
        migrator.registerMigration("v17-scheduled-message") { db in
            // Scheduled Send (ADR-0042): what this device asked the server to send later. A local intent; `content` (text, mentions and the
            // reply) is encrypted.
            try db.execute(sql: """
                CREATE TABLE scheduled_message (
                  account TEXT NOT NULL, id TEXT NOT NULL, room_id TEXT NOT NULL, content TEXT NOT NULL, is_encrypted INTEGER NOT NULL,
                  send_at INTEGER NOT NULL, requested_at INTEGER NOT NULL, delay_id TEXT, state TEXT NOT NULL, state_since INTEGER,
                  PRIMARY KEY (account, id)
                )
                """)
            // What the account's server last allowed; no row: nothing.
            try db.execute(sql: """
                CREATE TABLE scheduled_send_limits (account TEXT NOT NULL PRIMARY KEY, max_delay_ms INTEGER NOT NULL, max_count INTEGER NOT NULL)
                """)
        }
        migrator.registerMigration("v18-voice-transcript") { db in
            // What voice messages said, as this device understood them (`VoiceTranscriptStore`). Derived from the audio; `content` is encrypted.
            try db.execute(sql: """
                CREATE TABLE voice_transcript (
                  account TEXT NOT NULL, room_id TEXT NOT NULL, event_id TEXT NOT NULL, content TEXT NOT NULL, created_at INTEGER NOT NULL,
                  PRIMARY KEY (account, room_id, event_id)
                )
                """)
        }
        migrator.registerMigration("v19-voice-transcript-audio") { db in
            // The audio's size and length find a transcript where only the message's content is known (the chat list).
            try db.execute(sql: "ALTER TABLE voice_transcript ADD COLUMN audio_size INTEGER")
            try db.execute(sql: "ALTER TABLE voice_transcript ADD COLUMN audio_ms INTEGER")
        }
        return migrator
    }
}
