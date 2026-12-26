import Foundation
import GRDB
import HaloDomain
import HaloFoundation

/// `VoiceTranscriptPort` over the `voice_transcript` table of `halo.sqlite`. What was said is kept encrypted, or not at all when
/// there is no key.
public struct VoiceTranscriptStore: VoiceTranscriptPort {
    private let database: HaloDatabase
    private let account: String
    private let cipher: FieldCipher?

    /// - Parameter account: the signed-in user ID; every row is scoped by it.
    public init(database: HaloDatabase, account: UserID, cipher: FieldCipher?) {
        self.database = database
        self.account = account.rawValue
        self.cipher = cipher
    }

    public func transcript(for event: EventID, in room: RoomID) async throws(HaloError) -> VoiceTranscript? {
        guard let cipher else { return nil }
        let account = account
        let content: String? = try await access { pool in
            try await pool.read { db in
                try String.fetchOne(db, sql: "SELECT content FROM voice_transcript WHERE account = ? AND room_id = ? AND event_id = ?",
                                    arguments: [account, room.rawValue, event.rawValue])
            }
        }
        // Another key or another shape: made again.
        guard let content, let text = try? cipher.decrypt(content) else { return nil }
        return try? JSONDecoder().decode(VoiceTranscript.self, from: Data(text.utf8))
    }

    public func save(_ transcript: VoiceTranscript, for event: EventID, in room: RoomID, at date: Date) async throws(HaloError) {
        guard let cipher else { return }
        let json: Data
        do { json = try JSONEncoder().encode(transcript) } catch { throw .internal(code: "TRANSCRIPT_ENCODE") }
        let content = try cipher.encrypt(String(decoding: json, as: UTF8.self))
        try await write("INSERT OR REPLACE INTO voice_transcript (account, room_id, event_id, content, created_at) VALUES (?, ?, ?, ?, ?)",
                        [account, room.rawValue, event.rawValue, content, Self.milliseconds(date)])
    }

    public func remove(_ events: Set<EventID>, in room: RoomID) async throws(HaloError) {
        let account = account
        try await access { pool in
            try await pool.write { db in
                for event in events {
                    try db.execute(sql: "DELETE FROM voice_transcript WHERE account = ? AND room_id = ? AND event_id = ?",
                                   arguments: [account, room.rawValue, event.rawValue])
                }
            }
        }
    }

    public func removeAll(in room: RoomID) async throws(HaloError) {
        try await write("DELETE FROM voice_transcript WHERE account = ? AND room_id = ?", [account, room.rawValue])
    }

    public func removeAll() async throws(HaloError) { try await write("DELETE FROM voice_transcript WHERE account = ?", [account]) }

    public func removeAll(before date: Date) async throws(HaloError) {
        try await write("DELETE FROM voice_transcript WHERE account = ? AND created_at < ?", [account, Self.milliseconds(date)])
    }

    private static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }

    private func write(_ sql: String, _ arguments: StatementArguments) async throws(HaloError) {
        try await access { pool in try await pool.write { try $0.execute(sql: sql, arguments: arguments) } }
    }

    private func access<T: Sendable>(_ body: @Sendable (DatabasePool) async throws -> T) async throws(HaloError) -> T {
        do { return try await body(database.pool) } catch { throw .storage(.unavailable) }
    }
}
