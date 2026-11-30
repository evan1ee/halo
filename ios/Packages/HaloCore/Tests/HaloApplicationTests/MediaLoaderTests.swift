import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

@Suite("MediaLoader")
struct MediaLoaderTests {
    private func port(_ items: [String: Int]) -> (FakeMediaPort, [MediaRef]) {
        let port = FakeMediaPort()
        var refs: [MediaRef] = []
        for (name, size) in items.sorted(by: { $0.key < $1.key }) {
            let ref = MediaRef(token: name)
            port.add(ref, data: Data(count: size))
            refs.append(ref)
        }
        return (port, refs)
    }

    @Test("the second request for the same thumbnail comes from the cache")
    func caches() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        let first = try await loader.thumbnail(refs[0], width: 64, height: 64)
        let second = try await loader.thumbnail(refs[0], width: 64, height: 64)
        #expect(first == second)
        #expect(port.thumbnailCalls == 1)
        _ = try await loader.thumbnail(refs[0], width: 128, height: 128)  // another size is another entry
        #expect(port.thumbnailCalls == 2)
    }

    @Test("concurrent requests for one thumbnail share a single download")
    func dedupes() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        let ref = refs[0]
        try await withThrowingTaskGroup(of: Data.self) { group in
            for _ in 0..<8 { group.addTask { try await loader.thumbnail(ref, width: 64, height: 64) } }
            for try await _ in group {}
        }
        #expect(port.thumbnailCalls == 1)
    }

    @Test("the least recently used entries are evicted when the byte limit is exceeded")
    func evicts() async throws {
        let (port, refs) = port(["a": 40, "b": 40, "c": 40])
        let loader = MediaLoader(port: port, byteLimit: 100)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        _ = try await loader.thumbnail(refs[1], width: 1, height: 1)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)  // a is now the most recent
        _ = try await loader.thumbnail(refs[2], width: 1, height: 1)  // evicts b
        #expect(port.thumbnailCalls == 3)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        #expect(port.thumbnailCalls == 3)  // a survived
        _ = try await loader.thumbnail(refs[1], width: 1, height: 1)
        #expect(port.thumbnailCalls == 4)  // b was evicted
    }

    @Test("a failed download is reported and not cached, so a retry downloads again")
    func failures() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        port.failNext(with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await loader.thumbnail(refs[0], width: 1, height: 1) }
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        #expect(port.thumbnailCalls == 2)
        await #expect(throws: HaloError.notFound) { try await loader.thumbnail(MediaRef(token: "gone"), width: 1, height: 1) }
    }

    @Test("clearCache drops cached thumbnails so the next load fetches again")
    func clearsCache() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        _ = try await loader.thumbnail(refs[0], width: 64, height: 64)
        #expect(port.thumbnailCalls == 1)
        loader.clearCache()
        _ = try await loader.thumbnail(refs[0], width: 64, height: 64)
        #expect(port.thumbnailCalls == 2)
    }

    @Test("a loaded thumbnail can be read without waiting, only at the size it was loaded with")
    func peeksSynchronously() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        #expect(loader.cachedThumbnail(refs[0], width: 96, height: 96) == nil)
        let loaded = try await loader.thumbnail(refs[0], width: 96, height: 96)
        #expect(loader.cachedThumbnail(refs[0], width: 96, height: 96) == loaded)
        #expect(loader.cachedThumbnail(refs[0], width: 600, height: 600) == nil)
        #expect(loader.cachedContentData(refs[0]) == nil)
        let content = try await loader.cachedContent(refs[0])
        #expect(loader.cachedContentData(refs[0]) == content)
        #expect(port.thumbnailCalls == 1)
    }

    @Test("clearCache empties the synchronous peek too")
    func clearEmptiesPeek() async throws {
        let (port, refs) = port(["a": 10])
        let loader = MediaLoader(port: port)
        _ = try await loader.thumbnail(refs[0], width: 96, height: 96)
        loader.clearCache()
        #expect(loader.cachedThumbnail(refs[0], width: 96, height: 96) == nil)
    }

    @Test("alias lets every loaded size of the old reference answer for the new one, without loading")
    func aliases() async throws {
        let (port, refs) = port(["a": 10, "b": 20])
        let loader = MediaLoader(port: port)
        let old = refs[0]
        let new = MediaRef(token: "confirmed")
        let small = try await loader.thumbnail(old, width: 96, height: 96)
        let big = try await loader.thumbnail(old, width: 600, height: 600)
        let content = try await loader.cachedContent(old)
        loader.alias(old, as: new)
        #expect(loader.cachedThumbnail(new, width: 96, height: 96) == small)
        #expect(loader.cachedThumbnail(new, width: 600, height: 600) == big)
        #expect(loader.cachedContentData(new) == content)
        #expect(loader.cachedThumbnail(old, width: 96, height: 96) == small)  // the old entry stays until evicted
        #expect(port.thumbnailCalls == 2)
        // An entry the new reference already has is kept; an old reference never loaded does nothing.
        let other = refs[1]
        let existing = try await loader.thumbnail(other, width: 96, height: 96)
        loader.alias(old, as: other)
        #expect(loader.cachedThumbnail(other, width: 96, height: 96) == existing)
        loader.alias(MediaRef(token: "never"), as: MediaRef(token: "nothing"))
        #expect(loader.cachedThumbnail(MediaRef(token: "nothing"), width: 96, height: 96) == nil)
    }

    @Test("aliased entries count against the byte limit and are evicted least recently used first")
    func aliasRespectsLimit() async throws {
        let (port, refs) = port(["a": 40])
        let loader = MediaLoader(port: port, byteLimit: 100)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        loader.alias(refs[0], as: MediaRef(token: "x"))  // 80 bytes
        loader.alias(refs[0], as: MediaRef(token: "y"))  // 120 > 100: evicts the oldest, the original
        #expect(loader.cachedThumbnail(refs[0], width: 1, height: 1) == nil)
        #expect(loader.cachedThumbnail(MediaRef(token: "x"), width: 1, height: 1) != nil)
        #expect(loader.cachedThumbnail(MediaRef(token: "y"), width: 1, height: 1) != nil)
    }

    @Test("a peek counts as a use, so a picture on screen survives eviction")
    func peekTouches() async throws {
        let (port, refs) = port(["a": 40, "b": 40, "c": 40])
        let loader = MediaLoader(port: port, byteLimit: 100)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        _ = try await loader.thumbnail(refs[1], width: 1, height: 1)
        _ = loader.cachedThumbnail(refs[0], width: 1, height: 1)  // a is now the most recent
        _ = try await loader.thumbnail(refs[2], width: 1, height: 1)  // evicts b
        #expect(loader.cachedThumbnail(refs[0], width: 1, height: 1) != nil)
        #expect(loader.cachedThumbnail(refs[1], width: 1, height: 1) == nil)
    }

    @Test("nothing is cached above the byte limit")
    func oversize() async throws {
        let (port, refs) = port(["a": 200])
        let loader = MediaLoader(port: port, byteLimit: 100)
        _ = try await loader.thumbnail(refs[0], width: 1, height: 1)
        #expect(loader.cachedThumbnail(refs[0], width: 1, height: 1) == nil)
    }

    @Test("a download that started before clearCache is not stored after it (another account's picture)")
    func clearDuringLoadDropsResult() async throws {
        let port = GatedThumbnailPort()
        let loader = MediaLoader(port: port)
        let ref = MediaRef(token: "a")
        let load = Task { try await loader.thumbnail(ref, width: 64, height: 64) }
        await port.waitUntilRequested()
        loader.clearCache()
        port.release(Data(count: 10))
        _ = try await load.value
        #expect(loader.cachedThumbnail(ref, width: 64, height: 64) == nil)
        port.answerNext(Data(count: 10))
        _ = try await loader.thumbnail(ref, width: 64, height: 64)  // a new download, not the old one joined
        #expect(port.calls == 2)
    }
}

/// A `MediaPort` whose first thumbnail download waits until the test releases it.
private final class GatedThumbnailPort: MediaPort, Sendable {
    private struct State {
        var calls = 0
        var gate: CheckedContinuation<Data, Never>?
        var requested: CheckedContinuation<Void, Never>?
        var wasRequested = false
        var next: Data?
    }
    private let state = Mutex(State())

    var calls: Int { state.withLock { $0.calls } }

    func waitUntilRequested() async {
        await withCheckedContinuation { (waiter: CheckedContinuation<Void, Never>) in
            let ready = state.withLock { state -> Bool in
                if state.wasRequested { return true }
                state.requested = waiter
                return false
            }
            if ready { waiter.resume() }
        }
    }

    func release(_ data: Data) { state.withLock { state in let gate = state.gate; state.gate = nil; return gate }?.resume(returning: data) }
    func answerNext(_ data: Data) { state.withLock { $0.next = data } }

    func thumbnail(_ ref: MediaRef, width: Int, height: Int) async throws(HaloError) -> Data {
        if let next = state.withLock({ state -> Data? in state.calls += 1; return state.next }) { return next }
        return await withCheckedContinuation { (gate: CheckedContinuation<Data, Never>) in
            let requested = state.withLock { state -> CheckedContinuation<Void, Never>? in
                state.gate = gate
                state.wasRequested = true
                let waiter = state.requested
                state.requested = nil
                return waiter
            }
            requested?.resume()
        }
    }

    func content(_ ref: MediaRef) async throws(HaloError) -> Data { throw .notFound }
    func file(_ ref: MediaRef, name: String, mimeType: String?, in directory: URL) async throws(HaloError) -> URL { throw .notFound }
}
