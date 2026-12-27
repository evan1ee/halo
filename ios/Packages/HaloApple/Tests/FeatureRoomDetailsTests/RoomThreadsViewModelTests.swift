import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("The threads of a chat")
struct RoomThreadsViewModelTests {
    private func fixture(_ pages: [RoomThreadPage]) throws -> (FakeRoomPort, RoomThreadsViewModel) {
        let id = try RoomID("!r:x.org")
        let port = FakeRoomPort(
            details: RoomDetails(id: id, name: "General", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages),
            members: [])
        port.setThreadPages(pages)
        return (port, RoomThreadsViewModel(port: port, room: id))
    }

    private func thread(_ id: String, replies: Int = 1) throws -> RoomThread {
        RoomThread(
            id: try EventID("$\(id)"),
            root: .init(sender: try UserID("@a:x.org"), senderName: "Ann", text: id, timestamp: Date(timeIntervalSince1970: 60)),
            latestReply: nil, replies: replies)
    }

    private func ids(_ model: RoomThreadsViewModel) -> [String] { model.threads.map { String($0.id.rawValue.dropFirst()) } }

    @Test("pages follow each other; a thread that moved up between two pages shows once")
    func pages() async throws {
        let (_, model) = try fixture([
            RoomThreadPage(threads: [try thread("a"), try thread("b")], hasMore: true),
            RoomThreadPage(threads: [try thread("b"), try thread("c")], hasMore: false),
        ])
        #expect(!model.hasLoaded)
        await model.load()
        #expect(ids(model) == ["a", "b"] && model.hasMore && model.hasLoaded)
        await model.loadMore()
        #expect(ids(model) == ["a", "b", "c"] && !model.hasMore)
    }

    @Test("a page without a thread to show isn't the end")
    func emptyPages() async throws {
        let empty = RoomThreadPage(threads: [], hasMore: true)
        let (_, model) = try fixture([
            empty, RoomThreadPage(threads: [try thread("a")], hasMore: true), empty, RoomThreadPage(threads: [try thread("b")], hasMore: false),
        ])
        await model.load()
        #expect(ids(model) == ["a"])
        await model.loadMore()
        #expect(ids(model) == ["a", "b"] && !model.hasMore)
    }

    @Test("reading again keeps as many threads as were shown, with new counts and without deleted ones")
    func reload() async throws {
        let (port, model) = try fixture([
            RoomThreadPage(threads: [try thread("a"), try thread("b")], hasMore: true),
            RoomThreadPage(threads: [try thread("c")], hasMore: true),
        ])
        await model.load()
        await model.loadMore()
        port.setThreadPages([
            RoomThreadPage(threads: [try thread("b", replies: 5), try thread("a")], hasMore: true),
            RoomThreadPage(threads: [try thread("d")], hasMore: true),
            RoomThreadPage(threads: [try thread("e")], hasMore: false),
        ])
        await model.load()
        #expect(ids(model) == ["b", "a", "d"] && model.threads[0].replies == 5 && model.hasMore)
    }

    @Test("a failure keeps what is shown; an empty list is only called empty once the server said so")
    func failure() async throws {
        let (port, model) = try fixture([RoomThreadPage(threads: [try thread("a")], hasMore: true)])
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(model.error != nil && !model.hasLoaded && model.threads.isEmpty)
        port.fail(with: nil)
        await model.load()
        #expect(model.error == nil && ids(model) == ["a"])
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(model.error != nil && ids(model) == ["a"])
    }
}
