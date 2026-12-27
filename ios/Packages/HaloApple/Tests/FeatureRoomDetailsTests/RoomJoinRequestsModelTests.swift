import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Answering requests to join")
struct RoomJoinRequestsModelTests {
    private let admin = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), canInvite: true, canRemove: true))
    private let rooms: FakeRoomPort
    private let model: RoomJoinRequestsModel

    init() throws {
        let room = try RoomID("!r:x.org")
        rooms = FakeRoomPort(details: RoomDetails(
            id: room, name: "General", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 1, notificationMode: .allMessages))
        model = RoomJoinRequestsModel(admin: admin, rooms: rooms, room: room)
    }

    private func request(_ name: String) throws -> RoomJoinRequest {
        RoomJoinRequest(id: try EventID("$\(name)"), user: try UserID("@\(name):x.org"), displayName: name)
    }

    /// Reads what the port says until now, and stops.
    private func read() async {
        let following = Task { await model.follow() }
        while admin.followerCount == 0 { await Task.yield() }
        admin.finishJoinRequests()
        await following.value
    }

    @Test("the list follows what sync reports")
    func follows() async throws {
        let ann = try request("ann"), bob = try request("bob")
        admin.setJoinRequests([ann])
        #expect(!model.hasLoaded)
        let following = Task { await model.follow() }
        while admin.followerCount == 0 { await Task.yield() }
        admin.setJoinRequests([ann, bob])
        admin.setJoinRequests([bob])
        admin.finishJoinRequests()
        await following.value
        #expect(model.requests == [bob] && model.hasLoaded)
    }

    @Test("approving invites, declining removes, and the request goes only when the server took the answer")
    func answers() async throws {
        let ann = try request("ann"), bob = try request("bob")
        admin.setJoinRequests([ann, bob])
        await read()

        rooms.fail(with: .network(retryable: true))
        await model.approve(ann)
        #expect(model.requests == [ann, bob] && model.answerError != nil && model.answering == nil)

        rooms.fail(with: nil)
        await model.approve(ann)
        #expect(rooms.sentInvites == [[ann.user]])
        #expect(model.requests == [bob] && model.answerError == nil)
        await model.decline(bob)
        #expect(rooms.removedMembers.map(\.user) == [bob.user])
        #expect(model.requests.isEmpty)
    }

    @Test("an answered request stays away until sync catches up; asking again shows a new one")
    func answeredStaysAway() async throws {
        let ann = try request("ann")
        admin.setJoinRequests([ann])
        await read()
        await model.decline(ann)
        await read()
        #expect(model.requests.isEmpty)
        let again = RoomJoinRequest(id: try EventID("$ann2"), user: ann.user)
        admin.setJoinRequests([again])
        await read()
        #expect(model.requests == [again])
    }

    @Test("a request somebody else answered is not answered again")
    func goneMeanwhile() async throws {
        let ann = try request("ann")
        admin.setJoinRequests([ann])
        await read()
        admin.setJoinRequests([])
        await read()
        await model.decline(ann)
        #expect(rooms.removedMembers.isEmpty)
    }

    @Test("people who may not answer see no requests; one level gives one answer")
    func gated() async throws {
        let ann = try request("ann")
        admin.setJoinRequests([ann])
        admin.setState(.none)
        await read()
        #expect(model.requests.isEmpty)
        admin.setState(RoomAdminState(canRemove: true))
        await read()
        #expect(model.requests == [ann])
        await model.approve(ann)
        #expect(rooms.sentInvites.isEmpty)
    }

    @Test("a screen that has gone away writes nothing over what the next one shows")
    func cancelled() async throws {
        let ann = try request("ann")
        admin.setJoinRequests([ann])
        await read()
        admin.setState(.none)
        let leaving = Task { await model.follow() }
        leaving.cancel()
        await leaving.value
        #expect(model.requests == [ann] && model.answers.canApprove)
    }

    @Test("a list that can't be read is an error, not an empty list")
    func failure() async {
        admin.fail(with: .network(retryable: true))
        await model.follow()
        #expect(!model.hasLoaded && model.loadError != nil)
    }
}
