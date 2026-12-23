import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Chats covered by another page")
struct CoveredTimelinesTests {
    private func openChat() async throws -> (port: FakeTimelinePort, room: RoomID, model: TimelineViewModel) {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), room: room, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        await model.start()
        return (port, room, model)
    }

    /// Lets the closing task run to its end; the test's time limit is what fails it otherwise.
    private func untilClosed(_ port: FakeTimelinePort, _ room: RoomID) async { while port.openSessions(in: room) > 0 { await Task.yield() } }

    @Test("a chat under another page stays open; it closes once it has left the stack", .timeLimit(.minutes(1)))
    func closesWhenGone() async throws {
        let (port, room, model) = try await openChat()
        let covered = CoveredTimelines<String>()
        covered.screensChanged(["chat", "info"])
        #expect(covered.cover(model, for: "chat"))
        covered.screensChanged(["chat"])
        #expect(port.openSessions(in: room) == 1)
        covered.screensChanged([])
        await untilClosed(port, room)
        #expect(!covered.cover(model, for: "chat"), "a closed chat's screen closes its own timeline")
    }

    @Test("a chat that is on top again is no longer this object's to close; signing out closes the rest", .timeLimit(.minutes(1)))
    func uncoverAndDrop() async throws {
        let (port, room, model) = try await openChat()
        let covered = CoveredTimelines<String>()
        covered.screensChanged(["chat"])
        #expect(covered.cover(model, for: "chat"))
        covered.uncover(model)
        covered.dropAll()
        for _ in 0..<1_000 { await Task.yield() }
        #expect(port.openSessions(in: room) == 1)
        #expect(covered.cover(model, for: "chat"))
        covered.dropAll()
        await untilClosed(port, room)
    }
}
