import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `ScheduledMessagePort` over the `scheduled_message` table of `halo.sqlite`. Needs a key: this holds whole unsent messages, and the
/// server only has ciphertext of those for encrypted chats, so there is no version of it without encryption.
public struct ScheduledMessageStore: ScheduledMessagePort {
    private let database: HaloDatabase
    private let account: String
    private let cipher: FieldCipher

    private struct Stored: Sendable {
        let id: String, room: String, content: String, isEncrypted: Bool, sendAt: Int64, requestedAt: Int64, delayID: String?, state: String, since: Int64?
    }

    private struct Content: Codable {
        struct Person: Codable { let user: String, name: String }
        let text: String, mentions: [Person], replyTo: String?, replyToSender: String?
    }

    /// - Parameter account: the signed-in user ID; every row is scoped by it.
    public init(database: HaloDatabase, account: UserID, cipher: FieldCipher) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
    }

    public func all() async throws(HaloError) -> [ScheduledMessage] {
        let account = account
        let rows: [Stored] = try await access { pool in
            try await pool.read { db in
                try Row.fetchAll(db, sql: """
                    SELECT id, room_id, content, is_encrypted, send_at, requested_at, delay_id, state, state_since FROM scheduled_message
                    WHERE account = ? ORDER BY send_at, id
                    """, arguments: [account]).map {
                    Stored(id: $0["id"], room: $0["room_id"], content: $0["content"], isEncrypted: $0["is_encrypted"], sendAt: $0["send_at"],
                           requestedAt: $0["requested_at"], delayID: $0["delay_id"], state: $0["state"], since: $0["state_since"])
                }
            }
        }
        // A row that can't be read is an error, not nothing: the server may still send what it stands for.
        var messages: [ScheduledMessage] = []
        for row in rows { messages.append(try message(row)) }
        return messages
    }

    public func save(_ message: ScheduledMessage) async throws(HaloError) {
        let content = Content(
            text: message.text, mentions: message.mentions.map { .init(user: $0.user.rawValue, name: $0.name) }, replyTo: message.replyTo?.rawValue,
            replyToSender: message.replyToSender?.rawValue)
        let json: Data
        do { json = try JSONEncoder().encode(content) } catch { throw .internal(code: "SCHEDULED_ENCODE") }
        let (state, since) = Self.columns(message.state)
        let values: StatementArguments = [
            account, message.id.uuidString, message.room.rawValue, try cipher.encrypt(String(decoding: json, as: UTF8.self)), message.isEncrypted,
            Self.milliseconds(message.sendAt), Self.milliseconds(message.requestedAt), message.delayID, state, since.map(Self.milliseconds),
        ]
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: """
                    INSERT OR REPLACE INTO scheduled_message
                    (account, id, room_id, content, is_encrypted, send_at, requested_at, delay_id, state, state_since) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: values)
            }
        }
    }

    public func remove(_ id: UUID) async throws(HaloError) {
        let account = account
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: "DELETE FROM scheduled_message WHERE account = ? AND id = ?", arguments: [account, id.uuidString])
            }
        }
    }

    public func knownLimits() async throws(HaloError) -> ScheduledSendLimits? {
        let account = account
        let row: (Int64, Int)? = try await access { pool in
            try await pool.read { db in
                try Row.fetchOne(db, sql: "SELECT max_delay_ms, max_count FROM scheduled_send_limits WHERE account = ?", arguments: [account])
                    .map { ($0["max_delay_ms"], $0["max_count"]) }
            }
        }
        return row.flatMap { ScheduledSendLimits(maximumDelay: Double($0.0) / 1000, maximumWaiting: $0.1) }
    }

    public func keepLimits(_ limits: ScheduledSendLimits?) async throws(HaloError) {
        let account = account
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: "DELETE FROM scheduled_send_limits WHERE account = ?", arguments: [account])
                guard let limits else { return }
                try db.execute(sql: "INSERT INTO scheduled_send_limits (account, max_delay_ms, max_count) VALUES (?, ?, ?)",
                               arguments: [account, Int64(limits.maximumDelay * 1000), limits.maximumWaiting])
            }
        }
    }

    private func message(_ row: Stored) throws(HaloError) -> ScheduledMessage {
        let json = try cipher.decrypt(row.content)
        do {
            let content = try JSONDecoder().decode(Content.self, from: Data(json.utf8))
            guard let id = UUID(uuidString: row.id), let state = Self.state(row.state, since: row.since) else { throw HaloError.storage(.corrupted) }
            return ScheduledMessage(
                id: id, room: try RoomID(row.room), text: content.text, mentions: try content.mentions.map { Mention(user: try UserID($0.user), name: $0.name) },
                replyTo: try content.replyTo.map { try EventID($0) }, replyToSender: try content.replyToSender.map { try UserID($0) },
                isEncrypted: row.isEncrypted, sendAt: Self.date(row.sendAt), requestedAt: Self.date(row.requestedAt), delayID: row.delayID, state: state)
        } catch { throw .storage(.corrupted) }
    }

    private static func columns(_ state: ScheduledMessage.State) -> (String, Date?) {
        switch state {
        case .scheduling: ("scheduling", nil)
        case .scheduled: ("scheduled", nil)
        case .cancelling: ("cancelling", nil)
        case .checking(let since): ("checking", since)
        case .notSent(let reason): ("notSent." + reason.rawValue, nil)
        }
    }

    private static func state(_ name: String, since: Int64?) -> ScheduledMessage.State? {
        switch name {
        case "scheduling": .scheduling
        case "scheduled": .scheduled
        case "cancelling": .cancelling
        case "checking": since.map { .checking(since: date($0)) }
        default: ScheduledMessage.NotSentReason.allCases.first { name == "notSent." + $0.rawValue }.map { .notSent($0) }
        }
    }

    private static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    private static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }

    private func access<T: Sendable>(_ body: @Sendable (DatabasePool) async throws -> T) async throws(HaloError) -> T {
        do { return try await body(database.pool) } catch { throw .storage(.unavailable) }
    }
}
