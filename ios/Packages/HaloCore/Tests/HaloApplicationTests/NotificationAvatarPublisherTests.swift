import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

@MainActor
@Suite("NotificationAvatarPublisher (ADR-0048)")
struct NotificationAvatarPublisherTests {
    /// Remembers what was saved and counts every use; `onPrepare` runs while a photo is being shrunk.
    private final class FakeStore: NotificationAvatarPort {
        let capacity: Int
        let saved = Mutex<[MediaRef: Data]>([:])
        private let count = Mutex(0)
        let onPrepare: @MainActor @Sendable () -> Void
        init(capacity: Int = 100, onPrepare: @escaping @MainActor @Sendable () -> Void = {}) {
            self.capacity = capacity
            self.onPrepare = onPrepare
        }
        var refs: Set<MediaRef> { saved.withLock { Set($0.keys) } }
        var calls: Int { count.withLock { $0 } }
        private func used() { count.withLock { $0 += 1 } }
        func has(_ avatar: MediaRef) async -> Bool {
            used()
            return saved.withLock { $0[avatar] != nil }
        }
        func prepare(_ data: Data) async -> Data? {
            used()
            await onPrepare()
            return data
        }
        func save(_ prepared: Data, for avatar: MediaRef) -> Bool {
            used()
            saved.withLock { $0[avatar] = prepared }
            return true
        }
        func trim() async { used() }
    }

    /// The account and App Lock as the app knows them.
    @MainActor
    private final class Session {
        let store: FakeStore
        var account: String? = "a"
        var lockCount = 0
        var isLocked = false
        init(_ store: FakeStore) { self.store = store }
        var target: NotificationAvatarPublisher.Target? {
            guard let account, !isLocked else { return nil }
            return .init(store: store, account: account, lockCount: lockCount)
        }
        func turnOnAppLock() {
            isLocked = true
            lockCount += 1
            store.saved.withLock { $0 = [:] }
        }
    }

    private final class TestClock: Sendable {
        private let time = Mutex(Date(timeIntervalSince1970: 1_000_000))
        var now: Date { time.withLock { $0 } }
        func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
    }

    private func ref(_ name: String) -> MediaRef { MediaRef(token: name) }

    private func room(_ name: String, isDirect: Bool = true, membership: Membership = .joined) throws -> RoomSummary {
        RoomSummary(
            id: try RoomID("!\(name):x.org"), name: name, isDirect: isDirect, isEncrypted: true, membership: membership,
            avatar: ref("room picture"), personPhoto: ref(name))
    }

    private func media(_ names: [String]) -> (FakeMediaPort, MediaLoader) {
        let port = FakeMediaPort()
        for name in names { port.add(ref(name), data: Data(name.utf8)) }
        return (port, MediaLoader(port: port))
    }

    @Test("only the people of joined direct chats are copied from the list; a photo that can't load and a room's own picture are left out")
    func directChats() async throws {
        let (_, loader) = media(["ann", "group", "stranger", "room picture"])
        let store = FakeStore()
        let publisher = NotificationAvatarPublisher(media: loader) { .init(store: store, account: "a", lockCount: 0) }
        await publisher.update(rooms: [
            try room("gone"), try room("ann"), try room("group", isDirect: false), try room("stranger", membership: .invited),
        ])
        #expect(store.refs == [ref("ann")])
    }

    @Test("a long list copies only its first direct chats, and a stored photo isn't loaded again")
    func bounded() async throws {
        let names = (0..<NotificationAvatarPublisher.directChatLimit + 5).map { "p\($0)" }
        let (port, loader) = media(names)
        let store = FakeStore()
        let publisher = NotificationAvatarPublisher(media: loader) { .init(store: store, account: "a", lockCount: 0) }
        let rooms = try names.map { try room($0) }
        await publisher.update(rooms: rooms)
        #expect(store.refs == Set(names.prefix(NotificationAvatarPublisher.directChatLimit).map(ref)))
        let calls = port.thumbnailCalls
        loader.clearCache()
        await publisher.update(rooms: rooms)
        #expect(port.thumbnailCalls == calls)
    }

    @Test("signed out or with App Lock on nothing is loaded")
    func notAllowed() async throws {
        let (port, loader) = media(["ann"])
        let publisher = NotificationAvatarPublisher(media: loader) { nil }
        await publisher.publish(ref("ann"))
        #expect(port.thumbnailCalls == 0)
    }

    @Test("a photo that arrives after the sign-out or App Lock isn't written behind the erase", arguments: ["sign-out", "lock", "lock on and off", "other account"])
    func signOutWhileLoading(event: String) async throws {
        let (_, loader) = media(["ann"])
        var session: Session?
        let store = FakeStore(onPrepare: {
            switch event {
            case "sign-out": session?.account = nil
            case "lock": session?.turnOnAppLock()
            case "other account": session?.account = "b"
            default:
                session?.turnOnAppLock()
                session?.isLocked = false
            }
        })
        session = Session(store)
        let publisher = NotificationAvatarPublisher(media: loader) { session?.target }
        await publisher.publish(ref("ann"))
        #expect(store.refs.isEmpty)
    }

    @Test("a list with the same photos, in any order, asks neither the store nor the server; a new photo costs only itself")
    func unchanged() async throws {
        let (port, loader) = media(["ann", "bob", "cat"])
        let store = FakeStore()
        let publisher = NotificationAvatarPublisher(media: loader) { .init(store: store, account: "a", lockCount: 0) }
        let (ann, bob) = (try room("ann"), try room("bob"))
        await publisher.update(rooms: [ann, bob])
        let (calls, loads) = (store.calls, port.thumbnailCalls)
        loader.clearCache()
        await publisher.update(rooms: [ann, bob])
        await publisher.update(rooms: [bob, ann])
        await publisher.publish(ref("ann"))
        #expect((store.calls, port.thumbnailCalls) == (calls, loads))

        await publisher.update(rooms: [try room("cat"), ann, bob])
        #expect(port.thumbnailCalls == loads + 1)
        #expect(store.calls == calls + 4, "has, prepare, save and trim for the new one")
    }

    @Test("a photo that failed is left alone on the next changes and tried again after the interval")
    func failure() async throws {
        let (port, loader) = media(["ann"])
        let store = FakeStore()
        let clock = TestClock()
        let publisher = NotificationAvatarPublisher(media: loader, now: { clock.now }) { .init(store: store, account: "a", lockCount: 0) }
        let rooms = [try room("bob"), try room("ann")]
        await publisher.update(rooms: rooms)
        #expect(store.refs == [ref("ann")])
        let (calls, loads) = (store.calls, port.thumbnailCalls)

        port.add(ref("bob"), data: Data("bob".utf8))  // online again
        clock.advance(NotificationAvatarPublisher.retryInterval - 1)
        await publisher.update(rooms: rooms)
        #expect((store.calls, port.thumbnailCalls) == (calls, loads))

        clock.advance(1)
        await publisher.update(rooms: rooms)
        #expect(port.thumbnailCalls == loads + 1)
        #expect(store.refs == [ref("ann"), ref("bob")])
    }

    @Test("a pass cancelled halfway goes on with the rest the next time")
    func cancelled() async throws {
        let (port, loader) = media(["ann", "bob", "cat"])
        var pass: Task<Void, Never>?
        let store = FakeStore(onPrepare: { pass?.cancel() })
        let publisher = NotificationAvatarPublisher(media: loader) { .init(store: store, account: "a", lockCount: 0) }
        let rooms = [try room("ann"), try room("bob"), try room("cat")]
        pass = Task { await publisher.update(rooms: rooms) }
        await pass?.value
        #expect(store.refs == [ref("ann")])

        await publisher.update(rooms: rooms)
        #expect(store.refs == [ref("ann"), ref("bob"), ref("cat")])
        #expect(port.thumbnailCalls == 3)
    }

    @Test("App Lock on and off again copies the photos again, whether or not the publisher was asked in between", arguments: [true, false])
    func appLockOnAndOff(askedWhileLocked: Bool) async throws {
        let (_, loader) = media(["ann"])
        let session = Session(FakeStore())
        let publisher = NotificationAvatarPublisher(media: loader) { session.target }
        let rooms = [try room("ann")]
        await publisher.update(rooms: rooms)
        #expect(session.store.refs == [ref("ann")])

        session.turnOnAppLock()
        if askedWhileLocked { await publisher.update(rooms: rooms) }
        #expect(session.store.refs.isEmpty)
        session.isLocked = false
        await publisher.update(rooms: rooms)
        #expect(session.store.refs == [ref("ann")])
    }

    @Test("signing in again after a sign-out copies again, also what had failed")
    func signInAgain() async throws {
        let (port, loader) = media(["ann"])
        let session = Session(FakeStore())
        let publisher = NotificationAvatarPublisher(media: loader) { session.target }
        let rooms = [try room("ann"), try room("bob")]
        await publisher.update(rooms: rooms)
        session.account = nil
        session.store.saved.withLock { $0 = [:] }
        await publisher.update(rooms: rooms)
        #expect(session.store.refs.isEmpty)
        port.add(ref("bob"), data: Data("bob".utf8))
        session.account = "a"
        await publisher.update(rooms: rooms)
        #expect(session.store.refs == [ref("ann"), ref("bob")])
    }

    @Test("once more photos were used than the store keeps, all are looked at again, as some may have been dropped")
    func beyondCapacity() async throws {
        let (_, loader) = media(["ann", "g1", "g2"])
        let store = FakeStore(capacity: 2)
        let publisher = NotificationAvatarPublisher(media: loader) { .init(store: store, account: "a", lockCount: 0) }
        let rooms = [try room("ann")]
        await publisher.update(rooms: rooms)
        await publisher.publish(ref("g1"))
        await publisher.publish(ref("g2"))
        store.saved.withLock { $0[ref("ann")] = nil }  // the store dropped the oldest
        await publisher.update(rooms: rooms)
        #expect(store.refs.contains(ref("ann")))
    }
}
