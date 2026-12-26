import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomList

/// M20-18, D149: the "Low priority" section split and "Mark all read" from the chat list.
@MainActor
@Suite("RoomListViewModel unread tools (M20-18)")
struct RoomListUnreadToolsTests {
    private func summary(
        _ name: String, notify: Int = 0, lowPriority: Bool = false, favourite: Bool = false, direct: Bool = false, membership: Membership = .joined
    ) throws -> RoomSummary {
        RoomSummary(
            id: try RoomID("!\(name):x.org"), name: name, isDirect: direct, isEncrypted: false, membership: membership,
            read: RoomReadCounts(mode: .allMessages, server: ServerCounts(notification: notify, highlight: 0), sdk: .zero, isMarkedUnread: false),
            latestEvent: LatestEventRef(timestamp: Date(timeIntervalSince1970: 100), senderIsSelf: false), isFavourite: favourite, isLowPriority: lowPriority)
    }

    private struct Rig {
        let model: RoomListViewModel
        let readState: ReadStateCoordinator
        let markers: FakeReadMarkerPort
        let actions: FakeRoomPort
        let badge: FakeBadgePort
    }

    private func makeRig(_ rooms: [RoomSummary], pageSize: Int = 50) async throws -> Rig {
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: rooms))
        let markers = FakeReadMarkerPort()
        for room in rooms { markers.setLatestEvent(try EventID("$latest-\(room.id.rawValue.dropFirst().prefix(while: { $0 != ":" }))"), in: room.id) }
        let receipts = ReadReceiptCoordinator(port: markers)
        let badge = FakeBadgePort()
        let readState = ReadStateCoordinator(rooms: coordinator, records: FakeNotificationRecords(), port: badge, receipts: receipts)
        await readState.begin()
        let actions = FakeRoomPort(details: RoomDetails(
            id: try RoomID("!x:x.org"), name: nil, topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 0, notificationMode: .allMessages))
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, receipts: receipts, actions: actions, pageSize: pageSize)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        return Rig(model: model, readState: readState, markers: markers, actions: actions, badge: badge)
    }

    private func names(_ model: RoomListViewModel) -> [String] {
        guard case .loaded(_, let rows) = model.content else { return [] }
        return rows.map(\.name)
    }

    @Test("tagged chats leave the main list for the Low priority section, in list order; the main list pages without them")
    func sectionSplit() async throws {
        let rig = try await makeRig([
            try summary("a"), try summary("b", lowPriority: true), try summary("c"), try summary("d", lowPriority: true), try summary("e"),
        ], pageSize: 2)
        #expect(names(rig.model) == ["a", "c"])
        #expect(rig.model.canShowMore)  // "e" is still to come: the low-priority chats don't use up the page
        #expect(rig.model.lowPriorityRows.map(\.name) == ["b", "d"])
        #expect(rig.model.isLowPriorityExpanded == false)
        await rig.model.showMore()
        #expect(names(rig.model) == ["a", "c", "e"])
        #expect(!rig.model.canShowMore)
        // Every chat is still known (the left-room pruning and search look at all of them).
        #expect(rig.model.joinedRoomIDs.count == 5)
        #expect(rig.model.matchingRows(for: "b").map(\.name) == ["b"])
    }

    @Test("favourites come first, in list order, and take the first page; one that is also low priority stays in its section")
    func favouritesFirst() async throws {
        let rig = try await makeRig([
            try summary("inv", membership: .invited), try summary("a"), try summary("b", favourite: true), try summary("c"),
            try summary("d", lowPriority: true, favourite: true), try summary("e", favourite: true),
        ], pageSize: 4)
        #expect(names(rig.model) == ["inv", "b", "e", "a"])
        #expect(rig.model.lowPriorityRows.map(\.name) == ["d"])
        await rig.model.showMore()
        #expect(names(rig.model) == ["inv", "b", "e", "a", "c"])
        #expect(rig.model.allJoinedRows.map(\.name) == ["a", "b", "c", "d", "e"], "sharing and the quick switcher stay by latest activity")
    }

    @Test("a filter applies to both parts; an invitation is never in the section; no tagged chat leaves the section empty")
    func filtersAndInvites() async throws {
        let rig = try await makeRig([
            try summary("ann", direct: true), try summary("bea", lowPriority: true, direct: true),
            try summary("club"), try summary("dev", lowPriority: true), try summary("inv", lowPriority: true, membership: .invited),
        ])
        #expect(rig.model.lowPriorityRows.map(\.name) == ["bea", "dev"])
        #expect(!(rig.model.lowPriorityRows.contains { $0.isInvite }))
        rig.model.filter = .people
        await rig.model.listChanged(.loaded(roomCount: 5))
        #expect(names(rig.model) == ["ann"])
        #expect(rig.model.lowPriorityRows.map(\.name) == ["bea"])
        rig.model.filter = .rooms
        await rig.model.listChanged(.loaded(roomCount: 5))
        #expect(names(rig.model) == ["club"])
        #expect(rig.model.lowPriorityRows.map(\.name) == ["dev"])
        rig.model.filter = .invites
        await rig.model.listChanged(.loaded(roomCount: 5))
        #expect(rig.model.lowPriorityRows.isEmpty)
    }

    @Test("the section keeps each chat's own unread indicator: low priority leaves the badge, not the list")
    func indicatorsStay() async throws {
        let rig = try await makeRig([try summary("a", notify: 2), try summary("b", notify: 5, lowPriority: true)])
        for _ in 0..<200_000 where rig.badge.badge != 2 { await Task.yield() }
        #expect(rig.badge.badge == 2)
        for _ in 0..<200_000 where rig.model.lowPriorityRows.first?.display != .count(5) {
            await rig.model.listChanged(.loaded(roomCount: 2))
            await Task.yield()
        }
        #expect(rig.model.lowPriorityRows.first?.display == .count(5))
        #expect(rig.model.hasUnreadChats)
    }

    @Test("Low priority is a tag change through the room port, either way")
    func toggle() async throws {
        let rig = try await makeRig([try summary("a"), try summary("b", lowPriority: true)])
        guard case .loaded(_, let rows) = rig.model.content, let row = rows.first else { Issue.record("no row"); return }
        await rig.model.toggleLowPriority(row)
        await rig.model.toggleLowPriority(try #require(rig.model.lowPriorityRows.first))
        #expect(rig.actions.lowPriorityChanges.map(\.on) == [true, false])
        #expect(rig.actions.lowPriorityChanges.map(\.room.rawValue) == ["!a:x.org", "!b:x.org"])
    }

    @Test("Mark all read reads every unread chat, low-priority ones too, through the read-state coordinator; a failure is said once")
    func markAllRead() async throws {
        let rig = try await makeRig([
            try summary("a", notify: 3), try summary("b", notify: 1, lowPriority: true), try summary("c"),
        ])
        #expect(await eventuallyUnread(rig, count: 2))
        await rig.model.markAllRead()
        #expect(Set(rig.markers.receipts.map(\.room.rawValue)) == ["!a:x.org", "!b:x.org"])
        #expect(rig.model.actionError == nil)
        #expect(!rig.model.isMarkingAllRead)
        for _ in 0..<200_000 where rig.badge.badge != 0 { await Task.yield() }
        #expect(rig.badge.badge == 0)
        #expect(await rig.readState.unreadRooms().isEmpty)

        // Another unread chat arrives, but the server refuses: one message, not one per chat.
        let failing = try await makeRig([try summary("x", notify: 1), try summary("y", notify: 1)])
        #expect(await eventuallyUnread(failing, count: 2))
        failing.markers.failNextReceipts(with: [.network(retryable: true), .network(retryable: true)])
        await failing.model.markAllRead()
        #expect(failing.model.actionError == "Some chats couldn't be marked as read.")
    }

    private func eventuallyUnread(_ rig: Rig, count: Int) async -> Bool {
        for _ in 0..<200_000 {
            if await rig.readState.unreadRooms().count == count {
                await rig.model.listChanged(.loaded(roomCount: count))
                if rig.model.hasUnreadChats { return true }
            }
            await Task.yield()
        }
        return false
    }
}
