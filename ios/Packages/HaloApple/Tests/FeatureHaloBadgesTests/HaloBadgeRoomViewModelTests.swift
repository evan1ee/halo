import FeatureHaloBadges
import Foundation
import HaloApplication
import HaloBadgeRendering
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

private final class IDCounter: Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { $0 += 1; return $0 } }
}

@MainActor
private struct Room {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")
    static let bob = try! UserID("@bob:x.org")
    static let carol = try! UserID("@carol:x.org")
    static let id = try! RoomID("!room:x.org")
    // swiftlint:enable force_try

    let server = FakeHaloBadgeServer()
    private let counter = IDCounter()

    init() {
        server.join(Self.alice, Self.id, powerLevel: 100)
        server.join(Self.bob, Self.id)
        server.join(Self.carol, Self.id)
    }

    func model(_ user: UserID) -> HaloBadgeRoomViewModel {
        let counter = counter
        let service = HaloBadgeService(transport: FakeHaloBadgeTransport(server: server, user: user), outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges(),
                                       newID: { "generated_id_\(counter.next())" })
        let bob = Self.bob, carol = Self.carol
        return HaloBadgeRoomViewModel(service: service, room: Self.id, environment: HaloBadgeRoomEnvironment(
            displayName: { user, _ in user == bob ? "Bob" : user == carol ? "Carol" : nil },
            roomName: { _ in "Launch Crew" }))
    }
}

@MainActor
@Suite("HaloBadge room view model")
struct HaloBadgeRoomViewModelTests {
    @Test func adminCreatesAwardsAndRecipientAccepts() async throws {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        #expect(alice.isAdmin)
        #expect(alice.canOfferSetUp)  // anchors still allowed at the default moderator level
        #expect(await alice.create(name: "  Helper ", description: "", template: HaloBadgeCatalog.entries[0].template))
        let badge = try #require(alice.activeBadges.first)
        #expect(badge.current.definition.name == "Helper")

        let candidates = alice.candidates(for: badge.badgeID)
        #expect(candidates.map(\.name) == ["Bob", "Carol"])
        #expect(!candidates.contains { $0.id == Room.alice })
        #expect(await alice.award(badge.badgeID, to: [Room.bob], message: "Thanks!"))
        #expect(alice.candidates(for: badge.badgeID).first { $0.id == Room.bob }?.eligibility == .alreadyHolds)

        let bob = room.model(Room.bob)
        await bob.load()
        #expect(!bob.isAdmin)
        let pending = try #require(bob.pending.first)
        #expect(pending.message == "Thanks!")
        #expect(bob.name(of: Room.alice) == "alice")
        #expect(await bob.respond(.accept, to: pending))
        #expect(bob.pending.isEmpty)
        #expect(bob.shelf.current.map(\.badgeID) == [badge.badgeID])

        // Carol sees Bob's badge, without the message.
        let carol = room.model(Room.carol)
        await carol.load()
        let bobs = carol.shelf(of: Room.bob).current
        #expect(bobs.count == 1)
        #expect(bobs.first?.message == nil)
    }

    @Test func nonAdminActionsShowAnError() async {
        let room = Room()
        let bob = room.model(Room.bob)
        await bob.load()
        #expect(await bob.create(name: "Mine", description: "", template: HaloBadgeCatalog.entries[1].template) == false)
        #expect(bob.actionError != nil)
        #expect(bob.badges.isEmpty)
    }

    @Test func revokeRemovesFromCollectionAndKeepsHistory() async throws {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        await alice.create(name: "Star", description: "Shines", template: HaloBadgeCatalog.entries[4].template)
        let badge = try #require(alice.activeBadges.first).badgeID
        await alice.award(badge, to: [Room.carol], message: "")
        let carol = room.model(Room.carol)
        await carol.load()
        await carol.respond(.accept, to: try #require(carol.pending.first))

        await alice.load()
        let grant = try #require(alice.history(of: badge).first)
        #expect(grant.status == .accepted)
        #expect(await alice.revoke(grant, reason: "Mistake"))
        #expect(alice.history(of: badge).first?.status == .revoked)
        #expect(alice.history(of: badge).first?.revocation?.reason == "Mistake")

        await carol.load()
        #expect(carol.shelf.current.isEmpty)
    }

    @Test func setUpRestrictsToAdmins() async {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        #expect(await alice.setUp())
        #expect(!alice.canOfferSetUp)
        #expect(room.server.anchorLevel(in: Room.id) == HaloBadgeProtocol.adminLevel)
    }

    @Test func archivedBadgeCantBeAwarded() async throws {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        await alice.create(name: "Old", description: "", template: HaloBadgeCatalog.entries[2].template)
        let badge = try #require(alice.activeBadges.first).badgeID
        #expect(await alice.archive(badge))
        #expect(alice.activeBadges.isEmpty)
        #expect(alice.badge(badge)?.isArchived == true)
        #expect(alice.candidates(for: badge).allSatisfy { $0.eligibility == .badgeArchived })
        #expect(await alice.award(badge, to: [Room.bob], message: "") == false)
        #expect(alice.actionError != nil)
    }
}

@MainActor
@Suite("HaloBadge collect")
struct HaloBadgeCollectTests {
    @Test func acceptingMarksTheBadgeForItsWelcomeAndDecliningDoesNot() async throws {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        await alice.create(name: "Spark", description: "", template: HaloBadgeCatalog.entries[2].template)
        await alice.create(name: "Star", description: "", template: HaloBadgeCatalog.entries[4].template)
        for badge in alice.activeBadges { await alice.award(badge.badgeID, to: [Room.bob], message: "") }

        let bob = room.model(Room.bob)
        await bob.load()
        #expect(bob.pending.count == 2)
        let declined = try #require(bob.pending.first)
        await bob.respond(.decline, to: declined)
        #expect(bob.recentlyCollected == nil)
        let accepted = try #require(bob.pending.first)
        await bob.respond(.accept, to: accepted)
        #expect(bob.recentlyCollected == accepted.id)
        #expect(bob.shelf.current.map(\.id) == [accepted.id])
    }
}

@MainActor
@Suite("HaloBadge collection across chats")
struct HaloBadgeAllChatsTests {
    @Test func listsOnlyChatsWithMyBadges() async throws {
        let room = Room()
        let alice = room.model(Room.alice)
        await alice.load()
        await alice.create(name: "Spark", description: "", template: HaloBadgeCatalog.entries[2].template)
        let badge = try #require(alice.activeBadges.first).badgeID
        await alice.award(badge, to: [Room.bob], message: "")
        let quiet = try RoomID("!quiet:x.org")
        room.server.join(Room.bob, quiet)

        let launch = Room.id
        func collection(_ user: UserID) -> HaloBadgeCollectionViewModel {
            let service = HaloBadgeService(transport: FakeHaloBadgeTransport(server: room.server, user: user), outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges())
            return HaloBadgeCollectionViewModel(service: service, environment: HaloBadgeCollectionEnvironment(
                rooms: { [HaloBadgeCollectionRoom(id: quiet, name: "Quiet"), HaloBadgeCollectionRoom(id: launch, name: "Launch Crew")] },
                displayName: { _, _ in "Alice" }))
        }

        let bob = collection(Room.bob)
        await bob.load()
        #expect(!bob.isLoading)
        #expect(bob.sections.map(\.room.name) == ["Launch Crew"])
        let pending = try #require(bob.sections.first?.pending.first)
        #expect(bob.issuerName(pending) == "Alice")
        #expect(bob.sections.first?.collected.isEmpty == true)

        let bobsRoom = room.model(Room.bob)
        await bobsRoom.load()
        await bobsRoom.respond(.accept, to: pending)
        await bob.load()
        #expect(bob.sections.first?.pending.isEmpty == true)
        #expect(bob.sections.first?.collected.map(\.badgeID) == [badge])

        // Carol has nothing of her own, though the chat has badges.
        let carol = collection(Room.carol)
        await carol.load()
        #expect(carol.sections.isEmpty)
        #expect(carol.unreadableRooms == 0)
    }
}
