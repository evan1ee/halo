import FeatureHaloBadges
import Foundation
import HaloApplication
import HaloBadgeRendering
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

private final class FailingReadBadgeTransport: HaloBadgeTransportPort {
    private let base: FakeHaloBadgeTransport
    private let failingRoom: RoomID

    init(base: FakeHaloBadgeTransport, failingRoom: RoomID) {
        self.base = base
        self.failingRoom = failingRoom
    }

    func me() async -> UserID? { await base.me() }
    func canAdminister(in room: RoomID) async -> Bool { await base.canAdminister(in: room) }
    func canSetUp(in room: RoomID) async -> Bool { await base.canSetUp(in: room) }
    func anchorLevel(in room: RoomID) async -> Int64? { await base.anchorLevel(in: room) }
    func hasRecords(in room: RoomID) async -> Bool { await base.hasRecords(in: room) }
    func isEncrypted(_ room: RoomID) async -> Bool { await base.isEncrypted(room) }
    func members(of room: RoomID) async throws(HaloError) -> Set<UserID> { try await base.members(of: room) }
    func send(_ event: HaloBadgeOutgoing, in room: RoomID) async throws(HaloError) -> EventID { try await base.send(event, in: room) }
    func anchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, in room: RoomID) async throws(HaloError) {
        try await base.anchor(key, event: event, hash: hash, in: room)
    }
    func notify(_ notice: HaloBadgeNotice, in room: RoomID) async throws(HaloError) { try await base.notify(notice, in: room) }
    func requireAnchorLevel(_ level: Int64, in room: RoomID) async throws(HaloError) { try await base.requireAnchorLevel(level, in: room) }
    func read(room: RoomID) async throws(HaloError) -> HaloBadgeRoomRead {
        if room == failingRoom { throw .network(retryable: true) }
        return try await base.read(room: room)
    }
}

@MainActor
@Suite("HaloBadgeCollectionViewModel")
struct HaloBadgeCollectionViewModelTests {
    @Test("parallel load preserves room order and counts unreadable rooms")
    func parallelLoadPreservesOrderAndErrors() async throws {
        let alice = try UserID("@alice:x.org")
        let bob = try UserID("@bob:x.org")
        let roomA = try RoomID("!a:x.org")
        let roomB = try RoomID("!b:x.org")
        let roomC = try RoomID("!c:x.org")
        let server = FakeHaloBadgeServer()
        for room in [roomA, roomB, roomC] {
            server.join(alice, room, powerLevel: 100)
            server.join(bob, room)
        }

        let adminService = HaloBadgeService(transport: FakeHaloBadgeTransport(server: server, user: alice), outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges())
        for room in [roomA, roomB, roomC] {
            let adminVM = HaloBadgeRoomViewModel(
                service: adminService,
                room: room,
                environment: HaloBadgeRoomEnvironment(displayName: { _, _ in nil }, roomName: { _ in room.rawValue })
            )
            await adminVM.load()
            #expect(await adminVM.create(name: "Badge \(room.rawValue)", description: "", template: HaloBadgeCatalog.entries[0].template))
            let badgeID = try #require(adminVM.activeBadges.first?.badgeID)
            #expect(await adminVM.award(badgeID, to: [bob], message: ""))
        }

        let transport = FailingReadBadgeTransport(base: FakeHaloBadgeTransport(server: server, user: bob), failingRoom: roomB)
        let service = HaloBadgeService(transport: transport, outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges())
        let vm = HaloBadgeCollectionViewModel(
            service: service,
            environment: HaloBadgeCollectionEnvironment(rooms: {
                [
                    HaloBadgeCollectionRoom(id: roomA, name: "Alpha"),
                    HaloBadgeCollectionRoom(id: roomB, name: "Beta"),
                    HaloBadgeCollectionRoom(id: roomC, name: "Gamma"),
                ]
            })
        )
        await vm.load()
        #expect(!vm.isLoading)
        #expect(vm.unreadableRooms == 1)
        #expect(vm.sections.map(\.room.id) == [roomA, roomC])
    }
}
