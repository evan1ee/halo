@testable import FeatureTimeline
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@Suite("Report a message (M20-7, D141)")
@MainActor
struct ReportMessageTests {
    private let room = try! RoomID("!rep:x.org")

    private func model(wired: Bool) -> TimelineViewModel {
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), room: room)
        if wired {
            let rooms = FakeRoomPort(details: RoomDetails(
                id: room, name: "R", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2,
                notificationMode: .allMessages, canEditDetails: false, canInvite: false))
            let context = ReportContext(homeserverHost: "x.org", supportAddress: nil)
            let room = room
            vm.makeReport = { event, _, _ in ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: nil) }
        }
        return vm
    }

    @Test("only another person's confirmed message can be reported, and only when reporting is wired")
    func offeredFor() throws {
        let event = try EventID("$m1")
        let theirs = TimelineRow(id: "1", style: .message, sender: "Alice", text: "hi", eventID: event)
        let mine = TimelineRow(id: "2", style: .ownMessage, sender: "Me", text: "hi", eventID: event, isOwn: true)
        let unsent = TimelineRow(id: "3", style: .message, sender: "Alice", text: "hi")
        #expect(model(wired: true).reportModel(for: theirs) != nil)
        #expect(model(wired: true).reportModel(for: mine) == nil)
        #expect(model(wired: true).reportModel(for: unsent) == nil)
        #expect(model(wired: false).reportModel(for: theirs) == nil)
        #expect(model(wired: true).canReport(theirs))
        #expect(!model(wired: true).canReport(mine))
        #expect(!model(wired: true).canReport(unsent))
        #expect(!model(wired: false).canReport(theirs))
    }
}
