import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `CoinOutboxPort` over the `coin_outbox` table of `halo.sqlite` (ADR-0032). Not in the search index: that file is deleted and
/// filled again whenever it is damaged or cleared, and a coordinator that forgets an entry it has sent writes a second one at the
/// same position, which freezes the ledger. For the same reason nothing here answers "no entry" when it can't tell: it throws, and
/// `CoinService` then sends nothing. Rows of a room that was left stay until sign-out, so rejoining can't fork the ledger either.
public actor CoinOutboxStore: CoinOutboxPort {
    private let database: HaloDatabase?
    private let account: String
    private let cipher: FieldCipher?
    private let index: SearchIndexStore?
    private var hasMoved = false
    private var moving: Task<Void, any Error>?

    private struct Stored: Sendable {
        let seq: Int64, hash: String, type: String, content: String, sentAt: Int64
    }

    /// - Parameters:
    ///   - database: nil when it couldn't be opened; every call then throws `.storage(.unavailable)`.
    ///   - account: the signed-in user ID; every row is scoped by it.
    ///   - cipher: encrypts `content` (amounts and accounts) at rest when provided.
    ///   - index: the account's search index, which held the outbox in earlier versions; its entries move here once.
    public init(database: HaloDatabase?, account: UserID, cipher: FieldCipher? = nil, movingFrom index: SearchIndexStore? = nil) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
        self.index = index
    }

    /// Takes over what an earlier version kept in the search index. Every other call does this first, so while the index can't be
    /// opened (a locked phone) they all throw: an entry may still be in there.
    public func moveFromSearchIndex() async throws(HaloError) {
        guard !hasMoved else { return }
        guard let index else { return hasMoved = true }
        // One move for all callers: a second one could bring back an entry that was removed in between.
        let task = moving ?? Task { try await index.handOverCoinOutbox { entries in try await self.keep(entries) } }
        moving = task
        do {
            try await task.value
            hasMoved = true
        } catch {
            if moving == task { moving = nil }
            throw error as? HaloError ?? .storage(.unavailable)
        }
    }

    public func outbox(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinOutboxEntry? {
        try await moveFromSearchIndex()
        let account = account
        let stored: Stored? = try await access { pool in
            try await pool.read { db in
                try Row.fetchOne(db, sql: "SELECT seq, hash, type, content, sent_at FROM coin_outbox WHERE account = ? AND room_id = ? AND ledger_id = ?",
                                 arguments: [account, room.rawValue, ledger.rawValue])
                    .map { Stored(seq: $0["seq"], hash: $0["hash"], type: $0["type"], content: $0["content"], sentAt: $0["sent_at"]) }
            }
        }
        guard let stored else { return nil }
        let content = try cipher?.decrypt(stored.content) ?? stored.content
        guard let type = CoinEventType(rawValue: stored.type), let outgoing = CoinOutgoing(type: type, contentJSON: Data(content.utf8)) else {
            throw .storage(.corrupted)
        }
        return CoinOutboxEntry(room: room, ledger: ledger, seq: stored.seq, hash: stored.hash, outgoing: outgoing, sentAt: stored.sentAt)
    }

    public func record(_ entry: CoinOutboxEntry) async throws(HaloError) {
        try await moveFromSearchIndex()
        try await insert([entry], verb: "INSERT OR REPLACE")
    }

    public func removeOutbox(ledger: EventID, in room: RoomID) async throws(HaloError) {
        try await moveFromSearchIndex()
        let account = account
        try await access { pool in
            try await pool.write { db in
                try db.execute(sql: "DELETE FROM coin_outbox WHERE account = ? AND room_id = ? AND ledger_id = ?",
                               arguments: [account, room.rawValue, ledger.rawValue])
            }
        }
    }

    /// Entries from the search index. One that is already here came from a move that was interrupted, and is the same.
    private func keep(_ entries: [CoinOutboxEntry]) async throws(HaloError) { try await insert(entries, verb: "INSERT OR IGNORE") }

    private func insert(_ entries: [CoinOutboxEntry], verb: String) async throws(HaloError) {
        var rows: [StatementArguments] = []
        for entry in entries {
            let plain = String(decoding: entry.outgoing.contentJSON, as: UTF8.self)
            let content = try cipher?.encrypt(plain) ?? plain
            rows.append([account, entry.room.rawValue, entry.ledger.rawValue, entry.seq, entry.hash, entry.outgoing.type.rawValue, content, entry.sentAt])
        }
        let values = rows
        try await access { pool in
            try await pool.write { db in
                for arguments in values {
                    try db.execute(
                        sql: "\(verb) INTO coin_outbox (account, room_id, ledger_id, seq, hash, type, content, sent_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                        arguments: arguments)
                }
            }
        }
    }

    private func access<T: Sendable>(_ body: @Sendable (DatabasePool) async throws -> T) async throws(HaloError) -> T {
        guard let database else { throw .storage(.unavailable) }
        do { return try await body(database.pool) } catch { throw .storage(.unavailable) }
    }
}
