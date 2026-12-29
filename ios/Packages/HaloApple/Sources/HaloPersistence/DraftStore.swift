import Foundation
import GRDB
import HaloDomain
import HaloFoundation

public struct DraftStore: DraftPort {
    private let database: HaloDatabase
    private let account: String
    private let cipher: FieldCipher?
    private let now: @Sendable () -> Date

    /// - Parameter account: the signed-in user ID; every row is scoped by it.
    /// - Parameter cipher: when provided, encrypts `draft.body` at rest using AES-256-GCM.
    public init(
        database: HaloDatabase,
        account: UserID,
        cipher: FieldCipher? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
        self.now = now
    }

    public func draft(for room: RoomID) async throws(HaloError) -> String? {
        do {
            let account = account
            let stored = try await database.pool.read { db in
                try String.fetchOne(db, sql: "SELECT body FROM draft WHERE account = ? AND room_id = ?", arguments: [account, room.rawValue])
            }
            guard let stored else { return nil }
            guard let cipher else { return stored }
            return try cipher.decrypt(stored)
        } catch let error as HaloError {
            throw error
        } catch { throw .storage(.corrupted) }
    }

    public func drafts() async throws(HaloError) -> [RoomID: String] {
        do {
            let account = account
            let rows = try await database.pool.read { db in
                try Row.fetchAll(db, sql: "SELECT room_id, body FROM draft WHERE account = ?", arguments: [account])
                    .map { (room: $0["room_id"] as String, body: $0["body"] as String) }
            }
            var drafts: [RoomID: String] = [:]
            for row in rows {
                guard let room = try? RoomID(row.room) else { continue }
                guard let cipher else { drafts[room] = row.body; continue }
                guard let text = try? cipher.decrypt(row.body) else { continue }  // best-effort: one unreadable draft must not hide the others
                drafts[room] = text
            }
            return drafts
        } catch { throw .storage(.corrupted) }
    }

    public func save(_ text: String, for room: RoomID) async throws(HaloError) {
        do {
            let account = account
            let stamp = Int64((now().timeIntervalSince1970 * 1000).rounded())
            let blank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let payload = if blank { "" } else if let cipher { try cipher.encrypt(text) } else { text }
            try await database.pool.write { db in
                if blank {
                    try db.execute(sql: "DELETE FROM draft WHERE account = ? AND room_id = ?", arguments: [account, room.rawValue])
                } else {
                    try db.execute(
                        sql: """
                            INSERT INTO draft (account, room_id, body, updated_at) VALUES (?, ?, ?, ?)
                            ON CONFLICT (account, room_id) DO UPDATE SET body = excluded.body, updated_at = excluded.updated_at
                            """,
                        arguments: [account, room.rawValue, payload, stamp])
                }
            }
        } catch let error as HaloError {
            throw error
        } catch { throw .storage(.corrupted) }
    }
}
