import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `LifeShareStorePort` over the `life_share_policy` and `life_share_record` tables (docs/data/DATA_MODELS.md, ADR-0029).
/// Only the person's choices and Halo's own send intents are stored, never health data or message content.
public struct LifeShareStore: LifeShareStorePort {
    private let database: HaloDatabase
    private let account: String

    /// - Parameter account: the signed-in user ID; every row is scoped by it.
    public init(database: HaloDatabase, account: UserID) {
        self.database = database
        self.account = account.rawValue
    }

    public func policy() async throws(HaloError) -> LifeSharePolicy {
        let account = account
        let json = try await read { db in
            try String.fetchOne(db, sql: "SELECT policy_json FROM life_share_policy WHERE account = ?", arguments: [account])
        }
        guard let json else { return .default }
        // A policy this build can't read falls back to the defaults, which share nothing automatically.
        return (try? JSONDecoder().decode(LifeSharePolicy.self, from: Data(json.utf8))) ?? .default
    }

    public func save(_ policy: LifeSharePolicy) async throws(HaloError) {
        let account = account
        let json: String
        do { json = String(decoding: try JSONEncoder().encode(policy), as: UTF8.self) } catch { throw .internal(code: "LIFE_POLICY_ENCODING") }
        let stamp = Self.milliseconds(Date())
        try await write { db in
            try db.execute(
                sql: """
                    INSERT INTO life_share_policy (account, policy_json, updated_at) VALUES (?, ?, ?)
                    ON CONFLICT (account) DO UPDATE SET policy_json = excluded.policy_json, updated_at = excluded.updated_at
                    """,
                arguments: [account, json, stamp])
        }
    }

    public func latestRecord(room: RoomID, snapshot: LifeSnapshotID) async throws(HaloError) -> LifeShareRecord? {
        let account = account
        return try await read { db in
            try Row.fetchOne(
                db,
                sql: """
                    SELECT * FROM life_share_record WHERE account = ? AND room_id = ? AND snapshot_id = ?
                    ORDER BY revision DESC LIMIT 1
                    """,
                arguments: [account, room.rawValue, snapshot.rawValue]
            ).flatMap(Self.record)
        }
    }

    public func reserve(_ record: LifeShareRecord) async throws(HaloError) -> Bool {
        let account = account
        return try await write { db in
            try db.execute(
                sql: """
                    INSERT OR IGNORE INTO life_share_record
                      (account, room_id, snapshot_id, revision, fingerprint, sent_at, origin, state)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [account, record.room.rawValue, record.snapshotID.rawValue, record.revision, record.fingerprint,
                            Self.milliseconds(record.sentAt), record.origin.rawValue, record.state.rawValue])
            return db.changesCount > 0
        }
    }

    public func markQueued(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError) {
        let account = account
        try await write { db in
            try db.execute(
                sql: "UPDATE life_share_record SET state = 'queued' WHERE account = ? AND room_id = ? AND snapshot_id = ? AND revision = ?",
                arguments: [account, room.rawValue, snapshot.rawValue, revision])
        }
    }

    public func release(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError) {
        let account = account
        try await write { db in
            try db.execute(
                sql: """
                    DELETE FROM life_share_record
                    WHERE account = ? AND room_id = ? AND snapshot_id = ? AND revision = ? AND state = 'reserved'
                    """,
                arguments: [account, room.rawValue, snapshot.rawValue, revision])
        }
    }

    public func recentRecords(limit: Int) async throws(HaloError) -> [LifeShareRecord] {
        let account = account
        return try await read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM life_share_record WHERE account = ? ORDER BY sent_at DESC, revision DESC LIMIT ?",
                arguments: [account, max(0, limit)]
            ).compactMap(Self.record)
        }
    }

    // MARK: Helpers

    static func record(_ row: Row) -> LifeShareRecord? {
        guard let room = try? RoomID(row["room_id"] as String),
              let snapshot = LifeSnapshotID(rawValue: row["snapshot_id"]),
              let origin = LifeShareOrigin(rawValue: row["origin"]),
              let state = LifeShareRecord.State(rawValue: row["state"])
        else { return nil }
        let sentAt: Int64 = row["sent_at"]
        return LifeShareRecord(room: room, snapshotID: snapshot, revision: row["revision"], fingerprint: row["fingerprint"],
                               sentAt: Date(timeIntervalSince1970: Double(sentAt) / 1000), origin: origin, state: state)
    }

    static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }

    private func read<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws(HaloError) -> T {
        do { return try await database.pool.read(body) } catch { throw .storage(.corrupted) }
    }

    private func write<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws(HaloError) -> T {
        do { return try await database.pool.write(body) } catch { throw .storage(.corrupted) }
    }
}
