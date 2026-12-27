import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// Administering a chat against a real server: what Halo changes, as another member's client reads it.
extension InteropTests {
    /// A room Halo's account made and administers, and the peer's ID.
    private func ownRoom(_ stage: TestStage, _ make: (TestPeer) async throws -> RoomID) async throws -> (room: RoomID, own: TestPeer, peer: UserID, port: MatrixRoomAdminPort) {
        let own = try await TestPeer(server: stage.direct, user: stage.user, password: stage.password)
        Cleanup.current.add { await own.logout() }
        let room = try await make(own)
        let port = MatrixRoomAdminPort(session: stage.session)
        try await stage.wait(30, "the room and its power levels") { await port.state(of: room) != .none }
        return (room, own, try UserID("@\(stage.user)peer:test.halo.localhost"), port)
    }

    @Test("Requests to join: shown as they come and go; approving invites, declining removes the request", .timeLimit(.minutes(3)))
    func joinRequests() async throws {
        let stage = try await TestStage()
        let (room, own, peer, port) = try await ownRoom(stage) { try await $0.makeKnockRoom(name: "Ask first") }
        let rooms = MatrixRoomPort(session: stage.session)
        #expect(await RoomJoinRequestAnswers(port.state(of: room)) == .init(canApprove: true, canDecline: true))
        #expect(await RoomJoinRequestAnswers(port.state(of: stage.room)).canDecline == false, "a plain member may not decline")

        let shown = Mutex<[RoomJoinRequest]?>(nil)
        let requests = try await port.joinRequests(in: room)
        let following = Task { for await list in requests { shown.withLock { $0 = list } } }
        defer { following.cancel() }
        try await stage.wait(30, "an empty list at first") { shown.withLock { $0 } == [] }

        try await stage.peer.knock(room, reason: "Let me in")
        try await stage.wait(30, "the request") { shown.withLock { $0?.first?.user } == peer }
        #expect(shown.withLock { $0?.first?.reason } == "Let me in")
        #expect(shown.withLock { $0?.first?.date } != nil)

        try await stage.peer.leave(room)
        try await stage.wait(30, "the request withdrawn") { shown.withLock { $0 } == [] }

        try await stage.peer.knock(room, reason: "Again")
        try await stage.wait(30, "the second request") { shown.withLock { $0?.first?.reason } == "Again" }
        try await rooms.removeMember(peer, from: room, reason: nil)
        #expect(try await own.state("m.room.member", key: peer.rawValue, in: room)?["membership"] as? String == "leave")
        try await stage.wait(30, "the declined request gone") { shown.withLock { $0 } == [] }

        try await stage.peer.knock(room, reason: "Third time")
        try await stage.wait(30, "the third request") { shown.withLock { $0?.first?.reason } == "Third time" }
        try await rooms.invite([peer], to: room)
        #expect(try await own.state("m.room.member", key: peer.rawValue, in: room)?["membership"] as? String == "invite")
        try await stage.wait(30, "the approved request gone") { shown.withLock { $0 } == [] }
        try await stage.peer.join(room)
    }

    @Test("Roles: a change reaches the server and Halo's own list, two quick ones don't undo each other, and the server's limits hold", .timeLimit(.minutes(3)))
    func roles() async throws {
        let stage = try await TestStage()
        // From version 12 on the creator is above every level, so the limits between equals only show in an older room.
        let (room, own, peer, port) = try await ownRoom(stage) { try await $0.makeRoom(version: "11") }
        let rooms = MatrixRoomPort(session: stage.session), me = try UserID(await stage.session.ownUserID())
        try await stage.peer.join(room)
        try await stage.wait(30, "the peer joined") { try await rooms.members(room, limit: 10).contains { $0.userID == peer.rawValue && !$0.isInvited } }
        let third = try UserID("@\(stage.user)third:test.halo.localhost")
        func levels() async throws -> [String: Int] { try await own.state("m.room.power_levels", key: "", in: room)?["users"] as? [String: Int] ?? [:] }

        let state = await port.state(of: room)
        #expect(state.canChangeRoles && state.ownPowerLevel == .level(100) && state.usersDefault == 0)
        #expect(await port.state(of: stage.room).canChangeRoles == false)

        try await port.setPowerLevel(50, for: peer, replacing: 0, in: room)
        #expect(try await rooms.members(room, limit: 10).first { $0.userID == peer.rawValue }?.role == .moderator, "known here when the call returns")
        try await port.setPowerLevel(50, for: third, replacing: 0, in: room)
        #expect(try await levels() == [me.rawValue: 100, peer.rawValue: 50, third.rawValue: 50])

        // Somebody else's change, not yet synced here, is neither overwritten nor undone.
        try await own.setPower(peer.rawValue, 60, in: room)
        await #expect(throws: HaloError.invalidInput("CHANGED_MEANWHILE")) { try await port.setPowerLevel(0, for: peer, replacing: 50, in: room) }
        try await port.setPowerLevel(0, for: third, replacing: 50, in: room)
        #expect(try await levels() == [me.rawValue: 100, peer.rawValue: 60])

        // More than one's own level, and somebody at the same level: refused by the server.
        await #expect(throws: HaloError.forbidden) { try await port.setPowerLevel(150, for: peer, replacing: 60, in: room) }
        try await port.setPowerLevel(100, for: peer, replacing: 60, in: room)
        await #expect(throws: HaloError.forbidden) { try await port.setPowerLevel(50, for: peer, replacing: 100, in: room) }

        // Lowering oneself works and takes the control away.
        try await port.setPowerLevel(50, for: me, replacing: 100, in: room)
        #expect(await port.state(of: room).canChangeRoles == false)
        await #expect(throws: HaloError.forbidden) { try await port.setPowerLevel(100, for: me, replacing: 50, in: room) }
    }

    @Test("Roles in a version 12 room: the creator is above every level and can take back the highest role", .timeLimit(.minutes(3)))
    func rolesUnderACreator() async throws {
        let stage = try await TestStage()
        let (room, own, peer, port) = try await ownRoom(stage) { try await $0.makeRoom(version: "12") }
        try await stage.peer.join(room)
        let state = await port.state(of: room)
        #expect(state.canChangeRoles && state.ownPowerLevel == .infinite)
        try await port.setPowerLevel(100, for: peer, replacing: 0, in: room)
        try await port.setPowerLevel(50, for: peer, replacing: 100, in: room)
        #expect(try await own.state("m.room.power_levels", key: "", in: room)?["users"] as? [String: Int] == [peer.rawValue: 50])
    }

    @Test("Who can join: each choice does what it says, and a rule for Spaces is read as such", .timeLimit(.minutes(3)))
    func joinRules() async throws {
        let stage = try await TestStage()
        let (room, own, _, port) = try await ownRoom(stage) { try await $0.makeInviteOnlyRoom(name: "Rules") }
        let state = await port.state(of: room)
        #expect(state.canChangeJoinRule && state.supportsJoinRequests)
        #expect(await port.state(of: stage.room).canChangeJoinRule == false)
        #expect(try await port.joinRule(of: room) == .inviteOnly)
        await #expect(throws: (any Error).self, "invite only") { try await stage.peer.join(room) }

        try await port.setJoinRule(.askToJoin, in: room)
        #expect(try await port.joinRule(of: room) == .askToJoin)
        try await stage.peer.knock(room, reason: "May I?")
        try await stage.peer.leave(room)

        try await port.setJoinRule(.anyone, in: room)
        #expect(try await port.joinRule(of: room) == .anyone)
        try await stage.peer.join(room)

        try await own.setState("m.room.join_rules", key: "", ["join_rule": "restricted", "allow": [["type": "m.room_membership", "room_id": stage.room.rawValue]]], in: room)
        let restricted = try await port.joinRule(of: room)
        #expect(restricted == .members(of: [stage.room.rawValue], canAsk: false))
        await #expect(throws: HaloError.unsupported("JOIN_RULE")) { try await port.setJoinRule(restricted, in: room) }
        #expect(try await own.state("m.room.join_rules", key: "", in: room)?["allow"] != nil)
        await #expect(throws: HaloError.forbidden) { try await port.setJoinRule(.inviteOnly, in: stage.room) }
    }

    @Test("Earlier messages: the setting decides what somebody who joins later is given", .timeLimit(.minutes(3)))
    func historyAccess() async throws {
        let stage = try await TestStage()
        let (room, own, peer, port) = try await ownRoom(stage) { try await $0.makeRoom() }
        #expect(await port.state(of: room).canChangeHistory)
        #expect(try await port.historyAccess(in: room) == .everything)
        try await own.send("while everything is shown", to: room)
        try await port.setHistoryAccess(.sinceJoined, in: room)
        #expect(try await port.historyAccess(in: room) == .sinceJoined)
        try await own.send("before the peer joined", to: room)
        try await port.setHistoryAccess(.sinceInvited, in: room)
        #expect(try await own.state("m.room.history_visibility", key: "", in: room)?["history_visibility"] as? String == "invited")
        try await own.send("before the invitation", to: room)
        try await MatrixRoomPort(session: stage.session).invite([peer], to: room)
        try await own.send("after the invitation", to: room)
        try await stage.peer.join(room)

        // A change doesn't reach back: what was sent while everything was shown still is.
        let seen = Set(try await stage.peer.events(in: room).compactMap { ($0["content"] as? [String: Any])?["body"] as? String })
        #expect(seen == ["while everything is shown", "after the invitation"])

        try await own.setState("m.room.history_visibility", key: "", ["history_visibility": "world_readable"], in: room)
        #expect(try await port.historyAccess(in: room) == .anyoneEvenOutside)
        await #expect(throws: HaloError.unsupported("HISTORY_VISIBILITY")) { try await port.setHistoryAccess(.anyoneEvenOutside, in: room) }
        await #expect(throws: HaloError.forbidden) { try await port.setHistoryAccess(.sinceJoined, in: stage.room) }
    }

    @Test("Addresses: add, choose the main one, remove; a taken one is told apart", .timeLimit(.minutes(3)))
    func addresses() async throws {
        let stage = try await TestStage()
        let (room, own, _, port) = try await ownRoom(stage) { try await $0.makeRoom() }
        let other = try await own.makeRoom()
        try await stage.wait(30, "the second room") { await port.state(of: other).canChangeAddresses }
        #expect(await port.state(of: other).ownServer == "test.halo.localhost")
        func alias(_ name: String) throws -> RoomAlias { try RoomAlias("#\(name)-\(stage.user):test.halo.localhost") }
        func announced() async throws -> [String: Any] { try await own.state("m.room.canonical_alias", key: "", in: room) ?? [:] }
        #expect(try await port.addresses(of: room).entries.isEmpty)

        let team = try alias("team"), crew = try alias("crew/ä")
        try await port.addAddress(team, to: room)
        try await port.addAddress(crew, to: room)
        #expect(try await port.addresses(of: room).entries == [
            .init(alias: team, isMain: true, isAnnounced: true), .init(alias: crew, isMain: false, isAnnounced: true)])
        await #expect(throws: HaloError.invalidInput("ADDRESS_TAKEN")) { try await port.addAddress(team, to: other) }
        #expect(try await port.addresses(of: other).entries.isEmpty)
        try await port.addAddress(team, to: room)  // already here: nothing to do

        try await port.setMainAddress(crew, of: room)
        #expect(try await announced()["alias"] as? String == crew.rawValue)
        #expect(try await announced()["alt_aliases"] as? [String] == [team.rawValue])
        await #expect(throws: (any Error).self, "an address of no room") { try await port.setMainAddress(alias("nowhere"), of: room) }

        try await port.removeAddress(crew, from: room)
        #expect(try await port.addresses(of: room).entries == [.init(alias: team, isMain: false, isAnnounced: true)])
        try await port.addAddress(crew, to: other)  // free again
        #expect(try await port.addresses(of: other).main == crew)

        #expect(await port.state(of: stage.room).canChangeAddresses == false)
        await #expect(throws: HaloError.forbidden) { try await port.addAddress(alias("guest"), to: stage.room) }
        #expect(try await port.addresses(of: stage.room).entries.isEmpty, "an address that can't be announced isn't left behind")
    }
}
