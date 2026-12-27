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
}
