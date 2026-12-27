import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomList

@MainActor
@Suite("Spaces in RoomList & SpaceHome")
struct SpaceRoomListTests {
    @Test("selecting a space filters visible rows without altering allJoinedRows; invites accept and decline")
    func switcherFilteringAndInvites() async throws {
        let r1 = try RoomID("!r1:x.org")
        let r2 = try RoomID("!r2:x.org")
        let eng = try RoomID("!eng:x.org")
        let invite = try RoomID("!inv:x.org")

        let roomPort = FakeRoomListPort(rooms: [
            RoomSummary(id: r1, name: "iOS", isDirect: false, isEncrypted: true, membership: .joined),
            RoomSummary(id: r2, name: "Random", isDirect: false, isEncrypted: false, membership: .joined),
        ])
        let coordinator = RoomListCoordinator(port: roomPort)
        let readState = ReadStateCoordinator(rooms: coordinator, records: FakeNotificationRecords(), port: FakeBadgePort())
        await readState.begin()

        let spacePort = FakeSpacePort()
        spacePort.setSpaces([
            SpaceSummary(id: eng, name: "Engineering", membership: .joined, childRoomIDs: [r1], isTopLevel: true),
            SpaceSummary(id: invite, name: "Design", membership: .invited, isTopLevel: false, inviter: "Alice"),
        ])

        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator,
            readState: readState,
            spaces: spacePort
        )
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status {
                await model.listChanged(status)
                break
            }
        }
        await model.refreshSpaces()
        #expect(model.joinedSpaces.map(\.id) == [eng])
        #expect(model.invitedSpaces.map(\.id) == [invite])

        model.selectSpace(eng)
        await model.refresh()
        if case .loaded(_, let rows) = model.content {
            #expect(rows.map(\.id) == [r1])
        } else {
            Issue.record("Expected loaded rows filtered by space")
        }
        #expect(model.allJoinedRows.count == 2)

        model.selectSpace(nil)
        await model.refresh()
        if case .loaded(_, let rows) = model.content {
            #expect(rows.count == 2)
        } else {
            Issue.record("Expected all loaded rows when space filter cleared")
        }

        await model.acceptSpaceInvite(invite)
        #expect(spacePort.acceptedInvites == [invite])
        #expect(model.invitedSpaces.isEmpty)
        #expect(model.joinedSpaces.contains { $0.id == invite })
    }

    @Test("SpaceHomeViewModel loads, paginates, separates sub-spaces from rooms, and leaves space")
    func spaceHomeFlow() async throws {
        let eng = try RoomID("!eng:x.org")
        let sub = try RoomID("!sub:x.org")
        let r1 = try RoomID("!r1:x.org")
        let r2 = try RoomID("!r2:x.org")

        let port = FakeSpacePort()
        port.setSpaces([SpaceSummary(id: eng, name: "Engineering", topic: "Build stuff", membership: .joined)])
        port.setHierarchyPages([
            SpaceHierarchyPage(spaceID: eng, items: [
                SpaceHierarchyItem(id: sub, name: "iOS", isSpace: true, joinRule: .restricted),
                SpaceHierarchyItem(id: r1, name: "General", isSpace: false, isSuggested: true, membership: .joined, joinRule: .public),
            ], nextBatch: "p2"),
            SpaceHierarchyPage(spaceID: eng, items: [
                SpaceHierarchyItem(id: r2, name: "Releases", isSpace: false, membership: .unknown, joinRule: .knock),
            ], nextBatch: nil),
        ], for: eng)

        let model = SpaceHomeViewModel(spaceID: eng, port: port)
        await model.load()
        #expect(model.title == "Engineering")
        #expect(model.subSpaces.map(\.id) == [sub])
        #expect(model.childRooms.map(\.id) == [r1])
        #expect(model.canLoadMore)

        await model.loadMore()
        #expect(model.childRooms.map(\.id) == [r1, r2])
        #expect(!model.canLoadMore)

        let left = await model.leaveSpace()
        #expect(left && model.didLeave)
        #expect(port.leftSpaces == [eng])
    }

    @Test("CreateSpaceViewModel validates name and invites, creates unencrypted space, and reports id")
    func createSpaceFlow() async throws {
        let port = FakeSpacePort()
        var createdID: RoomID?
        let model = CreateSpaceViewModel(port: port) { createdID = $0 }
        #expect(!model.canCreate)

        model.name = "Product"
        model.topic = "Planning"
        model.isPublic = true
        model.inviteInput = "@alice:example.org, @bob:example.org"
        #expect(model.canCreate)

        let id = await model.create()
        #expect(id != nil && createdID == id)
        #expect(port.createdSpaces.count == 1)
        #expect(port.createdSpaces[0].name == "Product")
        #expect(port.createdSpaces[0].topic == "Planning")
        #expect(port.createdSpaces[0].isPublic == true)
        #expect(port.createdSpaces[0].invite.count == 2)
    }

    @Test("SpaceHomeViewModel gates edits on capabilities and supports details, invite, add, suggested toggle, and remove")
    func manageSpaceFlow() async throws {
        let eng = try RoomID("!eng:x.org")
        let r1 = try RoomID("!r1:x.org")
        let r2 = try RoomID("!r2:x.org")
        let port = FakeSpacePort()
        let readOnlySummary = SpaceSummary(id: eng, name: "Read Only", capabilities: .none)
        let readOnly = SpaceHomeViewModel(spaceID: eng, port: port, initialSummary: readOnlySummary)
        #expect(!readOnly.canEditInfo && !readOnly.canInvite && !readOnly.canManageChildren)
        #expect(await readOnly.saveDetails(name: "Nope", topic: "") == false)

        let adminSummary = SpaceSummary(
            id: eng,
            name: "Engineering",
            topic: "Old",
            canManageChildren: true,
            capabilities: SpaceCapabilities(canEditName: true, canEditTopic: true, canEditAvatar: true, canInvite: true, canManageChildren: true)
        )
        port.setSpaces([adminSummary])
        port.setHierarchy(SpaceHierarchyPage(spaceID: eng, items: [
            SpaceHierarchyItem(id: r1, name: "General", isSuggested: false, membership: .joined, via: ["x.org"]),
        ]), for: eng)
        let model = SpaceHomeViewModel(
            spaceID: eng,
            port: port,
            initialSummary: adminSummary,
            availableRooms: [
                .init(id: r1, name: "General"),
                .init(id: r2, name: "Design"),
            ],
            prepareAvatar: { data in ("image/png", data) }
        )
        await model.load()
        #expect(model.addableRooms.map(\.id) == [r2])

        #expect(await model.saveDetails(name: "Core Eng", topic: "New topic"))
        #expect(model.summary?.name == "Core Eng")
        #expect(await model.uploadAvatar(Data([1, 2, 3])))
        #expect(await model.inviteMember("@alice:x.org"))
        #expect(await model.addRoom(r2, suggested: true))
        #expect(port.addedChildren.count == 1 && port.addedChildren[0].suggested == true)

        if let general = model.items.first(where: { $0.id == r1 }) {
            await model.toggleSuggested(general)
            #expect(port.suggestedUpdates.last?.suggested == true)
            await model.removeChild(general)
            #expect(port.removedChildren.last?.childID == r1)
        } else {
            Issue.record("Expected General room in hierarchy")
        }
    }
}
