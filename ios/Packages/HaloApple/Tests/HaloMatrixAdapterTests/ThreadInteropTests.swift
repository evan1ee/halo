import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloMatrixAdapter

extension InteropTests {
    @Test("Threads: replies carry their root in the chat, and the thread list gives root, latest reply and count", .timeLimit(.minutes(3)))
    func threadsInChatAndList() async throws {
        let stage = try await TestStage()
        let tag = UUID().uuidString.prefix(6)
        func inThread(_ root: String, _ body: String) -> [String: Any] {
            ["msgtype": "m.text", "body": body,
             "m.relates_to": ["rel_type": "m.thread", "event_id": root, "is_falling_back": true, "m.in_reply_to": ["event_id": root]]]
        }
        let older = try await stage.peer.send("Older \(tag)", to: stage.room)
        try await stage.peer.send(inThread(older, "only \(tag)"), to: stage.room)
        let topic = try await stage.peer.send("Topic \(tag)", to: stage.room)
        let first = try await stage.peer.send(inThread(topic, "first \(tag)"), to: stage.room)
        try await stage.peer.send("Beside \(tag)", to: stage.room)
        let second = try await stage.peer.send(inThread(topic, "second \(tag)"), to: stage.room)
        try await stage.wait(60, "the last reply") { stage.mirror.shows("second \(tag)") }

        let root = try EventID(topic)
        let reply = try #require(stage.mirror.event(first))
        #expect(reply.threadRoot == root)
        #expect(stage.mirror.event(topic)?.threadRoot == nil)
        #expect(ThreadMarkers(items: stage.mirror.all(), reachesNewest: true).replies(to: root) == 2)

        let port = MatrixRoomPort(session: stage.session)
        let page = try await Self.firstThreads(port, stage.room)
        #expect(page.threads.map(\.id.rawValue) == [topic, older], "the thread with the newest reply first")
        #expect(!page.hasMore)
        let thread = try #require(page.threads.first)
        #expect(thread.replies == 2 && thread.root.text == "Topic \(tag)" && thread.latestReply?.text == "second \(tag)")

        // A deleted reply is gone from the count in both places.
        try await stage.peer.redact(second, in: stage.room)
        try await stage.wait(60, "the deletion") { stage.mirror.event(second)?.kind == .redacted }
        #expect(ThreadMarkers(items: stage.mirror.all(), reachesNewest: true).replies(to: root) == 1)
        let after = try await Self.firstThreads(port, stage.room)
        #expect(after.threads.first { $0.id == root }?.replies == 1)
    }

    private static func firstThreads(_ port: MatrixRoomPort, _ room: RoomID) async throws -> RoomThreadPage {
        let session = try await port.openThreads(in: room)
        let page = try await session.nextPage()
        await session.close()
        return page
    }
}
