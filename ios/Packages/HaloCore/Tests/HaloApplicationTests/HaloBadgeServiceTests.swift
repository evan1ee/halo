import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

/// End-to-end over the fake homeserver: each person (and each device) is its own `HaloBadgeService`.
private struct World {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")  // admin, PL 100
    static let mod = try! UserID("@mod:x.org")  // moderator, PL 50
    static let bob = try! UserID("@bob:x.org")
    static let carol = try! UserID("@carol:y.org")
    static let eve = try! UserID("@eve:x.org")
    static let outsider = try! UserID("@outsider:z.org")
    static let room = try! RoomID("!room:x.org")
    static let otherRoom = try! RoomID("!other:x.org")
    // swiftlint:enable force_try
    static let artwork = HaloBadgeArtwork.template(HaloBadgeTemplate(shape: .shield, material: .silver, symbol: "star.fill"))

    let server = FakeHaloBadgeServer()
    private let counter = IDCounter()

    init() {
        for (user, level) in [(Self.alice, Int64(100)), (Self.mod, 50), (Self.bob, 0), (Self.carol, 0), (Self.eve, 0)] {
            server.join(user, Self.room, powerLevel: level)
        }
        server.join(Self.alice, Self.otherRoom, powerLevel: 100)
    }

    /// A device of `user`, with its own outbox.
    func device(_ user: UserID, outbox: FakeHaloBadgeOutbox = FakeHaloBadgeOutbox(), identities: FakeIdentityChanges = FakeIdentityChanges()) -> HaloBadgeService {
        let counter = counter
        return HaloBadgeService(transport: FakeHaloBadgeTransport(server: server, user: user), outbox: outbox, identities: identities, now: { 5_000 },
                                newID: { "generated_id_\(counter.next())" })
    }

    func snapshot(_ user: UserID) async throws -> HaloBadgeRoomSnapshot { try await device(user).snapshot(of: Self.room) }
}

private typealias W = World

private final class IDCounter: Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { $0 += 1; return $0 } }
}

@Suite("HaloBadgeService — functional")
struct HaloBadgeServiceFunctionalTests {
    @Test func createEditArchiveAndAward() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "Always there", artwork: W.artwork, in: W.room)
        try await alice.editBadge(badge, name: "Super Helper", description: "Always there", artwork: W.artwork, in: W.room)
        let awardID = try await alice.award(badge, to: [W.bob, W.carol], message: "  Thanks for the launch  ", in: W.room)

        var snapshot = try await world.snapshot(W.alice)
        #expect(snapshot.state.badges[badge]?.current.definition.name == "Super Helper")
        #expect(snapshot.state.grants.map(\.recipient) == [W.bob, W.carol])
        #expect(snapshot.state.grants.allSatisfy { $0.awardID == awardID && $0.message == "Thanks for the launch" && $0.status == .pending })
        #expect(snapshot.inFlight.isEmpty)
        #expect(world.server.notices(in: W.room).map(\.recipients) == [[W.bob, W.carol]])

        try await alice.archiveBadge(badge, in: W.room)
        snapshot = try await world.snapshot(W.alice)
        #expect(snapshot.state.badges[badge]?.isArchived == true)
        #expect(snapshot.state.grants.count == 2)
        await #expect(throws: HaloError.invalidInput("BADGE_ARCHIVED")) { try await alice.award(badge, to: [W.eve], message: nil, in: W.room) }
    }

    @Test func acceptDeclineRevokeAndCollection() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob, W.carol], message: nil, in: W.room)

        let bobGrant = try #require(try await world.snapshot(W.bob).pending.first)
        try await world.device(W.bob).respond(.accept, to: bobGrant)
        let carolGrant = try #require(try await world.snapshot(W.carol).pending.first)
        try await world.device(W.carol).respond(.decline, to: carolGrant)

        #expect(try await world.snapshot(W.bob).shelf.current.map(\.badgeID) == [badge])
        #expect(try await world.snapshot(W.carol).shelf.count == 0)

        let accepted = try #require(try await world.snapshot(W.alice).state.grants.first { $0.recipient == W.bob })
        try await alice.revoke(accepted, reason: "Given by mistake", in: W.room)
        try await alice.revoke(accepted, reason: "again", in: W.room)  // stale copy: a second anchor would only overwrite the first
        let revoked = try #require(try await world.snapshot(W.bob).state.grants.first { $0.recipient == W.bob })
        #expect(revoked.status == .revoked)
        #expect(revoked.revocation?.wasAccepted == true)
        #expect(try await world.snapshot(W.bob).shelf.count == 0)
    }
}

@Suite("HaloBadgeService — authorization")
struct HaloBadgeServiceAuthorizationTests {
    @Test func setUpRestrictsBadgesToAdmins() async throws {
        let world = World()
        #expect(try await world.snapshot(W.mod).viewer.isAdmin)  // state_default: moderators until set up
        try await world.device(W.alice).setUp(in: W.room)
        #expect(world.server.anchorLevel(in: W.room) == 100)
        #expect(try await world.snapshot(W.mod).viewer.isAdmin == false)
        await #expect(throws: HaloError.forbidden) {
            try await world.device(W.mod).createBadge(name: "Mine", description: "", artwork: W.artwork, in: W.room)
        }
        await #expect(throws: HaloError.forbidden) { try await world.device(W.mod).setUp(in: W.room) }
    }

    @Test func nonAdminCannotCreateOrAwardEvenBypassingTheClient() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        let definition = try #require(try await world.snapshot(W.alice).state.badges[badge]?.current.eventID)
        await #expect(throws: HaloError.forbidden) { try await world.device(W.eve).award(badge, to: [W.eve], message: nil, in: W.room) }

        // A modified client: Eve sends the award herself and tries to anchor it. The homeserver refuses the anchor.
        let forged = try HaloBadgeWire.award(HaloBadgeAward(awardID: "award_forged", badgeID: badge, definition: definition, recipients: [W.eve],
                                                            message: nil), salt: "salt_forged_1")
        let eventID = try world.server.rawSend(forged, as: W.eve, in: W.room)
        #expect(throws: HaloError.forbidden) {
            try world.server.rawAnchor(.award(awardID: "award_forged"), event: eventID, hash: forged.hash(sender: W.eve, room: W.room), as: W.eve,
                                       in: W.room)
        }
        #expect(try await world.snapshot(W.eve).state.grants.isEmpty)
    }

    @Test func nonMemberCannotBeAwardedOrAccept() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        await #expect(throws: HaloError.invalidInput("BADGE_RECIPIENT_NOT_MEMBER")) {
            try await alice.award(badge, to: [W.outsider], message: nil, in: W.room)
        }
        await #expect(throws: HaloError.invalidInput("BADGE_RECIPIENT_ISSUER")) { try await alice.award(badge, to: [W.alice], message: nil, in: W.room) }

        // Even an anchored award to a non-member can never be accepted: the homeserver rejects a non-member's send.
        let definition = try #require(try await world.snapshot(W.alice).state.badges[badge]?.current.eventID)
        let award = try HaloBadgeWire.award(HaloBadgeAward(awardID: "award_outside", badgeID: badge, definition: definition, recipients: [W.outsider],
                                                           message: nil), salt: "salt_outside_1")
        let eventID = try world.server.rawSend(award, as: W.alice, in: W.room)
        try world.server.rawAnchor(.award(awardID: "award_outside"), event: eventID, hash: award.hash(sender: W.alice, room: W.room), as: W.alice, in: W.room)
        let grant = try #require(try await world.snapshot(W.alice).state.grants.first { $0.recipient == W.outsider })
        await #expect(throws: HaloError.forbidden) { try await world.device(W.outsider).respond(.accept, to: grant) }
        #expect(try await world.snapshot(W.alice).state.grants.first { $0.recipient == W.outsider }?.status == .pending)
    }

    @Test func onlyTheRecipientCanAnswer() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let grant = try #require(try await world.snapshot(W.alice).state.grants.first)
        await #expect(throws: HaloError.forbidden) { try await world.device(W.eve).respond(.decline, to: grant) }
        // A modified client sending Eve's answer anyway: readers ignore it.
        _ = try world.server.rawSend(try HaloBadgeWire.response(HaloBadgeResponse(award: grant.awardEventID, answer: .decline, opID: "op_eve_decline")),
                                     as: W.eve, in: W.room)
        #expect(try await world.snapshot(W.bob).pending.count == 1)
    }

    @Test func badgeFromAnotherRoomCannotBeAwardedHere() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let foreign = try await alice.createBadge(name: "Elsewhere", description: "", artwork: W.artwork, in: W.otherRoom)
        await #expect(throws: HaloError.notFound) { try await alice.award(foreign, to: [W.bob], message: nil, in: W.room) }
    }

    @Test func demotionDoesNotRewriteHistory() async throws {
        let world = World()
        let mod = world.device(W.mod)
        let badge = try await mod.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await mod.award(badge, to: [W.bob], message: nil, in: W.room)
        world.server.setPowerLevel(0, for: W.mod, in: W.room)
        #expect(try await world.snapshot(W.bob).pending.count == 1)
    }
}

@Suite("HaloBadgeService — integrity")
struct HaloBadgeServiceIntegrityTests {
    @Test func duplicateAwardIsRefused() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        await #expect(throws: HaloError.invalidInput("BADGE_RECIPIENT_ALREADY_HOLDS")) {
            try await alice.award(badge, to: [W.carol, W.bob], message: nil, in: W.room)
        }
    }

    @Test func acceptOnTwoDevicesCountsOnce() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let phone = world.device(W.bob), tablet = world.device(W.bob)
        // Both devices loaded the award while it was pending.
        let grant = try #require(try await phone.snapshot(of: W.room).pending.first)
        try await phone.respond(.accept, to: grant)
        try await tablet.respond(.decline, to: grant)
        let tabletView = try await tablet.snapshot(of: W.room)
        #expect(tabletView.state.grants.count == 1)
        #expect(tabletView.state.grants.first?.status == .accepted)
        #expect(tabletView.shelf.count == 1)
    }

    @Test func offlineAnswerIsKeptAndFinishedOnResume() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let outbox = FakeHaloBadgeOutbox()
        let bob = world.device(W.bob, outbox: outbox)
        let grant = try #require(try await bob.snapshot(of: W.room).pending.first)

        world.server.setOffline(W.bob, true)
        try await bob.respond(.accept, to: grant)  // queued, not an error
        #expect(outbox.entries.map(\.step) == [.send])
        world.server.setOffline(W.bob, false)
        // A relaunch: a new service over the same persisted outbox.
        let relaunched = world.device(W.bob, outbox: outbox)
        await relaunched.resume()
        #expect(outbox.entries.isEmpty)
        #expect(try await relaunched.snapshot(of: W.room).shelf.count == 1)
    }

    @Test func offlineAwardIsRefusedBeforeAnythingIsQueued() async throws {
        let world = World()
        let outbox = FakeHaloBadgeOutbox()
        let alice = world.device(W.alice, outbox: outbox)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        world.server.setOffline(W.alice, true)
        await #expect(throws: HaloError.network(retryable: true)) { try await alice.award(badge, to: [W.bob], message: nil, in: W.room) }
        world.server.setOffline(W.alice, false)
        // Awarding reads the room first (eligibility needs current state), so offline nothing is queued and the error says why.
        #expect(outbox.entries.isEmpty)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        #expect(try await world.snapshot(W.bob).pending.count == 1)
        #expect(outbox.entries.isEmpty)
    }

    @Test func interruptedBetweenSendAndAnchorIsNotAnAwardUntilResumed() async throws {
        let world = World()
        let outbox = FakeHaloBadgeOutbox()
        let alice = world.device(W.alice, outbox: outbox)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        let definition = try #require(try await alice.snapshot(of: W.room).state.badges[badge]?.current.eventID)

        // The award event reached the server, then the app died before anchoring it.
        let award = try HaloBadgeWire.award(HaloBadgeAward(awardID: "award_crash", badgeID: badge, definition: definition, recipients: [W.bob],
                                                           message: nil), salt: "salt_crash_1")
        let eventID = try world.server.rawSend(award, as: W.alice, in: W.room)
        try await outbox.record(HaloBadgeOutboxEntry(room: W.room, outgoing: award, anchorKey: .award(awardID: "award_crash"), notify: [W.bob],
                                                     step: .anchor, eventID: eventID, attemptedAt: 1))
        #expect(try await world.snapshot(W.bob).pending.isEmpty)
        #expect(try await alice.snapshot(of: W.room).inFlight.count == 1)

        await alice.resume()
        #expect(try await world.snapshot(W.bob).pending.count == 1)
        #expect(world.server.notices(in: W.room).count == 1)
        #expect(outbox.entries.isEmpty)
    }

    @Test func aChatNoticeIsCheckedAgainstAnchoredAwardsOnly() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let bob = world.device(W.bob)
        let real = try #require(try await bob.snapshot(of: W.room).pending.first).awardEventID
        #expect(await bob.isAward(real, in: W.room) == true)

        // Eve (no power) sends an award event and its notice herself: never an anchored award.
        let definition = try #require(try await alice.snapshot(of: W.room).state.badges[badge]?.current.eventID)
        let forged = try world.server.rawSend(try HaloBadgeWire.award(HaloBadgeAward(awardID: "award_forged", badgeID: badge, definition: definition,
                                                                                     recipients: [W.bob], message: nil), salt: "salt_forged_1"),
                                              as: W.eve, in: W.room)
        #expect(await bob.isAward(forged, in: W.room) == false)

        world.server.setOffline(W.bob, true)
        #expect(await bob.isAward(real, in: W.room) == true)  // already known
        #expect(await bob.isAward(forged, in: W.room) == nil)  // can't tell offline
    }

    @Test func whatNobodyCanTellTheSenderOfChangesNothing() async throws {
        let world = World(), identities = FakeIdentityChanges()
        let alice = world.device(W.alice), bob = world.device(W.bob, identities: identities)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let grant = try #require(try await bob.snapshot(of: W.room).pending.first)
        try await bob.respond(.accept, to: grant)
        let answer = try #require(world.server.events(in: W.room).last?.eventID)

        world.server.setOrigin(.unproven, of: answer, in: W.room)
        #expect(try await bob.snapshot(of: W.room).pending.count == 1)
        world.server.setOrigin(.proven, of: answer, in: W.room)
        #expect(try await bob.snapshot(of: W.room).pending.isEmpty)

        // Alice's identity changed: her badge and award can't be told from what the homeserver could have sent.
        #expect(await bob.isAward(grant.awardEventID, in: W.room) == true)
        identities.set(changed: [W.alice])
        let doubted = try await bob.snapshot(of: W.room).state
        #expect(doubted.grants.isEmpty && doubted.badges.isEmpty)
        #expect(Set(doubted.problems.map(\.kind)) == [.unproven])
        #expect(await bob.isAward(grant.awardEventID, in: W.room) == false)
        identities.set()
        #expect(await bob.isAward(grant.awardEventID, in: W.room) == true)
    }

    @Test func aDeviceThatIsNotVerifiedSendsNothingInAnEncryptedRoom() async throws {
        let world = World(), identities = FakeIdentityChanges(), outbox = FakeHaloBadgeOutbox()
        let alice = world.device(W.alice, outbox: outbox, identities: identities)
        identities.set(isVerified: false)
        await #expect(throws: HaloError.invalidInput("DEVICE_NOT_VERIFIED")) {
            try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        }
        #expect(outbox.entries.isEmpty && world.server.events(in: W.room).isEmpty)

        // One already on its way waits until the device is verified.
        identities.set()
        world.server.setOffline(W.alice, true)
        try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        world.server.setOffline(W.alice, false)
        identities.set(isVerified: false)
        await alice.resume()
        #expect(outbox.entries.count == 1 && world.server.events(in: W.room).isEmpty)
        identities.set()
        await alice.resume()
        #expect(outbox.entries.isEmpty && world.server.events(in: W.room).count == 1)

        identities.set(isVerified: false)
        world.server.setEncrypted(false, in: W.room)
        try await alice.createBadge(name: "Clear", description: "", artwork: W.artwork, in: W.room)
        #expect(world.server.events(in: W.room).count == 2)
    }

    @Test func aWriteThatKeepsFailingIsGivenUpOnlyAfterEnoughTriesAndTime() async throws {
        let world = World()
        let outbox = FakeHaloBadgeOutbox()
        let clock = Mutex<Int64>(1_000)
        let bob = HaloBadgeService(transport: FakeHaloBadgeTransport(server: world.server, user: W.bob), outbox: outbox, identities: FakeIdentityChanges(),
                                   now: { clock.withLock { $0 } }, newID: { "stuck_response_id" })
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: nil, in: W.room)
        let grant = try #require(try await bob.snapshot(of: W.room).pending.first)

        world.server.setOffline(W.bob, true)
        try await bob.respond(.accept, to: grant)  // kept for later, not an error
        #expect(outbox.entries.first?.failures == 1)

        // Many tries in a short time: a long outage, not a dead write.
        for _ in 0..<(HaloBadgeOutboxEntry.maximumAttempts + 5) { await bob.resume() }
        #expect(outbox.entries.count == 1)

        // Still failing days later: given up, so it stops showing as "Sending…".
        clock.withLock { $0 += HaloBadgeOutboxEntry.maximumAge }
        await bob.resume()
        #expect(outbox.entries.isEmpty)
    }

    @Test func aRetriedWriteKeepsWhenItStarted() throws {
        let outgoing = try #require(HaloBadgeOutgoing(type: .response, contentJSON: Data("{}".utf8)))
        var entry = HaloBadgeOutboxEntry(room: W.room, outgoing: outgoing, anchorKey: nil,
                                         notify: [], attemptedAt: 10)
        entry.attemptedAt = 99
        entry.failures = HaloBadgeOutboxEntry.maximumAttempts
        #expect(entry.createdAt == 10)
        #expect(!entry.isExhausted(at: 10 + HaloBadgeOutboxEntry.maximumAge - 1))
        #expect(entry.isExhausted(at: 10 + HaloBadgeOutboxEntry.maximumAge))
    }

    @Test func lostPowerBeforeAnchoringDropsTheWrite() async throws {
        let world = World()
        let outbox = FakeHaloBadgeOutbox()
        let mod = world.device(W.mod, outbox: outbox)
        let badge = try await mod.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        let definition = try #require(try await mod.snapshot(of: W.room).state.badges[badge]?.current.eventID)
        let award = try HaloBadgeWire.award(HaloBadgeAward(awardID: "award_late", badgeID: badge, definition: definition, recipients: [W.bob],
                                                           message: nil), salt: "salt_late_1")
        let eventID = try world.server.rawSend(award, as: W.mod, in: W.room)
        try await outbox.record(HaloBadgeOutboxEntry(room: W.room, outgoing: award, anchorKey: .award(awardID: "award_late"), notify: [W.bob],
                                                     step: .anchor, eventID: eventID, attemptedAt: 1))
        world.server.setPowerLevel(0, for: W.mod, in: W.room)
        await mod.resume()
        #expect(outbox.entries.isEmpty)
        #expect(try await world.snapshot(W.bob).pending.isEmpty)
    }

    @Test func leaveAndRejoinKeepTheOriginalAward() async throws {
        let world = World()
        let alice = world.device(W.alice)
        let badge = try await alice.createBadge(name: "Helper", description: "", artwork: W.artwork, in: W.room)
        try await alice.award(badge, to: [W.bob], message: "Thanks", in: W.room)
        let bob = world.device(W.bob)
        try await bob.respond(.accept, to: try #require(try await bob.snapshot(of: W.room).pending.first))
        let original = try #require(try await bob.snapshot(of: W.room).shelf.current.first)

        world.server.leave(W.bob, W.room)
        let left = try await bob.snapshot(of: W.room).shelf
        #expect(left.current.isEmpty)
        #expect(left.pastMembership == [original])

        world.server.join(W.bob, W.room)
        let back = try await bob.snapshot(of: W.room).shelf
        #expect(back.current == [original])
        #expect(back.current.first?.issuer == W.alice)
        #expect(back.current.first?.issuedAt == original.issuedAt)
    }
}
