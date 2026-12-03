import HaloDomain
import HaloFoundation
import Testing
@testable import HaloApplication

@Suite("WarmAccounts")
struct WarmAccountsTests {
    private let ids = (0..<5).map { try! UserID("@u\($0):x.org") }

    @Test("keeps the three most recently used and closes the least recently used beyond them (Q-MA-2)")
    func limit() {
        var warm = WarmAccounts()
        #expect(warm.use(ids[0]).isEmpty)
        #expect(warm.use(ids[1]).isEmpty)
        #expect(warm.use(ids[2]).isEmpty)
        #expect(warm.use(ids[0]).isEmpty)  // reuse moves it to the front
        #expect(warm.order == [ids[0], ids[2], ids[1]])
        #expect(warm.use(ids[3]) == [ids[1]])
        #expect(warm.order == [ids[3], ids[0], ids[2]])
    }

    @Test("a removed account frees its place; a limit below one keeps one")
    func removeAndMinimum() {
        var warm = WarmAccounts()
        _ = warm.use(ids[0]); _ = warm.use(ids[1])
        warm.remove(ids[0])
        #expect(!warm.contains(ids[0]))
        var single = WarmAccounts(limit: 0)
        _ = single.use(ids[0])
        #expect(single.use(ids[1]) == [ids[0]])
    }
}
