import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Synchronization
import Testing

/// A room's background is the person's own choice: it survives a restart, a failed write changes nothing, and a picture no
/// room shows any more is deleted.
@MainActor @Suite("Room background store")
struct RoomBackgroundStoreTests {
    final class MemoryPort: RoomBackgroundPort {
        struct State {
            var index: [String: RoomBackground] = [:]
            var photos: Set<String> = []
            var added = 0
            var failReads = false
            var failWrites = false
        }
        let state = Mutex(State())
        /// Runs while a picture is being prepared.
        let whileAdding = Mutex<(@MainActor @Sendable () throws -> Void)?>(nil)

        func load() throws(HaloError) -> [String: RoomBackground] {
            let (index, fails) = state.withLock { ($0.index, $0.failReads) }
            if fails { throw .storage(.unavailable) }
            return index
        }
        func save(_ backgrounds: [String: RoomBackground]) throws(HaloError) {
            if state.withLock({ $0.failWrites }) { throw .storage(.unavailable) }
            state.withLock { $0.index = backgrounds }
        }
        func addPhoto(_ data: Data) async throws(HaloError) -> String {
            let name = state.withLock { state in
                state.added += 1
                let name = "photo-\(state.added)"
                state.photos.insert(name)
                return name
            }
            let hook = whileAdding.withLock { hook in defer { hook = nil }; return hook }
            do { try await hook?() } catch { throw .internal(code: "TEST") }
            return name
        }
        func removePhoto(_ name: String) { state.withLock { _ = $0.photos.remove(name) } }
        func photoURL(_ name: String) -> URL { URL(fileURLWithPath: "/backgrounds/\(name)") }
        var photos: Set<String> { state.withLock { $0.photos } }
    }

    let port = MemoryPort()
    let room: RoomID
    let other: RoomID

    init() throws {
        room = try RoomID("!a:example.org")
        other = try RoomID("!b:example.org")
    }

    private func store() -> RoomBackgroundStore {
        let store = RoomBackgroundStore()
        store.attach(port)
        return store
    }

    @Test func eachRoomKeepsItsOwnChoiceAcrossARestart() async throws {
        let first = store()
        try first.setScene("dawn", for: room)
        try await first.setPhoto(Data([1]), for: other)
        let restarted = store()
        #expect(restarted.background(for: room) == .scene("dawn"))
        #expect(restarted.background(for: other) == .photo("photo-1"))
    }

    @Test func aReplacedOrClearedPhotoIsDeleted() async throws {
        let store = store()
        try await store.setPhoto(Data([1]), for: room)
        try await store.setPhoto(Data([2]), for: room)
        #expect(port.photos == ["photo-2"])
        try store.setScene("sand", for: room)
        #expect(port.photos.isEmpty)
        try store.clear(room)
        #expect(store.background(for: room) == nil)
        #expect(port.state.withLock { $0.index.isEmpty })
    }

    @Test func aFailedWriteKeepsThePreviousChoiceAndLeavesNoPhoto() async throws {
        let store = store()
        try await store.setPhoto(Data([1]), for: room)
        port.state.withLock { $0.failWrites = true }
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
        await #expect(throws: HaloError.storage(.unavailable)) { try await store.setPhoto(Data([2]), for: room) }
        #expect(store.background(for: room) == .photo("photo-1"))
        #expect(port.photos == ["photo-1"])
    }

    @Test("an index that can't be read yet is never overwritten: the other rooms' choices would be lost")
    func anUnreadIndexIsKept() throws {
        port.state.withLock { $0.index = [other.rawValue: .scene("sand")]; $0.failReads = true }
        let store = store()
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
        port.state.withLock { $0.failReads = false }
        try store.setScene("dawn", for: room)
        #expect(port.state.withLock { $0.index } == [other.rawValue: .scene("sand"), room.rawValue: .scene("dawn")])
    }

    @Test func aChoiceMadeWhileAPhotoIsPreparedWins() async throws {
        let store = store()
        let room = room
        port.whileAdding.withLock { $0 = { try store.setScene("dawn", for: room) } }
        try await store.setPhoto(Data([1]), for: room)
        #expect(store.background(for: room) == .scene("dawn"))
        #expect(port.photos.isEmpty)
    }

    @Test func aPhotoThatFinishesAfterSignOutIsDropped() async throws {
        let store = store()
        port.whileAdding.withLock { $0 = { store.detach() } }
        try await store.setPhoto(Data([1]), for: room)
        #expect(port.photos.isEmpty)
        #expect(port.state.withLock { $0.index.isEmpty })
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
    }
}
