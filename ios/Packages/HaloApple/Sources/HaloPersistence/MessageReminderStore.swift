import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `MessageReminderPort` over the `message_reminder` table of `halo.sqlite`. Who wrote the message and what it said are kept
/// encrypted, or not at all when there is no key.
public struct MessageReminderStore: MessageReminderPort {
    private let database: HaloDatabase
    private let account: String
    private let cipher: FieldCipher?

    private struct Stored: Sendable {
        let room: String, event: String, threadRoot: String?, sender: String?, preview: String?, fireAt: Int64, createdAt: Int64
    }

    /// - Parameter account: the signed-in user ID; every row is scoped by it.
    public init(database: HaloDatabase, account: UserID, cipher: FieldCipher?) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
    }

    public func all() async throws(HaloError) -> [MessageReminder] {
        let account = account
        let rows: [Stored] = try await access { pool in
            try await pool.read { db in
                try Row.fetchAll(db, sql: """
                    SELECT room_id, event_id, thread_root, sender_name, preview, fire_at, created_at FROM message_reminder
                    WHERE account = ? ORDER BY fire_at, event_id
                    """, arguments: [account]).map {
                    Stored(room: $0["room_id"], event: $0["event_id"], threadRoot: $0["thread_root"], sender: $0["sender_name"], preview: $0["preview"],
                           fireAt: $0["fire_at"], createdAt: $0["created_at"])
                }
            }
        }
        return rows.compactMap { row in
            guard let room = try? RoomID(row.room), let event = try? EventID(row.event) else { return nil }  // best-effort: a row this app can't have written
            return MessageReminder(
                room: room, event: event, threadRoot: row.threadRoot.flatMap { try? EventID($0) }, senderName: decrypted(row.sender),
                preview: decrypted(row.preview), fireAt: Self.date(row.fireAt), createdAt: Self.date(row.createdAt))
        }
    }

    public func save(_ reminder: MessageReminder) async throws(HaloError) {
        let values: StatementArguments = [
            account, reminder.room.rawValue, reminder.event.rawValue, reminder.threadRoot?.rawValue, try encrypted(reminder.senderName),
            try encrypted(reminder.preview), Self.milliseconds(reminder.fireAt), Self.milliseconds(reminder.createdAt),
        ]
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: """
                    INSERT OR REPLACE INTO message_reminder (account, room_id, event_id, thread_root, sender_name, preview, fire_at, created_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: values)
            }
        }
    }

    public func remove(event: EventID, in room: RoomID) async throws(HaloError) {
        let account = account
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: "DELETE FROM message_reminder WHERE account = ? AND room_id = ? AND event_id = ?",
                               arguments: [account, room.rawValue, event.rawValue])
            }
        }
    }

    private func encrypted(_ text: String?) throws(HaloError) -> String? {
        guard let text, let cipher else { return nil }
        return try cipher.encrypt(text)
    }

    /// Text that can't be read (another key) is as good as none: the reminder itself still counts.
    private func decrypted(_ stored: String?) -> String? {
        guard let stored, let cipher else { return nil }
        return try? cipher.decrypt(stored)
    }

    private static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    private static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }

    private func access<T: Sendable>(_ body: @Sendable (DatabasePool) async throws -> T) async throws(HaloError) -> T {
        do { return try await body(database.pool) } catch { throw .storage(.unavailable) }
    }
}
