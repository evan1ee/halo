import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPlatform

@Suite("AccountRegistryStore")
struct AccountRegistryStoreTests {
    @Test("saves and loads the registry; an empty or unreadable value is an empty registry")
    func roundTrip() throws {
        let suite = "halo-registry-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AccountRegistryStore(suiteName: suite)
        #expect(store.load().isEmpty)
        var registry = AccountRegistry()
        registry.upsert(AccountProfile(id: try UserID("@a:x.org"), storeID: "s", database: .shared, addedAt: Date(timeIntervalSince1970: 5)))
        store.save(registry)
        #expect(store.load() == registry)
        defaults.set(Data("nope".utf8), forKey: AccountRegistryStore.key)
        #expect(store.load().isEmpty)
    }
}
