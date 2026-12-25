import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `IdentityChangeStorePort` over the `identity_change` table of `halo.sqlite`.
public final class IdentityChangeStore: IdentityChangeStorePort {
    private let database: HaloDatabase
    private let account: String

    public init(database: HaloDatabase, account: UserID) {
        self.database = database
        self.account = account.rawValue
    }

    public func load() async throws(HaloError) -> [UserID: Set<RoomID>] {
        let account = account
        do {
            return try await database.pool.read { db in
                var changes: [UserID: Set<RoomID>] = [:]
                for row in try Row.fetchAll(db, sql: "SELECT user_id, room_id FROM identity_change WHERE account = ?", arguments: [account]) {
                    guard let user = try? UserID(row["user_id"]), let room = try? RoomID(row["room_id"]) else { continue }
                    changes[user, default: []].insert(room)
                }
                return changes
            }
        } catch { throw .storage(.unavailable) }
    }

    public func add(_ user: UserID, in room: RoomID) async throws(HaloError) {
        try await write("INSERT OR IGNORE INTO identity_change (account, user_id, room_id) VALUES (?, ?, ?)", [account, user.rawValue, room.rawValue])
    }

    public func remove(_ user: UserID) async throws(HaloError) {
        try await write("DELETE FROM identity_change WHERE account = ? AND user_id = ?", [account, user.rawValue])
    }

    private func write(_ sql: String, _ arguments: StatementArguments) async throws(HaloError) {
        do { try await database.pool.write { try $0.execute(sql: sql, arguments: arguments) } } catch { throw .storage(.unavailable) }
    }
}
