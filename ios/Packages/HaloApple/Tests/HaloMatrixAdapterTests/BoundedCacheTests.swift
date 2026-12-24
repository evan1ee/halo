import Testing
@testable import HaloMatrixAdapter

@Suite("Cache of what was read from events")
struct BoundedCacheTests {
    @Test("a full cache forgets the older half, and an entry replaced in place takes no more room")
    func forgetsOlderHalf() {
        var cache = BoundedCache<Int>(capacity: 4)
        for key in 1...4 { cache.insert(key, for: "\(key)") }
        cache.insert(40, for: "4")
        #expect((1...4).map { cache["\($0)"] } == [1, 2, 3, 40])
        cache.insert(5, for: "5")
        #expect((1...5).map { cache["\($0)"] } == [nil, nil, nil, 40, 5])
    }

    @Test("an event read as nothing stays known, unlike one never read")
    func keepsNothing() {
        var cache = BoundedCache<Int?>(capacity: 4)
        cache.insert(nil, for: "read")
        #expect(cache["read"] == .some(nil))
        #expect(cache["never"] == nil)
        cache.removeAll()
        #expect(cache["read"] == nil)
    }
}
