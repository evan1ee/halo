import HaloDomain
import HaloFoundation
import Testing

@Suite("Changing a member's role")
struct RoomRolePolicyTests {
    private func member(_ level: RoomPowerLevel, _ role: RoomMemberRole = .user, isMe: Bool = false, invited: Bool = false, banned: Bool = false) -> RoomMemberInfo {
        RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: role, powerLevel: level, isInvited: invited, isBanned: banned, isMe: isMe)
    }
    private func state(_ own: RoomPowerLevel, canChangeRoles: Bool = true, usersDefault: Int64 = 0) -> RoomAdminState {
        RoomAdminState(ownPowerLevel: own, canChangeRoles: canChangeRoles, usersDefault: usersDefault)
    }
    private func choices(_ member: RoomMemberInfo, _ state: RoomAdminState, only: Bool = false) -> [RoomRolePolicy.Choice] {
        RoomRolePolicy.choices(for: member, state: state, isOnlyAdministrator: only)
    }

    @Test("an administrator may give every role; giving their own level is warned about")
    func administrator() {
        #expect(choices(member(.level(0)), state(.level(100))) == [
            .init(role: .administrator, level: 100, isCurrent: false, warning: .sameLevelAsYou),
            .init(role: .moderator, level: 50, isCurrent: false),
            .init(role: .user, level: 0, isCurrent: true),
        ])
    }

    @Test("nothing is offered without the level for it, or when power levels can't be read")
    func notAllowed() {
        #expect(choices(member(.level(0)), state(.level(100), canChangeRoles: false)).isEmpty)
        #expect(choices(member(.level(0)), .none).isEmpty)
        #expect(choices(member(.level(100), .administrator, isMe: true), .none).isEmpty)
    }

    @Test("nobody changes somebody at or above their own level, or gives more than they have", arguments: [RoomPowerLevel.level(50), .level(75), .level(100), .infinite])
    func outOfReach(target: RoomPowerLevel) {
        #expect(choices(member(target, .moderator), state(.level(50))).isEmpty)
        let offered = choices(member(.level(0)), state(.level(50)))
        #expect(offered.map(\.role) == [.moderator, .user])
        #expect(offered.first?.warning == .sameLevelAsYou)
    }

    @Test("a creator gives any role without losing the reach, and is out of everyone's reach, their own too")
    func creator() {
        #expect(choices(member(.level(100), .administrator), state(.infinite)).allSatisfy { $0.warning == nil })
        #expect(choices(member(.infinite, .administrator, isMe: true), state(.infinite)).isEmpty)
        #expect(choices(member(.infinite, .administrator), state(.infinite)).isEmpty)
    }

    @Test("lowering oneself is always warned about, more strongly for the only administrator")
    func oneself() {
        let me = member(.level(100), .administrator, isMe: true)
        #expect(choices(me, state(.level(100))).map(\.warning) == [nil, .lowersYourself, .lowersYourself])
        #expect(choices(me, state(.level(100)), only: true).map(\.warning) == [nil, .lastAdministrator, .lastAdministrator])
        #expect(choices(member(.level(0), isMe: true), state(.level(0))).isEmpty, "nothing below to go to")
    }

    @Test("a level between the roles has no current choice; banned people have no role to change")
    func unusual() {
        #expect(choices(member(.level(75), .moderator), state(.level(100))).allSatisfy { !$0.isCurrent })
        #expect(choices(member(.level(0), banned: true), state(.level(100))).isEmpty)
        #expect(choices(member(.level(0), invited: true), state(.level(100))).count == 3)
    }

    @Test("an ordinary member has the room's default level, unless that is a moderator's")
    func defaults() {
        #expect(RoomRolePolicy.level(for: .user, usersDefault: 10) == 10)
        #expect(RoomRolePolicy.level(for: .user, usersDefault: -1) == -1)
        #expect(RoomRolePolicy.level(for: .user, usersDefault: 50) == 0)
    }

    @Test("the only administrator is the user when no other joined member is one")
    func onlyAdministrator() {
        let me = member(.level(100), .administrator, isMe: true)
        #expect(RoomRolePolicy.isOnlyAdministrator(among: [me, member(.level(50), .moderator), member(.level(100), .administrator, invited: true)]))
        #expect(!RoomRolePolicy.isOnlyAdministrator(among: [me, member(.infinite, .administrator)]))
        #expect(!RoomRolePolicy.isOnlyAdministrator(among: [member(.level(100), .administrator)]))
    }
}
