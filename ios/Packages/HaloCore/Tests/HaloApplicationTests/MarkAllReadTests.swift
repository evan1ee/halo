import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

/// A read-marker port that counts how many rooms are being marked at once, to show "Mark all read" is bounded (M20-18).
private final class ConcurrencyProbePort: ReadMarkerPort {
    private struct State {
        var inFlight = 0
        var peak = 0
        var marked: [RoomID] = []
        var failing: Set<RoomID> = []
        var flags: [RoomID: Bool] = [:]
    }
    private let state = Mutex(State())

    var peak: Int { state.withLock { $0.peak } }
    var marked: [RoomID] { state.withLock { $0.marked } }
    var flags: [RoomID: Bool] { state.withLock { $0.flags } }
    func fail(_ room: RoomID) { state.withLock { _ = $0.failing.insert(room) } }

    func sendReceipt(room: RoomID, event: EventID, isPrivate: Bool) async throws(HaloError) {}
    func setFullyRead(room: RoomID, event: EventID) async throws(HaloError) {}

    func markRoomRead(room: RoomID, isPrivate: Bool) async throws(HaloError) -> EventID? {
        let fails = state.withLock { state -> Bool in
            state.inFlight += 1
            state.peak = max(state.peak, state.inFlight)
            return state.failing.contains(room)
        }
        for _ in 0..<5 { await Task.yield() }  // long enough for the other rooms in the batch to start
        state.withLock { $0.inFlight -= 1 }
        if fails { throw HaloError.network(retryable: true) }
        state.withLock { $0.marked.append(room) }
        return try? EventID("$latest-\(room.rawValue.dropFirst().prefix(while: { $0 != ":" }))")
    }

    func setMarkedUnread(room: RoomID, _ value: Bool) async throws(HaloError) {
        state.withLock { $0.flags[room] = value }
    }
}

@Suite("Mark all read (M20-18, D149)", .timeLimit(.minutes(1)))
struct MarkAllReadTests {
    private func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
        for _ in 0..<500_000 { if await condition() { return true }; await Task.yield() }
        return false
    }

    private func summary(
        _ name: String, notify: Int = 0, membership: Membership = .joined, marked: Bool = false, lowPriority: Bool = false,
        mode: NotificationMode = .allMessages
    ) throws -> RoomSummary {
        RoomSummary(
            id: try RoomID("!\(name):x.org"), name: name, isDirect: false, isEncrypted: false, membership: membership,
            read: RoomReadCounts(mode: mode, server: ServerCounts(notification: notify, highlight: 0), sdk: .zero, isMarkedUnread: marked),
            latestEvent: LatestEventRef(timestamp: Date(timeIntervalSince1970: 100), senderIsSelf: false), isLowPriority: lowPriority)
    }

    private func make(_ markers: any ReadMarkerPort) async -> (FakeRoomListPort, ReadStateCoordinator, FakeBadgePort) {
        let rooms = FakeRoomListPort()
        let list = RoomListCoordinator(port: rooms)
        let receipts = ReadReceiptCoordinator(port: markers)
        let port = FakeBadgePort()
        let readState = ReadStateCoordinator(rooms: list, records: FakeNotificationRecords(), port: port, receipts: receipts)
        await readState.begin()
        await list.start()
        return (rooms, readState, port)
    }

    @Test("every unread chat is read through the read-state path: counts, a quiet unread, a manual flag and a low-priority chat; read chats and invitations are left alone")
    func readsEveryUnreadChat() async throws {
        let markers = FakeReadMarkerPort()
        let (rooms, readState, port) = await make(markers)
        for name in ["counted", "quiet", "flagged", "tucked", "calm", "invite"] {
            markers.setLatestEvent(try EventID("$\(name)"), in: try RoomID("!\(name):x.org"))
        }
        try rooms.emit(.reset([
            try summary("counted", notify: 3),
            try summary("quiet", notify: 2, mode: .mute),
            try summary("flagged", marked: true),
            try summary("tucked", notify: 4, lowPriority: true),
            try summary("calm"),
            try summary("invite", notify: 1, membership: .invited),
        ]))
        // Low priority is out of the badge: 3 (counted) + 1 (flagged, a dot counts one) + 1 (the invitation); quiet is muted.
        #expect(await eventually { port.badge == 5 })
        #expect(await eventually { await readState.unreadRooms().count == 4 })
        let unread = Set(await readState.unreadRooms().map(\.rawValue))
        #expect(unread == ["!counted:x.org", "!quiet:x.org", "!flagged:x.org", "!tucked:x.org"])

        let result = await readState.markAllRead()
        #expect(result == ReadStateCoordinator.MarkAllReadResult(marked: 4, failed: 0))
        // The receipts went out per room (the same call as the swipe), and the manual flag was cleared.
        #expect(Set(markers.receipts.map(\.room.rawValue)) == unread)
        #expect(markers.unreadFlags[try RoomID("!flagged:x.org")] == false)
        // The server's echo of the cleared flag reaches the list with the next sync.
        try rooms.emit(.set(index: 2, try summary("flagged")))
        // The policy now sees the read positions: nothing shows unread; only the invitation is left in the badge.
        #expect(await eventually { port.badge == 1 })
        #expect(await eventually { await readState.unreadRooms().isEmpty })
        for state in await readState.roomStates.values where state.roomID.rawValue != "!invite:x.org" {
            #expect(!state.hasUnread && state.display == .none, "\(state.roomID.rawValue)")
        }
    }

    @Test("a chat that fails doesn't stop the others and is counted; a second run reads it")
    func failureDoesNotStopTheRest() async throws {
        let probe = ConcurrencyProbePort()
        let (rooms, readState, port) = await make(probe)
        try rooms.emit(.reset([try summary("a", notify: 1), try summary("b", notify: 1), try summary("c", notify: 1)]))
        #expect(await eventually { port.badge == 3 })
        probe.fail(try RoomID("!b:x.org"))
        let result = await readState.markAllRead()
        #expect(result == ReadStateCoordinator.MarkAllReadResult(marked: 2, failed: 1))
        #expect(await eventually { port.badge == 1 })
        #expect(Set(await readState.unreadRooms().map(\.rawValue)) == ["!b:x.org"])
    }

    @Test("with hundreds of unread chats it works a few at a time and reads them all")
    func hundredsAreBounded() async throws {
        let probe = ConcurrencyProbePort()
        let (rooms, readState, port) = await make(probe)
        let all = try (0..<300).map { try summary("r\($0)", notify: 1) }
        try rooms.emit(.reset(all))
        #expect(await eventually { port.badge == 300 })
        let result = await readState.markAllRead()
        #expect(result == ReadStateCoordinator.MarkAllReadResult(marked: 300, failed: 0))
        #expect(probe.peak > 1, "rooms are read in parallel")
        #expect(probe.peak <= ReadStateCoordinator.markAllReadConcurrency)
        #expect(probe.marked.count == 300)
        #expect(await eventually { port.badge == 0 })
    }

    @Test("nothing unread: no work, no failure")
    func nothingToDo() async throws {
        let markers = FakeReadMarkerPort()
        let (rooms, readState, port) = await make(markers)
        try rooms.emit(.reset([try summary("a"), try summary("b")]))
        #expect(await eventually { !port.history.isEmpty })
        let result = await readState.markAllRead()
        #expect(result == ReadStateCoordinator.MarkAllReadResult(marked: 0, failed: 0))
        #expect(markers.receipts.isEmpty)
    }
}
