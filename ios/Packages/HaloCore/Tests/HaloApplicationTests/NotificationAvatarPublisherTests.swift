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
    /// Remembers what was saved; `onPrepare` runs while a photo is being shrunk.
    private final class FakeStore: NotificationAvatarPort {
        let saved = Mutex<[MediaRef: Data]>([:])
        let onPrepare: @MainActor @Sendable () -> Void
        init(onPrepare: @escaping @MainActor @Sendable () -> Void = {}) { self.onPrepare = onPrepare }
        var refs: Set<MediaRef> { saved.withLock { Set($0.keys) } }
        func has(_ avatar: MediaRef) -> Bool { saved.withLock { $0[avatar] != nil } }
        func prepare(_ data: Data) async -> Data? {
            await onPrepare()
            return data
        }
        func save(_ prepared: Data, for avatar: MediaRef) { saved.withLock { $0[avatar] = prepared } }
    }

    private func ref(_ name: String) -> MediaRef { MediaRef(token: name) }

    private func room(_ name: String, isDirect: Bool = true, membership: Membership = .joined) throws -> RoomSummary {
        RoomSummary(
            id: try RoomID("!\(name):x.org"), name: name, isDirect: isDirect, isEncrypted: true, membership: membership, avatar: ref(name))
    }

    private func media(_ names: [String]) -> (FakeMediaPort, MediaLoader) {
        let port = FakeMediaPort()
        for name in names { port.add(ref(name), data: Data(name.utf8)) }
        return (port, MediaLoader(port: port))
    }

    @Test("only the people of joined direct chats are copied from the list; a photo that can't load is left out")
    func directChats() async throws {
        let (_, loader) = media(["ann", "group", "stranger"])
        let store = FakeStore()
        let publisher = NotificationAvatarPublisher(media: loader) { store }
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
        let publisher = NotificationAvatarPublisher(media: loader) { store }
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

    @Test("a photo that arrives after the sign-out or App Lock isn't written behind the erase")
    func signOutWhileLoading() async throws {
        let (_, loader) = media(["ann"])
        final class Session { var isOpen = true }
        let session = Session()
        let store = FakeStore(onPrepare: { session.isOpen = false })
        let publisher = NotificationAvatarPublisher(media: loader) { session.isOpen ? store : nil }
        await publisher.publish(ref("ann"))
        #expect(store.refs.isEmpty)
    }
}
