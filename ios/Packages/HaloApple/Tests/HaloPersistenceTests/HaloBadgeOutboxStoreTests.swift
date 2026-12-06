import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("HaloBadgeOutboxStore")
struct HaloBadgeOutboxStoreTests {
    // swiftlint:disable force_try
    private let room = try! RoomID("!r:x.org")
    private let bob = try! UserID("@bob:x.org")
    private let carol = try! UserID("@carol:y.org")
    // swiftlint:enable force_try

    private func database() throws -> HaloDatabase {
        try HaloDatabase(path: FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString).sqlite").path,
                         observesSuspensionNotifications: false)
    }

    private func awardEntry(step: HaloBadgeOutboxEntry.Step = .send, eventID: EventID? = nil) throws -> HaloBadgeOutboxEntry {
        let award = HaloBadgeAward(awardID: "award_one", badgeID: "badge_night", definition: try EventID("$def"), recipients: [bob, carol],
                                   message: "A private thank-you")
        return HaloBadgeOutboxEntry(room: room, outgoing: try HaloBadgeWire.award(award, salt: "salt_abcdefgh"), anchorKey: .award(awardID: "award_one"),
                                    notify: [bob, carol], step: step, eventID: eventID, attemptedAt: 7)
    }

    @Test("an entry round-trips, is replaced by id, and is removed")
    func roundTrip() async throws {
        let store = HaloBadgeOutboxStore(database: try database(), account: try UserID("@alice:x.org"))
        let entry = try awardEntry()
        try await store.record(entry)
        #expect(try await store.badgeOutbox() == [entry])
        let advanced = try awardEntry(step: .anchor, eventID: try EventID("$award"))
        try await store.record(advanced)
        #expect(try await store.badgeOutbox() == [advanced])
        try await store.removeBadgeOutbox(id: entry.id)
        #expect(try await store.badgeOutbox().isEmpty)
    }

    @Test("a response without an anchor round-trips")
    func response() async throws {
        let store = HaloBadgeOutboxStore(database: try database(), account: try UserID("@bob:x.org"))
        let outgoing = try HaloBadgeWire.response(HaloBadgeResponse(award: try EventID("$award"), answer: .accept, opID: "op_abcdefgh"))
        let entry = HaloBadgeOutboxEntry(room: room, outgoing: outgoing, anchorKey: nil, notify: [], attemptedAt: 1)
        try await store.record(entry)
        #expect(try await store.badgeOutbox() == [entry])
    }

    @Test("entries are scoped by account and the message is encrypted at rest")
    func scopedAndEncrypted() async throws {
        let db = try database()
        let cipher = try FieldCipher(keyData: Data(repeating: 7, count: FieldCipher.keyByteCount))
        let alice = HaloBadgeOutboxStore(database: db, account: try UserID("@alice:x.org"), cipher: cipher)
        let dan = HaloBadgeOutboxStore(database: db, account: try UserID("@dan:x.org"), cipher: cipher)
        let entry = try awardEntry()
        try await alice.record(entry)
        #expect(try await alice.badgeOutbox() == [entry])
        #expect(try await dan.badgeOutbox().isEmpty)
        let stored = try await db.pool.read { try String.fetchOne($0, sql: "SELECT content FROM halo_badge_outbox") }
        #expect(stored?.hasPrefix(FieldCipher.versionPrefix) == true)
        #expect(stored?.contains("private thank-you") == false)
    }
}
