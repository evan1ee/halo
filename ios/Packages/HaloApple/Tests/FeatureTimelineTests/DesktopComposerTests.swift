import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("DesktopComposer")
@MainActor
struct DesktopComposerTests {
    @Test("staging files enables Send and supports removal")
    func pendingFilesLifecycle() async throws {
        let room = try RoomID("!r:example.org")
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        #expect(!vm.composer.canSend)

        await vm.attachFile(data: Data("hello".utf8), filename: "notes.txt", mimeType: "text/plain")
        #expect(vm.composer.pendingFiles.count == 1)
        #expect(vm.composer.pendingFiles[0].filename == "notes.txt")
        #expect(vm.composer.canSend)

        vm.composer.removePendingFile(at: 0)
        #expect(vm.composer.pendingFiles.isEmpty)
        #expect(!vm.composer.canSend)
    }

    @Test("staging stops at maxPendingFiles and clear removes all staged files")
    func pendingFilesCapAndClear() async throws {
        let room = try RoomID("!r:example.org")
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))

        for idx in 0..<(TimelineComposerModel.maxPendingFiles + 2) {
            await vm.attachFile(data: Data([UInt8(idx)]), filename: "f\(idx).bin", mimeType: "application/octet-stream")
        }
        #expect(vm.composer.pendingFiles.count == TimelineComposerModel.maxPendingFiles)

        vm.composer.removePendingFiles()
        #expect(vm.composer.pendingFiles.isEmpty)
    }

    @Test("beginEditLastOwnMessage loads newest editable own message into composer")
    func editLastOwnMessage() async throws {
        let room = try RoomID("!r:example.org")
        let me = try UserID("@me:example.org")
        let other = try UserID("@other:example.org")
        let port = FakeTimelinePort()
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        #expect(!vm.beginEditLastOwnMessage())

        let ownID = try EventID("$own1")
        let otherID = try EventID("$other1")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        port.addRoom(room, items: [
            TimelineItem(id: TimelineItemID("m1"), content: .event(TimelineEvent(
                eventID: ownID, sender: me, senderName: "Me", timestamp: now,
                isOwn: true, kind: .text("first draft", isEdited: false), eventType: "m.room.message"
            ))),
            TimelineItem(id: TimelineItemID("m2"), content: .event(TimelineEvent(
                eventID: otherID, sender: other, senderName: "Other", timestamp: now.addingTimeInterval(5),
                isOwn: false, kind: .text("reply", isEdited: false), eventType: "m.room.message"
            ))),
        ])
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "m2" { await Task.yield() }

        #expect(vm.beginEditLastOwnMessage())
        #expect(vm.composer.editing == ownID)
        #expect(vm.composer.draft == "first draft")
    }
}
