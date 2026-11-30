import Foundation
import HaloDomain
import HaloFoundation
import Testing

@testable import HaloMatrixAdapter

@Suite("SearchHistoryClients (F-03)", .timeLimit(.minutes(1)))
struct SearchHistoryClientsTests {
    @Test("a value is returned only for the generation it was stored for")
    func generationGuard() {
        var cache = GenerationCache<String>()
        cache.store("client", for: 3)
        let same = cache.value(for: 3)
        let other = cache.value(for: 4)
        // A client of an older generation never comes back, not even when that generation is asked for again.
        let again = cache.value(for: 3)
        #expect(same == "client")
        #expect(other == nil)
        #expect(again == nil)
    }

    @Test("sign-out discards the client of that generation and older ones, not a newer one")
    func discard() {
        var cache = GenerationCache<String>()
        cache.store("old", for: 2)
        let dropped = cache.discard(upTo: 2)
        let gone = cache.value(for: 2)
        #expect(dropped)
        #expect(gone == nil)

        cache.store("newer", for: 5)
        let kept = cache.discard(upTo: 4)
        let value = cache.value(for: 5)
        #expect(!kept)
        #expect(value == "newer")
    }

    @Test("drop clears the cache")
    func clear() {
        var cache = GenerationCache<Int>()
        cache.store(1, for: 1)
        cache.clear()
        let value = cache.value(for: 1)
        #expect(value == nil)
    }

    @Test("pruning clears the directory when no cache is known, and keeps only the most recent one")
    func pruning() {
        let a = URL(fileURLWithPath: "/c/a"), b = URL(fileURLWithPath: "/c/b"), c = URL(fileURLWithPath: "/c/c")
        #expect(SearchHistoryClients.pruning([]) == .init(keep: [], remove: [], clearsDirectory: true))
        #expect(SearchHistoryClients.pruning([a]) == .init(keep: [a], remove: [], clearsDirectory: false))
        #expect(SearchHistoryClients.pruning([a, b, c]) == .init(keep: [c], remove: [a, b], clearsDirectory: false))
    }

    @Test("without a signed-in session no client is built, and dropping is harmless")
    func signedOut() async {
        let session = MatrixSessionPort(
            baseDirectory: FileManager.default.temporaryDirectory, initialisePlatform: { _ throws(HaloError) in })
        let history = SearchHistoryClients()
        await history.drop()
        await history.discard(upTo: 1)
        do {
            _ = try await history.client(from: session)
            Issue.record("expected .unauthorized")
        } catch { #expect(error == .unauthorized(soft: false)) }
    }
}
