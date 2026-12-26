import CryptoKit
import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("ScheduledMessageStore")
struct ScheduledMessageStoreTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000.1234)

    private func database() throws -> HaloDatabase {
        try HaloDatabase(path: FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString).sqlite").path, observesSuspensionNotifications: false)
    }

    private func cipher() throws -> FieldCipher { try FieldCipher(keyData: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    private func message(_ state: ScheduledMessage.State = .scheduled, in delay: TimeInterval = 3_600.0567) throws -> ScheduledMessage {
        ScheduledMessage(
            room: try RoomID("!r:x.org"), text: "Hi @Bob", mentions: [Mention(user: try UserID("@bob:x.org"), name: "Bob")], replyTo: try EventID("$e"),
            replyToSender: try UserID("@ann:x.org"), isEncrypted: true, sendAt: base.addingTimeInterval(delay), requestedAt: base, delayID: "d1", state: state)
    }

    @Test("every state comes back as it was, with the same delay to the millisecond")
    func roundTrip() async throws {
        let store = ScheduledMessageStore(database: try database(), account: try UserID("@a:x.org"), cipher: try cipher())
        let states: [ScheduledMessage.State] = [.scheduling, .scheduled, .cancelling, .checking(since: Date(timeIntervalSince1970: 1_800_000_005))]
            + ScheduledMessage.NotSentReason.allCases.map { .notSent($0) }
        for (offset, state) in states.enumerated() {
            let message = try message(state, in: Double(offset) + 60.0567)
            try await store.save(message)
            let kept = try #require(try await store.all().last)
            #expect(kept == message && kept.delayMilliseconds == message.delayMilliseconds)
        }
        let all = try await store.all()
        #expect(all.count == states.count && all == all.sorted { $0.sendAt < $1.sendAt })
        try await store.remove(all[0].id)
        #expect(try await store.all() == Array(all.dropFirst()))
    }

    @Test("the message is encrypted on disk; with another key reading fails instead of forgetting it")
    func encrypted() async throws {
        let database = try database(), account = try UserID("@a:x.org")
        try await ScheduledMessageStore(database: database, account: account, cipher: try cipher()).save(try message())
        let content = try await database.pool.read { try String.fetchOne($0, sql: "SELECT content FROM scheduled_message") }
        #expect(content?.hasPrefix(FieldCipher.versionPrefix) == true)
        let other = ScheduledMessageStore(database: database, account: account, cipher: try cipher())
        await #expect(throws: HaloError.self) { try await other.all() }
    }

    @Test("the server's limits are kept per account and forgotten with it")
    func limits() async throws {
        let database = try database(), cipher = try cipher(), alice = try UserID("@a:x.org"), limits = ScheduledSendLimits(maximumDelay: 86_400, maximumWaiting: 7)
        let store = ScheduledMessageStore(database: database, account: alice, cipher: cipher)
        #expect(try await store.knownLimits() == nil)
        try await store.keepLimits(limits)
        try await store.keepLimits(limits)
        #expect(try await store.knownLimits() == limits)
        #expect(try await ScheduledMessageStore(database: database, account: try UserID("@b:x.org"), cipher: cipher).knownLimits() == nil)
        try await store.keepLimits(nil)
        #expect(try await store.knownLimits() == nil)
        try await store.keepLimits(limits)
        try await database.deleteAccount(alice)
        #expect(try await store.knownLimits() == nil)
    }

    @Test("accounts sharing the file never see each other's, and deleting one keeps the other's (ADR-0031)")
    func accounts() async throws {
        let database = try database(), cipher = try cipher(), alice = try UserID("@a:x.org"), bob = try UserID("@b:x.org"), message = try message()
        let first = ScheduledMessageStore(database: database, account: alice, cipher: cipher), second = ScheduledMessageStore(database: database, account: bob, cipher: cipher)
        try await first.save(message)
        #expect(try await second.all().isEmpty)
        try await second.save(message)
        try await database.deleteAccount(alice)
        #expect(try await first.all().isEmpty)
        #expect(try await second.all() == [message])
    }
}
