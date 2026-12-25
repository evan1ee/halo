import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureProfile

@MainActor
@Suite("UserProfileViewModel reporting (Option A)")
struct UserProfileReportTests {
    @Test("canReport is hidden for own profile or when unwired, and submits room report with block follow-up")
    func profileReportFlow() async throws {
        let room = try RoomID("!r:x.org")
        let peer = try UserID("@bob:x.org")
        let profiles = FakeProfilePort(profiles: [UserProfile(userID: peer, displayName: "Bob")])
        let chats = FakeChatCreationPort()
        let roomPort = FakeRoomPort(
            details: RoomDetails(id: room, name: "Chat", topic: nil, isDirect: true, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        )
        let context = try #require(ReportContext(account: try UserID("@me:x.org"), supportAddress: "support@halo.test"))

        let own = UserProfileViewModel(
            profiles: profiles, chats: chats, user: peer, roomDisplayName: "Bob", isMe: true,
            makeReport: { _ in ReportModel(subject: .room, room: room, rooms: roomPort, context: context, followUp: nil) },
            onOpenRoom: { _ in }
        )
        #expect(!own.canReport && own.makeReportModel(displayName: "Bob") == nil)

        let unwired = UserProfileViewModel(
            profiles: profiles, chats: chats, user: peer, roomDisplayName: "Bob", isMe: false,
            onOpenRoom: { _ in }
        )
        #expect(!unwired.canReport)

        let vm = UserProfileViewModel(
            profiles: profiles, chats: chats, user: peer, roomDisplayName: "Bob", isMe: false,
            makeReport: { name in
                let followUp = ReportModel.FollowUp(name: name, activity: .viewProfile) { () async throws(HaloError) in
                    try await profiles.ignore(peer)
                }
                return ReportModel(subject: .room, room: room, rooms: roomPort, context: context, followUp: followUp)
            },
            onOpenRoom: { _ in }
        )
        #expect(vm.canReport)
        let report = try #require(vm.makeReportModel(displayName: "Bob"))
        report.reason = .harassment
        report.alsoFollowUp = true
        await report.submit()
        #expect(report.phase == .sent(followUpError: nil))
        #expect(profiles.ignored == [peer])
    }
}
