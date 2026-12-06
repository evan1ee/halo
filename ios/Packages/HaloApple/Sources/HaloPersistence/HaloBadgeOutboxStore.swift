import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `HaloBadgeOutboxPort` over the `halo_badge_outbox` table (ADR-0033). In `halo.sqlite` rather than the search index so adding it
/// needs a migration, not a rebuild of every account's search index. The content can hold a recognition message, so it is
/// encrypted at rest with the account's `FieldCipher`.
public struct HaloBadgeOutboxStore: HaloBadgeOutboxPort {
    private let database: HaloDatabase
    private let account: String
    private let cipher: FieldCipher?

    /// - Parameters:
    ///   - account: the signed-in user ID; every row is scoped by it.
    ///   - cipher: encrypts `content` at rest when provided.
    public init(database: HaloDatabase, account: UserID, cipher: FieldCipher? = nil) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
    }

    public func badgeOutbox() async throws(HaloError) -> [HaloBadgeOutboxEntry] {
        let account = account, cipher = cipher
        return try await read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM halo_badge_outbox WHERE account = ? ORDER BY attempted_at, id", arguments: [account])
                .compactMap { Self.entry($0, cipher: cipher) }  // a row this build can't read is skipped, never sent half-understood
        }
    }

    public func record(_ entry: HaloBadgeOutboxEntry) async throws(HaloError) {
        let account = account
        let plain = String(decoding: entry.outgoing.contentJSON, as: UTF8.self)
        let content = try cipher?.encrypt(plain) ?? plain
        let notify = entry.notify.map(\.rawValue).joined(separator: "\n")
        try await write { db in
            try db.execute(
                sql: """
                    INSERT OR REPLACE INTO halo_badge_outbox
                      (account, id, room_id, type, content, anchor_key, notify, step, event_id, attempted_at, failures, created_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [account, entry.id, entry.room.rawValue, entry.outgoing.type.rawValue, content, entry.anchorKey?.stateKey, notify,
                            entry.step.rawValue, entry.eventID?.rawValue, entry.attemptedAt, entry.failures, entry.createdAt])
        }
    }

    public func removeBadgeOutbox(id: String) async throws(HaloError) {
        let account = account
        try await write { db in try db.execute(sql: "DELETE FROM halo_badge_outbox WHERE account = ? AND id = ?", arguments: [account, id]) }
    }

    private static func entry(_ row: Row, cipher: FieldCipher?) -> HaloBadgeOutboxEntry? {
        guard let room = try? RoomID(row["room_id"]), let type = HaloBadgeEventType(rawValue: row["type"]),
              let step = HaloBadgeOutboxEntry.Step(rawValue: row["step"]) else { return nil }
        let stored: String = row["content"]
        guard let content = cipher == nil ? stored : try? cipher?.decrypt(stored),
              let outgoing = HaloBadgeOutgoing(type: type, contentJSON: Data(content.utf8)) else { return nil }
        let anchorKey: HaloBadgeAnchor.Key?
        if let raw: String = row["anchor_key"] {
            guard let key = HaloBadgeAnchor.Key(stateKey: raw) else { return nil }
            anchorKey = key
        } else {
            anchorKey = nil
        }
        let notify = (row["notify"] as String).split(separator: "\n").compactMap { try? UserID(String($0)) }
        let eventID = (row["event_id"] as String?).flatMap { try? EventID($0) }
        return HaloBadgeOutboxEntry(room: room, outgoing: outgoing, anchorKey: anchorKey, notify: notify, step: step, eventID: eventID,
                                    attemptedAt: row["attempted_at"], failures: row["failures"], createdAt: row["created_at"])
    }

    private func read<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws(HaloError) -> T {
        do { return try await database.pool.read(body) } catch { throw .storage(.corrupted) }
    }

    private func write<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws(HaloError) -> T {
        do { return try await database.pool.write(body) } catch { throw .storage(.corrupted) }
    }
}
