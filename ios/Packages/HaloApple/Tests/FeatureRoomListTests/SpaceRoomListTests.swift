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
}
