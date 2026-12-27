import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Who can join, and what new members see")
struct RoomSettingModelTests {
    private let port = FakeRoomAdminPort()
    private let model: RoomSettingModel<RoomJoinRule>

    init() throws { model = RoomJoinRuleView.makeModel(port: port, room: try RoomID("!r:x.org")) }

    @Test("a change shows once the server took it")
    func change() async {
        await model.load()
        #expect(model.value == .inviteOnly)
        await model.change(to: .askToJoin)
        #expect(port.joinRuleChanges == [.askToJoin] && model.value == .askToJoin && model.error == nil && model.saving == nil)
        await model.change(to: .askToJoin)
        #expect(port.joinRuleChanges.count == 1, "the current choice isn't sent again")
    }

    @Test("a refused change leaves the old value and says why")
    func refused() async {
        await model.load()
        port.failWrites(with: .forbidden)
        await model.change(to: .anyone)
        #expect(model.value == .inviteOnly && model.error?.contains("allowed") == true && model.saving == nil)
    }

    @Test("a rule somebody set meanwhile is shown, not overwritten")
    func changedMeanwhile() async {
        await model.load()
        port.setJoinRule(.members(of: ["!space:x.org"], canAsk: false))
        await model.change(to: .anyone)
        #expect(port.joinRuleChanges.isEmpty)
        #expect(model.value == .members(of: ["!space:x.org"], canAsk: false) && model.error != nil)
        // Now it was seen, so replacing it is the person's choice.
        await model.change(to: .anyone)
        #expect(model.value == .anyone)
    }

    @Test("a setting that can't be read is an error with nothing to choose")
    func unreadable() async {
        port.fail(with: .network(retryable: true))
        await model.load()
        guard case .failed = model.content else { Issue.record("expected a failure"); return }
        await model.change(to: .anyone)
        #expect(port.joinRuleChanges.isEmpty)
    }

    @Test("asking to join can't be chosen where the room's version has no requests; opening the chat to anyone is asked about")
    func joinChoices() {
        #expect(RoomJoinRuleView.choices(supportsRequests: true).allSatisfy { $0.isAvailable })
        #expect(RoomJoinRuleView.choices(supportsRequests: false).filter { !$0.isAvailable }.map(\.value) == [.askToJoin])
        #expect(RoomJoinRuleView.choices(supportsRequests: true).filter { $0.question != nil }.map(\.value) == [.anyone])
        #expect(RoomJoinRuleView.choices(supportsRequests: true).map(\.value) == RoomJoinRule.offered)
    }

    @Test("public directory listing reads current visibility, publishes changes, and reports errors")
    func directoryListing() async throws {
        let admin = FakeRoomAdminPort()
        let dirModel = RoomDirectoryListingView.makeModel(port: admin, room: try RoomID("!r:x.org"))
        await dirModel.load()
        #expect(dirModel.value == .unlisted)

        await dirModel.change(to: .listed)
        #expect(dirModel.value == .listed && admin.directoryVisibilityChanges == [.listed] && dirModel.error == nil)

        admin.failWrites(with: .forbidden)
        await dirModel.change(to: .unlisted)
        #expect(dirModel.value == .listed && dirModel.error == "Your server didn't allow changing the directory listing.")
    }
}
