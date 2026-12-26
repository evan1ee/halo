import CryptoKit
import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("MessageReminderStore")
struct MessageReminderStoreTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func database() throws -> HaloDatabase {
        try HaloDatabase(path: FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString).sqlite").path, observesSuspensionNotifications: false)
    }

    private func cipher() throws -> FieldCipher { try FieldCipher(keyData: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    private func reminder(_ event: String, in delay: TimeInterval, thread: String? = nil) throws -> MessageReminder {
        MessageReminder(room: try RoomID("!r:x.org"), event: try EventID(event), threadRoot: try thread.map { try EventID($0) }, senderName: "Ann",
                        preview: "Call the plumber", fireAt: base.addingTimeInterval(delay), createdAt: base)
    }

    @Test("reminders come back soonest first, one per message, and removing one leaves the others")
    func roundTrip() async throws {
        let store = MessageReminderStore(database: try database(), account: try UserID("@a:x.org"), cipher: try cipher())
        let later = try reminder("$later", in: 60, thread: "$root"), sooner = try reminder("$sooner", in: 30)
        try await store.save(later)
        try await store.save(sooner)
        #expect(try await store.all() == [sooner, later])
        let moved = sooner.moved(to: base.addingTimeInterval(90))
        try await store.save(moved)
        #expect(try await store.all() == [later, moved])
        try await store.remove(event: later.event, in: later.room)
        #expect(try await store.all() == [moved])
    }

    @Test("what the message said is encrypted on disk, unreadable with another key, and not kept without one")
    func encrypted() async throws {
        let database = try database(), account = try UserID("@a:x.org"), reminder = try reminder("$e", in: 30)
        try await MessageReminderStore(database: database, account: account, cipher: try cipher()).save(reminder)
        let columns = try await database.pool.read { try String.fetchAll($0, sql: "SELECT sender_name FROM message_reminder UNION ALL SELECT preview FROM message_reminder") }
        #expect(columns.count == 2 && columns.allSatisfy { $0.hasPrefix(FieldCipher.versionPrefix) })
        #expect(try await MessageReminderStore(database: database, account: account, cipher: try cipher()).all() == [reminder.withoutContent()])

        let keyless = MessageReminderStore(database: try self.database(), account: account, cipher: nil)
        try await keyless.save(reminder)
        #expect(try await keyless.all() == [reminder.withoutContent()])
    }

    @Test("accounts sharing the file never see each other's, and deleting one keeps the other's (ADR-0031)")
    func accounts() async throws {
        let database = try database(), cipher = try cipher(), alice = try UserID("@a:x.org"), bob = try UserID("@b:x.org")
        let first = MessageReminderStore(database: database, account: alice, cipher: cipher), second = MessageReminderStore(database: database, account: bob, cipher: cipher)
        let reminder = try reminder("$e", in: 30)
        try await first.save(reminder)
        #expect(try await second.all().isEmpty)
        try await second.save(reminder)
        try await database.deleteAccount(alice)
        #expect(try await first.all().isEmpty)
        #expect(try await second.all() == [reminder])
    }
}
