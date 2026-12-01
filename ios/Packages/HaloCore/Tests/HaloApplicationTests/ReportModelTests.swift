import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@testable import HaloApplication

@MainActor
@Suite("ReportModel (M20-7, D141)")
struct ReportModelTests {
    private let room = try! RoomID("!r:x.org")
    private let event = try! EventID("$e1")
    private let context = ReportContext(homeserverHost: "x.org", supportAddress: "halo@mbm.one")

    @MainActor private final class Counter { var runs = 0 }

    private func port() -> FakeRoomPort {
        FakeRoomPort(details: RoomDetails(
            id: room, name: "R", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2,
            notificationMode: .allMessages, canEditDetails: false, canInvite: false))
    }

    private func followUp(_ counter: Counter, fails: HaloError? = nil) -> ReportModel.FollowUp {
        .init(name: "Bob", activity: .viewProfile) { () async throws(HaloError) in
            if let fails { throw fails }
            counter.runs += 1
        }
    }

    @Test("a message report sends the event, the room and the chosen reason")
    func sendsMessageReport() async {
        let rooms = port()
        let model = ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: nil)
        model.reason = .harassment
        await model.submit()
        #expect(model.phase == .sent(followUpError: nil))
        #expect(rooms.messageReports.count == 1)
        #expect(rooms.messageReports.first?.event == event)
        #expect(rooms.messageReports.first?.room == room)
        #expect(rooms.messageReports.first?.reason == "Harassment or hate")
    }

    @Test("a message report may go without a reason; room reports may not")
    func reasonRules() async {
        let rooms = port()
        let message = ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: nil)
        #expect(message.canSubmit)
        await message.submit()
        #expect(rooms.messageReports.first?.reason == nil)

        let roomReport = ReportModel(subject: .room, room: room, rooms: rooms, context: context, followUp: nil)
        #expect(!roomReport.canSubmit)
        await roomReport.submit()
        #expect(rooms.roomReports.isEmpty)
    }

    @Test("Other with free text appends it; Other with empty or blank text still sends Other")
    func otherText() async {
        let rooms = port()
        let withText = ReportModel(subject: .room, room: room, rooms: rooms, context: context, followUp: nil)
        withText.reason = .other
        withText.otherText = "  scam link  "
        await withText.submit()
        let blank = ReportModel(subject: .room, room: room, rooms: rooms, context: context, followUp: nil)
        blank.reason = .other
        blank.otherText = "   "
        await blank.submit()
        #expect(rooms.roomReports.map(\.reason) == ["Other: scam link", "Other"])
    }

    @Test("also block runs only after a successful report, and only when switched on")
    func blockAfterSuccess() async {
        let counter = Counter()
        let rooms = port()
        let off = ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: followUp(counter))
        off.reason = .spam
        await off.submit()
        #expect(counter.runs == 0, "off by default")

        let on = ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: followUp(counter))
        on.reason = .spam
        on.alsoFollowUp = true
        await on.submit()
        #expect(counter.runs == 1)
        #expect(on.phase == .sent(followUpError: nil))
    }

    @Test("a failed report keeps the sheet open with the mapped error and does not block")
    func failureKeepsSheetOpen() async {
        let counter = Counter()
        let rooms = port()
        rooms.fail(with: .network(retryable: true))
        let model = ReportModel(subject: .message(event), room: room, rooms: rooms, context: context, followUp: followUp(counter))
        model.reason = .spam
        model.alsoFollowUp = true
        await model.submit()
        #expect(model.phase == .editing)
        #expect(model.error == HaloErrorCopy.message(for: .network(retryable: true), during: .reportMessage))
        #expect(counter.runs == 0)
        #expect(model.canSubmit, "the person can try again")
    }

    @Test("a room report with also leave leaves only after success")
    func leaveAfterSuccess() async {
        let counter = Counter()
        let rooms = port()
        let model = ReportModel(subject: .room, room: room, rooms: rooms, context: context, followUp: .init(name: nil, activity: .leaveRoom) { () async throws(HaloError) in counter.runs += 1 })
        model.reason = .spam
        model.alsoFollowUp = true
        rooms.fail(with: .forbidden)
        await model.submit()
        #expect(counter.runs == 0)
        rooms.fail(with: nil)
        await model.submit()
        #expect(counter.runs == 1)
        #expect(rooms.roomReports.map(\.room) == [room])
    }

    @Test("a follow-up that fails after a sent report still shows the report as sent, with its own error")
    func followUpFailure() async {
        let model = ReportModel(subject: .message(event), room: room, rooms: port(), context: context, followUp: followUp(Counter(), fails: .network(retryable: true)))
        model.reason = .spam
        model.alsoFollowUp = true
        await model.submit()
        guard case .sent(let error) = model.phase else { Issue.record("expected sent"); return }
        #expect(error != nil)
    }

    @Test("the context takes the homeserver from the account and drops an empty support address")
    func contextParsing() throws {
        let user = try UserID("@me:matrix.example.org")
        #expect(ReportContext(account: user, supportAddress: "halo@mbm.one")?.homeserverHost == "matrix.example.org")
        #expect(ReportContext(account: user, supportAddress: "")?.supportAddress == nil)
        #expect(ReportContext(account: user, supportAddress: "$(HALO_SUPPORT_ADDRESS)")?.supportAddress == nil)
        #expect(ReportContext(account: nil, supportAddress: "halo@mbm.one") == nil)
    }
}
