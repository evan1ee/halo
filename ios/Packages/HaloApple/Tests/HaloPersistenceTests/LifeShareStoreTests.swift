import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("LifeShareStore")
struct LifeShareStoreTests {
    private let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    private let snapshot = LifeSnapshotID(rawValue: "sleep:2026-12-03")!  // swiftlint:disable:this force_unwrapping

    private func database() throws -> HaloDatabase {
        try HaloDatabase(path: FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString).sqlite").path, observesSuspensionNotifications: false)
    }

    private func record(_ revision: Int, fingerprint: String = "f", at seconds: Double = 0) -> LifeShareRecord {
        LifeShareRecord(room: room, snapshotID: snapshot, revision: revision, fingerprint: fingerprint,
                        sentAt: Date(timeIntervalSince1970: 1_000 + seconds), origin: .manual)
    }

    @Test("the policy defaults, round-trips and is scoped by account")
    func policy() async throws {
        let db = try database()
        let a = LifeShareStore(database: db, account: try UserID("@a:x.org"))
        let b = LifeShareStore(database: db, account: try UserID("@b:x.org"))
        #expect(try await a.policy() == .default)
        var policy = LifeSharePolicy(automaticSharing: true, includesHeartRate: false)
        policy.setRule(RoomLifeRule(blocked: [.recap], automatic: [.sleep]), for: room)
        try await a.save(policy)
        #expect(try await a.policy() == policy)
        #expect(try await b.policy() == .default)
    }

    @Test("a reservation is written once; release removes only reservations")
    func reservations() async throws {
        let store = LifeShareStore(database: try database(), account: try UserID("@a:x.org"))
        #expect(try await store.reserve(record(1)))
        #expect(try await !store.reserve(record(1)))
        #expect(try await store.reserve(record(2, fingerprint: "g", at: 5)))
        #expect(try await store.latestRecord(room: room, snapshot: snapshot)?.revision == 2)
        try await store.release(room: room, snapshot: snapshot, revision: 2)
        #expect(try await store.latestRecord(room: room, snapshot: snapshot)?.revision == 1)
        try await store.markQueued(room: room, snapshot: snapshot, revision: 1)
        try await store.release(room: room, snapshot: snapshot, revision: 1)  // queued: kept
        let kept = try #require(try await store.latestRecord(room: room, snapshot: snapshot))
        #expect(kept.state == .queued && kept.fingerprint == "f" && kept.sentAt == Date(timeIntervalSince1970: 1_000))
    }

    @Test("recent records come newest first, limited")
    func recent() async throws {
        let store = LifeShareStore(database: try database(), account: try UserID("@a:x.org"))
        for revision in 1...4 { _ = try await store.reserve(record(revision, at: Double(revision))) }
        #expect(try await store.recentRecords(limit: 2).map(\.revision) == [4, 3])
    }
}
