import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("AccountRegistry")
struct AccountRegistryTests {
    private let alice = try! UserID("@alice:a.org")
    private let bob = try! UserID("@bob:b.org")
    private let carol = try! UserID("@carol:a.org")
    private let t0 = Date(timeIntervalSince1970: 1_000)

    private func profile(_ id: UserID, _ database: AccountProfile.Database = .shared, at offset: TimeInterval = 0) -> AccountProfile {
        AccountProfile(id: id, database: database, addedAt: t0.addingTimeInterval(offset))
    }

    @Test("the first account becomes active and uses the shared database; later ones get their own")
    func firstIsActive() {
        var registry = AccountRegistry()
        #expect(registry.databaseForNewAccount() == .shared)
        registry.upsert(profile(alice))
        #expect(registry.activeID == alice)
        #expect(registry.databaseForNewAccount() == .own)
        registry.upsert(profile(bob, .own, at: 1))
        #expect(registry.activeID == alice)
        #expect(registry.profiles.map(\.id) == [alice, bob])
    }

    @Test("upserting a known account updates it in place")
    func upsertUpdates() {
        var registry = AccountRegistry()
        registry.upsert(profile(alice))
        var changed = profile(alice)
        changed.displayName = "Alice"
        registry.upsert(changed)
        #expect(registry.profiles.count == 1)
        #expect(registry.profile(alice)?.displayName == "Alice")
    }

    @Test("removing the active account activates the most recently used other one; removing the last leaves none")
    func removeActive() {
        var registry = AccountRegistry()
        registry.upsert(profile(alice))
        registry.upsert(profile(bob, .own, at: 1))
        registry.upsert(profile(carol, .own, at: 2))
        registry.activate(bob, at: t0.addingTimeInterval(10))
        registry.activate(alice, at: t0.addingTimeInterval(20))
        registry.remove(alice)
        #expect(registry.activeID == bob)
        #expect(registry.others(than: bob).map(\.id) == [carol])
        registry.remove(bob)
        registry.remove(carol)
        #expect(registry.activeID == nil)
        #expect(registry.isEmpty)
    }

    @Test("activating an unknown account changes nothing; a stored active id that isn't a profile falls back to the first")
    func unknownActive() {
        var registry = AccountRegistry()
        registry.upsert(profile(alice))
        registry.activate(bob, at: t0)
        #expect(registry.activeID == alice)
        #expect(AccountRegistry(profiles: [profile(alice)], activeID: bob).activeID == alice)
    }

    @Test("round-trips through JSON")
    func codable() throws {
        var registry = AccountRegistry()
        registry.upsert(AccountProfile(id: alice, storeID: "s1", homeserver: "https://a.org", database: .shared, addedAt: t0, needsSignIn: true))
        let decoded = try JSONDecoder().decode(AccountRegistry.self, from: try JSONEncoder().encode(registry))
        #expect(decoded == registry)
    }
}
