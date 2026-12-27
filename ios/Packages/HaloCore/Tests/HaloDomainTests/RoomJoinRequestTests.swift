import HaloDomain
import HaloFoundation
import Testing

@Suite("Requests to join")
struct RoomJoinRequestTests {
    @Test("approving needs the level to invite, declining the level to remove; unknown power levels offer neither")
    func answers() {
        #expect(RoomJoinRequestAnswers(.none).isEmpty)
        #expect(RoomJoinRequestAnswers(RoomAdminState(canInvite: true)) == .init(canApprove: true, canDecline: false))
        #expect(RoomJoinRequestAnswers(RoomAdminState(canRemove: true)) == .init(canApprove: false, canDecline: true))
        #expect(RoomJoinRequestAnswers(RoomAdminState(canInvite: true, canRemove: true)) == .init(canApprove: true, canDecline: true))
    }

    @Test("a request shows a name and only a reason that says something")
    func shown() throws {
        let id = try EventID("$1"), user = try UserID("@ann:x.org")
        #expect(RoomJoinRequest(id: id, user: user, reason: " \n").reason == nil)
        #expect(RoomJoinRequest(id: id, user: user, reason: " Hi ").reason == "Hi")
        #expect(RoomJoinRequest(id: id, user: user, displayName: "").title == "@ann:x.org")
        #expect(RoomJoinRequest(id: id, user: user, displayName: "Ann").title == "Ann")
    }
}
