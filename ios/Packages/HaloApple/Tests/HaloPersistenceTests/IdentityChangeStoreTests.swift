import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPersistence

@Suite("IdentityChangeStore")
struct IdentityChangeStoreTests {
    @Test("Changes survive a restart per account and go only when that person is accepted, or the account is removed")
    func keeps() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("halo-identity-\(UUID().uuidString).sqlite").path
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let me = try UserID("@me:x.org"), other = try UserID("@other:x.org"), alice = try UserID("@alice:x.org"), bob = try UserID("@bob:x.org")
        let one = try RoomID("!one:x.org"), two = try RoomID("!two:x.org")
        let first = IdentityChangeStore(database: try HaloDatabase(path: path), account: me)
        try await first.add(alice, in: one)
        try await first.add(alice, in: one)
        try await first.add(alice, in: two)
        try await first.add(bob, in: one)

        let database = try HaloDatabase(path: path)
        let store = IdentityChangeStore(database: database, account: me)
        #expect(try await store.load() == [alice: [one, two], bob: [one]])
        #expect(try await IdentityChangeStore(database: database, account: other).load().isEmpty)
        try await store.remove(alice)
        #expect(try await store.load() == [bob: [one]])
        try await database.deleteAccount(me)
        #expect(try await store.load().isEmpty)
    }
}
