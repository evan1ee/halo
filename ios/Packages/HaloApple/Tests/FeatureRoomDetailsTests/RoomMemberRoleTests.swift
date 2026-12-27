import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Changing a role in Chat info")
struct RoomMemberRoleTests {
    private let room: RoomID
    private let me = RoomMemberInfo(userID: "@me:x.org", displayName: "Me", role: .administrator, powerLevel: .level(100), isMe: true)
    private let bob = RoomMemberInfo(userID: "@bob:x.org", displayName: "Bob", role: .user, powerLevel: .level(0))
    private let admin = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), canChangeRoles: true))

    init() throws { room = try RoomID("!r:x.org") }

    private func details(isDirect: Bool = false, _ members: [RoomMemberInfo]? = nil) async -> RoomDetailsViewModel {
        let members = members ?? [me, bob]
        let port = FakeRoomPort(details: RoomDetails(
            id: room, name: "General", topic: nil, isDirect: isDirect, isEncrypted: true, joinedMemberCount: members.count, notificationMode: .allMessages), members: members)
        let model = RoomDetailsViewModel(port: port, room: room, admin: admin)
        await model.load()
        return model
    }

    @Test("a new role is sent with the level it was chosen against")
    func change() async throws {
        let role = try #require(await details().makeRoleModel(for: bob))
        let moderator = try #require(role.choices.first { $0.role == .moderator })
        #expect(await role.change(to: moderator))
        #expect(admin.levelChanges.map(\.user.rawValue) == ["@bob:x.org"] && admin.levelChanges.map(\.level) == [50] && admin.levelChanges.map(\.old) == [0])
        #expect(!(await role.change(to: try #require(role.choices.first { $0.isCurrent }))), "the current role isn't sent")
        #expect(admin.levelChanges.count == 1)
    }

    @Test("a refused role says why and can be tried again")
    func refused() async throws {
        admin.failWrites(with: .forbidden)
        let role = try #require(await details().makeRoleModel(for: bob))
        #expect(!(await role.change(to: role.choices[1])))
        #expect(role.error?.contains("allowed") == true && role.saving == nil && admin.levelChanges.isEmpty)
    }

    @Test("the only administrator is warned most strongly about lowering themselves")
    func lastAdministrator() async {
        #expect(await details().roleChoices(for: me).last?.warning == .lastAdministrator)
        let ann = RoomMemberInfo(userID: "@ann:x.org", displayName: "Ann", role: .administrator, powerLevel: .level(100))
        #expect(await details([me, ann, bob]).roleChoices(for: me).last?.warning == .lowersYourself)
    }

    @Test("no roles without the level, when it can't be read, or in a chat between two people")
    func hidden() async {
        #expect(await details(isDirect: true).roleChoices(for: bob).isEmpty)
        admin.setState(.none)
        let model = await details()
        #expect(model.roleChoices(for: bob).isEmpty && model.makeRoleModel(for: bob) == nil)
    }
}
