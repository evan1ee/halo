import CryptoKit
import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("VoiceTranscriptStore")
struct VoiceTranscriptStoreTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)
    private let words = VoiceTranscript(language: "en-US", segments: [.init(text: "Dinner", start: 0), .init(text: " on Friday?", start: 0.62)])

    private func database() throws -> HaloDatabase {
        try HaloDatabase(path: FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString).sqlite").path, observesSuspensionNotifications: false)
    }

    private func cipher() throws -> FieldCipher { try FieldCipher(keyData: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    @Test("transcripts come back as they were made and go by message, chat and age")
    func roundTrip() async throws {
        let store = VoiceTranscriptStore(database: try database(), account: try UserID("@a:x.org"), cipher: try cipher())
        let room = try RoomID("!r:x.org"), other = try RoomID("!o:x.org"), first = try EventID("$1"), second = try EventID("$2")
        try await store.save(words, for: first, in: room, audio: nil, at: base)
        try await store.save(words, for: second, in: room, audio: nil, at: base.addingTimeInterval(60))
        try await store.save(words, for: first, in: other, audio: nil, at: base.addingTimeInterval(60))
        #expect(try await store.transcript(for: first, in: room) == words)
        #expect(try await store.all().filter { $0.transcript == words }.count == 3)
        try await store.removeAll(before: base.addingTimeInterval(1))
        #expect(try await store.transcript(for: first, in: room) == nil)
        try await store.remove([second], in: room)
        #expect(try await store.transcript(for: second, in: room) == nil)
        #expect(try await store.transcript(for: first, in: other) == words)
        try await store.removeAll(in: other)
        #expect(try await store.transcript(for: first, in: other) == nil)
    }

    @Test("what was said is encrypted on disk, unreadable with another key, and not kept without one")
    func encrypted() async throws {
        let database = try database(), account = try UserID("@a:x.org"), room = try RoomID("!r:x.org"), event = try EventID("$1")
        try await VoiceTranscriptStore(database: database, account: account, cipher: try cipher()).save(words, for: event, in: room, audio: nil, at: base)
        let stored = try await database.pool.read { try String.fetchAll($0, sql: "SELECT content FROM voice_transcript") }
        #expect(stored.count == 1 && stored.allSatisfy { $0.hasPrefix(FieldCipher.versionPrefix) })
        #expect(try await VoiceTranscriptStore(database: database, account: account, cipher: try cipher()).transcript(for: event, in: room) == nil)
        #expect(try await VoiceTranscriptStore(database: database, account: account, cipher: try cipher()).all().isEmpty)

        let empty = try self.database()
        try await VoiceTranscriptStore(database: empty, account: account, cipher: nil).save(words, for: event, in: room, audio: nil, at: base)
        #expect(try await empty.pool.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM voice_transcript") } == 0)
    }

    @Test("accounts sharing the file never see each other's, and deleting one keeps the other's (ADR-0031)")
    func accounts() async throws {
        let database = try database(), cipher = try cipher(), alice = try UserID("@a:x.org"), bob = try UserID("@b:x.org")
        let first = VoiceTranscriptStore(database: database, account: alice, cipher: cipher), second = VoiceTranscriptStore(database: database, account: bob, cipher: cipher)
        let room = try RoomID("!r:x.org"), event = try EventID("$1")
        try await first.save(words, for: event, in: room, audio: nil, at: base)
        #expect(try await second.transcript(for: event, in: room) == nil)
        #expect(try await second.all().isEmpty)
        try await second.save(words, for: event, in: room, audio: nil, at: base)
        try await database.deleteAccount(alice)
        #expect(try await first.transcript(for: event, in: room) == nil)
        #expect(try await second.transcript(for: event, in: room) == words)
        try await second.removeAll()
        #expect(try await second.transcript(for: event, in: room) == nil)
    }
}
