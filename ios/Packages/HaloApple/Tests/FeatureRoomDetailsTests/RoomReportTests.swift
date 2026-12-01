import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Reporting a room (M20-7, D141)")
struct RoomReportTests {
    private let room = try! RoomID("!rep:x.org")

    private func port() -> FakeRoomPort {
        FakeRoomPort(details: RoomDetails(
            id: room, name: "R", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 3,
            notificationMode: .allMessages, canEditDetails: false, canInvite: false))
    }

    @Test("without a report context there is nothing to report to")
    func noContext() {
        let vm = RoomDetailsViewModel(port: port(), room: room)
        #expect(vm.makeReport() == nil)
    }

    @Test("a room report sends the reason; also leaving closes the screen only after success")
    func reportThenLeave() async {
        let fake = port()
        let vm = RoomDetailsViewModel(port: fake, room: room)
        vm.reportContext = ReportContext(homeserverHost: "x.org", supportAddress: nil)

        let failing = vm.makeReport()
        failing?.reason = .spam
        failing?.alsoFollowUp = true
        fake.fail(with: .network(retryable: true))
        await failing?.submit()
        #expect(!vm.hasLeft)
        #expect(fake.leftRooms.isEmpty)

        fake.fail(with: nil)
        await failing?.submit()
        #expect(fake.roomReports.map(\.reason) == ["Spam"])
        #expect(fake.leftRooms == [room])
        #expect(vm.hasLeft)
    }

    @Test("without the switch the room is not left")
    func reportOnly() async {
        let fake = port()
        let vm = RoomDetailsViewModel(port: fake, room: room)
        vm.reportContext = ReportContext(homeserverHost: "x.org", supportAddress: "halo@mbm.one")
        let report = vm.makeReport()
        report?.reason = .other
        await report?.submit()
        #expect(fake.roomReports.map(\.reason) == ["Other"])
        #expect(fake.leftRooms.isEmpty && !vm.hasLeft)
    }
}
