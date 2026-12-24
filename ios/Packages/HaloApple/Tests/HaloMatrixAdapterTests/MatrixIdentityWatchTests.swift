import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// What the watch remembers. That it notices a change is checked against a real server.
@Suite("MatrixIdentityWatch")
struct MatrixIdentityWatchTests {
    final class Store: IdentityChangeStorePort {
        let rows = Mutex<[UserID: Set<RoomID>]>([:])
        let isReadable = Mutex(true)
        func load() async throws(HaloError) -> [UserID: Set<RoomID>] {
            guard isReadable.withLock({ $0 }) else { throw .storage(.unavailable) }
            return rows.withLock { $0 }
        }
        func add(_ user: UserID, in room: RoomID) async throws(HaloError) { rows.withLock { _ = $0[user, default: []].insert(room) } }
        func remove(_ user: UserID) async throws(HaloError) { rows.withLock { _ = $0.removeValue(forKey: user) } }
    }

    let alice: UserID, room: RoomID, other: RoomID

    init() throws {
        alice = try UserID("@alice:x.org")
        room = try RoomID("!one:x.org")
        other = try RoomID("!two:x.org")
    }

    func watch() -> MatrixIdentityWatch {
        MatrixIdentityWatch(session: MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-watch-\(UUID().uuidString)")))
    }

    func stored(_ store: Store, _ expected: [UserID: Set<RoomID>]) async throws {
        for _ in 0..<500 where store.rows.withLock({ $0 }) != expected { try await Task.sleep(for: .milliseconds(10)) }
        #expect(store.rows.withLock { $0 } == expected)
    }

    @Test("A change stays, also after a restart, until the person accepts it")
    func remembers() async throws {
        let store = Store()
        let first = watch()
        await first.attach(store: store)
        first.changed(alice, in: room)
        #expect(first.remembered(in: room) == [alice])
        #expect(first.remembered(in: other).isEmpty)
        try await stored(store, [alice: [room]])

        let second = watch()
        await second.attach(store: store)
        #expect(second.remembered(in: room) == [alice])
        try await second.accepted(alice)
        #expect(second.remembered(in: room).isEmpty)
        #expect(store.rows.withLock { $0 }.isEmpty)
        // Another change later counts again.
        second.changed(alice, in: other)
        #expect(second.remembered(in: other) == [alice])
    }

    @Test("What was seen before the stored changes could be read is kept, and joins them")
    func lateStore() async throws {
        let store = Store()
        store.rows.withLock { $0 = [alice: [other]] }
        store.isReadable.withLock { $0 = false }
        let watch = watch()
        await watch.attach(store: store)
        watch.changed(alice, in: room)
        #expect(watch.remembered(in: room) == [alice])
        // Not known who else changed: no answer.
        await #expect(throws: HaloError.storage(.unavailable)) { try await watch.unaccepted(in: []) }
        store.isReadable.withLock { $0 = true }
        await #expect(throws: HaloError.self) { try await watch.unaccepted(in: []) }  // signed out
        #expect(watch.remembered(in: other) == [alice])
        try await stored(store, [alice: [room, other]])
    }

    @Test("Another account starts with nothing of the one before, and without a session this device isn't verified")
    func perAccount() async throws {
        let watch = watch()
        await watch.attach(store: nil)
        watch.changed(alice, in: room)
        watch.detach()
        #expect(watch.remembered(in: room).isEmpty)
        await #expect(throws: HaloError.storage(.unavailable)) { try await watch.unaccepted(in: []) }
        #expect(await !watch.isThisDeviceVerified())
    }
}
