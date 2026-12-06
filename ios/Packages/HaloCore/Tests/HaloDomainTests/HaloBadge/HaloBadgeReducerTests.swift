import Foundation
import HaloDomain
import HaloFoundation
import Testing

private typealias F = HaloBadgeFixture

@Suite("HaloBadge reducer — lifecycle")
struct HaloBadgeLifecycleTests {
    @Test func createdBadgeIsListedWithCreator() {
        var fixture = F()
        fixture.define()
        let badge = fixture.state.badges["badge_night"]
        #expect(badge?.current.definition.name == "Night Owl")
        #expect(badge?.createdBy == F.alice)
        #expect(badge?.isArchived == false)
    }

    @Test func editAddsRevisionAndKeepsHistoricalAwardOnItsRevision() {
        var fixture = F()
        let first = fixture.define()
        let award = fixture.award(definition: first, to: [F.bob])
        fixture.define(revision: 2, name: "Midnight Owl", as: F.dan)
        let state = fixture.state
        #expect(state.badges["badge_night"]?.current.definition.name == "Midnight Owl")
        #expect(state.badges["badge_night"]?.revisions.count == 2)
        #expect(fixture.grant(F.bob, award: award)?.definition.definition.name == "Night Owl")
    }

    @Test func archivedBadgeCannotBeAwardedButOldAwardsSurvive() {
        var fixture = F()
        let first = fixture.define()
        let before = fixture.award(definition: first, to: [F.bob])
        fixture.define(revision: 2, status: .archived)
        fixture.award("award_two", definition: first, to: [F.carol])
        let state = fixture.state
        #expect(state.badges["badge_night"]?.isArchived == true)
        #expect(fixture.grant(F.bob, award: before)?.status == .pending)
        #expect(fixture.grant(F.carol) == nil)
        #expect(state.problems.map(\.kind) == [.archivedBadge])
    }

    @Test func awardToSeveralMembersCreatesOneGrantEach() {
        var fixture = F()
        let definition = fixture.define()
        fixture.award(definition: definition, to: [F.bob, F.carol], message: "Great launch")
        let grants = fixture.state.grants
        #expect(grants.map(\.recipient) == [F.bob, F.carol])
        #expect(grants.allSatisfy { $0.status == .pending && $0.issuer == F.alice && $0.message == "Great launch" })
    }

    @Test func acceptDeclineAndRevokeTransitions() {
        var fixture = F()
        let definition = fixture.define()
        let award = fixture.award(definition: definition, to: [F.bob, F.carol])
        fixture.respond(.accept, to: award, as: F.bob, id: "r_bob")
        fixture.respond(.decline, to: award, as: F.carol, id: "r_carol")
        #expect(fixture.grant(F.bob)?.status == .accepted)
        #expect(fixture.grant(F.carol)?.status == .declined)

        fixture.revoke(award, recipient: F.bob, as: F.dan, id: "rev_bob")
        let bob = fixture.grant(F.bob)
        #expect(bob?.status == .revoked)
        #expect(bob?.revocation?.by == F.dan)
        #expect(bob?.revocation?.reason == "Mistake")
        #expect(bob?.revocation?.wasAccepted == true)
        // The original award record is kept: issuer and date are unchanged.
        #expect(bob?.issuer == F.alice)
    }

    @Test func revokingADeclinedGrantChangesNothing() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        fixture.respond(.decline, to: award, as: F.bob, id: "r_bob")
        fixture.revoke(award, recipient: F.bob, id: "rev_bob")
        #expect(fixture.grant(F.bob)?.status == .declined)
        #expect(fixture.grant(F.bob)?.revocation == nil)
    }

    @Test func pendingAwardDoesNotExpire() {
        var fixture = F()
        fixture.award(definition: fixture.define(), to: [F.bob])
        // Ten years of unrelated room activity later, the award is still waiting.
        let decade: Int64 = 10 * 365 * 24 * 3_600 * 1_000
        let later = HaloBadgeDefinition(badgeID: "badge_later", revision: 1, status: .active, name: "Later", description: "", artwork: .template(F.template))
        // swiftlint:disable:next force_try
        fixture.send(try! HaloBadgeWire.definition(later, salt: "salt_later_one"), as: F.alice, id: "def_later",
                     anchorKey: .definition(badgeID: "badge_later", revision: 1), at: decade)
        #expect(HaloBadgeCollection.pending(for: F.bob, in: fixture.state.grants).count == 1)
    }
}

@Suite("HaloBadge reducer — authorization")
struct HaloBadgeAuthorizationTests {
    @Test func unanchoredDefinitionIsIgnored() {
        var fixture = F()
        fixture.define(as: F.eve, anchored: false)
        #expect(fixture.state.badges.isEmpty)
    }

    @Test func unanchoredAwardFromNonAdminIsIgnored() {
        var fixture = F()
        let definition = fixture.define()
        fixture.award(definition: definition, to: [F.eve], as: F.eve, anchored: false)
        #expect(fixture.state.grants.isEmpty)
    }

    @Test func anchorFromADifferentSenderDoesNotAuthorize() {
        // Eve writes the award; an admin's anchor names it. The anchor's sender must be the event's sender.
        var fixture = F()
        let definition = fixture.define()
        let award = HaloBadgeAward(awardID: "award_eve", badgeID: "badge_night", definition: definition, recipients: [F.eve], message: nil)
        // swiftlint:disable:next force_try
        fixture.send(try! HaloBadgeWire.award(award, salt: "salt_eve_award"), as: F.eve, id: "ev_eve", anchorKey: .award(awardID: "award_eve"),
                     anchorSender: F.alice)
        #expect(fixture.state.grants.isEmpty)
        #expect(fixture.state.problems.map(\.kind) == [.changed])
    }

    @Test func onlyTheRecipientCanAnswer() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        fixture.respond(.accept, to: award, as: F.eve, id: "r_eve")
        fixture.respond(.decline, to: award, as: F.alice, id: "r_alice")
        #expect(fixture.grant(F.bob)?.status == .pending)
    }

    @Test func unanchoredRevokeIsIgnored() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        fixture.respond(.accept, to: award, as: F.bob, id: "r_bob")
        fixture.revoke(award, recipient: F.bob, as: F.eve, id: "rev_eve", anchored: false)
        #expect(fixture.grant(F.bob)?.status == .accepted)
    }

    @Test func crossRoomDefinitionIsRejected() {
        // A definition from another room, referenced by an award here, is not a badge of this room.
        var elsewhere = F(room: F.otherRoom)
        let foreign = elsewhere.define("badge_foreign")
        var fixture = F()
        fixture.events += elsewhere.events
        fixture.anchors += elsewhere.anchors
        fixture.award(badge: "badge_foreign", definition: foreign, to: [F.bob])
        #expect(fixture.state.grants.isEmpty)
        #expect(fixture.state.badges.isEmpty)
        #expect(fixture.state.problems.map(\.kind) == [.unknownBadge])
    }

    @Test func awardPinningAnotherBadgesRevisionIsRejected() {
        var fixture = F()
        fixture.define()
        let other = fixture.define("badge_other")
        fixture.award(badge: "badge_night", definition: other, to: [F.bob])
        #expect(fixture.state.grants.isEmpty)
        #expect(fixture.state.problems.map(\.kind) == [.unknownBadge])
    }

    @Test func tamperedContentIsReportedNotAccepted() {
        var fixture = F()
        let definition = fixture.define()
        let award = fixture.award(definition: definition, to: [F.bob])
        // Same event ID, different recipients: what a forged or edited copy would look like.
        let index = fixture.events.firstIndex { $0.eventID == award }!
        let original = fixture.events[index]
        guard case .content(let value) = original.payload, var object = value.object else { Issue.record("no content"); return }
        object["recipients"] = .array([.string(F.eve.rawValue)])
        fixture.events[index] = HaloBadgeEvent(eventID: award, room: original.room, sender: original.sender, timestamp: original.timestamp,
                                               type: original.type, relatesTo: nil, payload: .content(.object(object)))
        #expect(fixture.state.grants.isEmpty)
        #expect(fixture.state.problems.map(\.kind) == [.changed])
    }

    @Test func selfAwardIsMarked() {
        var fixture = F()
        fixture.award(definition: fixture.define(), to: [F.alice])
        #expect(fixture.grant(F.alice)?.isSelfAward == true)
    }
}

@Suite("HaloBadge reducer — integrity")
struct HaloBadgeIntegrityTests {
    @Test func duplicateActiveAwardIsMarkedAndNeverCounts() {
        var fixture = F()
        let definition = fixture.define()
        let first = fixture.award(definition: definition, to: [F.bob])
        let second = fixture.award("award_two", definition: definition, to: [F.bob])
        fixture.respond(.accept, to: second, as: F.bob, id: "r_second")
        #expect(fixture.grant(F.bob, award: first)?.status == .pending)
        #expect(fixture.grant(F.bob, award: second)?.status == .duplicate)
    }

    @Test func reAwardAfterDeclineIsAllowed() {
        var fixture = F()
        let definition = fixture.define()
        let first = fixture.award(definition: definition, to: [F.bob])
        fixture.respond(.decline, to: first, as: F.bob, id: "r_first")
        let second = fixture.award("award_two", definition: definition, to: [F.bob])
        #expect(fixture.grant(F.bob, award: second)?.status == .pending)
    }

    @Test func acceptIsIdempotentAcrossDevicesAndChangesOfMind() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        let acceptedAt = fixture.tick()
        fixture.respond(.accept, to: award, as: F.bob, id: "r_phone", at: acceptedAt)
        fixture.respond(.accept, to: award, as: F.bob, id: "r_ipad", at: acceptedAt + 5)
        fixture.respond(.decline, to: award, as: F.bob, id: "r_later", at: acceptedAt + 10)
        let grant = fixture.grant(F.bob)
        #expect(grant?.status == .accepted)
        #expect(grant?.answeredAt == acceptedAt)
        #expect(fixture.state.grants.count == 1)
    }

    @Test func revokeIsIdempotent() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        fixture.revoke(award, recipient: F.bob, reason: "first", id: "rev_one")
        // A second revoke anchor key is the same state key: the homeserver keeps one. A replayed event is the same event.
        fixture.events.append(fixture.events.last!)
        let grant = fixture.grant(F.bob)
        #expect(grant?.status == .revoked)
        #expect(grant?.revocation?.reason == "first")
    }

    @Test func replayAndArrivalOrderDoNotChangeTheResult() {
        var fixture = F()
        let definition = fixture.define()
        let award = fixture.award(definition: definition, to: [F.bob, F.carol])
        fixture.respond(.accept, to: award, as: F.bob, id: "r_bob")
        fixture.revoke(award, recipient: F.carol, id: "rev_carol")
        let expected = fixture.state

        var shuffled = fixture.read
        shuffled.events = (fixture.events + fixture.events).reversed()
        shuffled.anchors = fixture.anchors.reversed()
        #expect(HaloBadgeReducer.reduce(shuffled) == expected)
    }

    @Test func responseOnlyToAnswerAfterRevocationIsIgnored() {
        var fixture = F()
        let award = fixture.award(definition: fixture.define(), to: [F.bob])
        fixture.revoke(award, recipient: F.bob, id: "rev_bob")
        fixture.respond(.accept, to: award, as: F.bob, id: "r_late")
        #expect(fixture.grant(F.bob)?.status == .revoked)
        #expect(fixture.grant(F.bob)?.revocation?.wasAccepted == false)
    }

    @Test func undecryptableRedactedAndMissingAreReportedNotDropped() {
        var fixture = F()
        let definition = fixture.define()
        let locked = fixture.award(definition: definition, to: [F.bob])
        let removed = fixture.award("award_two", definition: definition, to: [F.carol])
        fixture.award("award_three", definition: definition, to: [F.eve])
        fixture.events = fixture.events.compactMap { event in
            switch event.eventID {
            case locked: HaloBadgeEvent(eventID: locked, room: event.room, sender: event.sender, timestamp: event.timestamp, type: nil, relatesTo: nil, payload: .undecryptable)
            case removed: HaloBadgeEvent(eventID: removed, room: event.room, sender: event.sender, timestamp: event.timestamp, type: event.type, relatesTo: nil, payload: .redacted)
            case F.id("ev_award_three"): nil
            default: event
            }
        }
        let kinds = Set(fixture.state.problems.map(\.kind))
        #expect(kinds == [.waitingForKeys, .removed, .missing])
        #expect(fixture.state.grants.isEmpty)
    }

    @Test func anchorsFromAnotherRoomAreIgnored() {
        var fixture = F()
        fixture.define()
        let foreign = fixture.anchors.map { HaloBadgeAnchor(room: F.otherRoom, stateKey: $0.stateKey, sender: $0.sender, contentJSON: $0.contentJSON) }
        fixture.anchors = foreign
        #expect(fixture.state.badges.isEmpty)
    }
}

@Suite("HaloBadge collection")
struct HaloBadgeCollectionTests {
    private func populated() -> (F, EventID) {
        var fixture = F()
        let night = fixture.define()
        let helper = fixture.define("badge_helper", name: "Helper")
        let first = fixture.award(definition: night, to: [F.bob], message: "Night shift hero")
        fixture.respond(.accept, to: first, as: F.bob, id: "r_1")
        let second = fixture.award("award_two", badge: "badge_helper", definition: helper, to: [F.bob, F.carol], message: "Private note")
        fixture.respond(.accept, to: second, as: F.bob, id: "r_2")
        return (fixture, second)
    }

    @Test func shelfSortsAndFilters() {
        let (fixture, _) = populated()
        let grants = fixture.state.grants
        #expect(HaloBadgeCollection.shelf(of: F.bob, in: grants, isMember: true).current.map(\.badgeID) == ["badge_helper", "badge_night"])
        #expect(HaloBadgeCollection.shelf(of: F.bob, in: grants, isMember: true, sort: .oldest).current.map(\.badgeID) == ["badge_night", "badge_helper"])
        #expect(HaloBadgeCollection.shelf(of: F.bob, in: grants, isMember: true, badge: "badge_night").count == 1)
    }

    @Test func leavingMovesHonorsToPastMembershipAndRejoiningRestoresThem() {
        let (fixture, _) = populated()
        let grants = fixture.state.grants
        let left = HaloBadgeCollection.shelf(of: F.bob, in: grants, isMember: false)
        #expect(left.current.isEmpty)
        #expect(left.pastMembership.count == 2)
        let rejoined = HaloBadgeCollection.shelf(of: F.bob, in: grants, isMember: true)
        #expect(rejoined.count == 2)
        #expect(rejoined.current.allSatisfy { $0.issuer == F.alice })
    }

    @Test func membersSeeOthersAcceptedBadgesWithoutMessagesOrPendingAwards() {
        let (fixture, _) = populated()
        let state = fixture.state
        let eveView = HaloBadgeCollection.visible(state, to: HaloBadgeViewer(user: F.eve, isAdmin: false))
        #expect(eveView.map(\.recipient) == [F.bob, F.bob])
        #expect(eveView.allSatisfy { $0.message == nil })
        let carolView = HaloBadgeCollection.visible(state, to: HaloBadgeViewer(user: F.carol, isAdmin: false))
        #expect(carolView.first { $0.recipient == F.carol }?.message == "Private note")
        #expect(HaloBadgeCollection.visible(state, to: HaloBadgeViewer(user: F.dan, isAdmin: true)).count == state.grants.count)
    }

    @Test func pendingAndHistory() {
        let (fixture, _) = populated()
        let grants = fixture.state.grants
        #expect(HaloBadgeCollection.pending(for: F.carol, in: grants).map(\.badgeID) == ["badge_helper"])
        #expect(HaloBadgeCollection.history(of: "badge_helper", in: grants).count == 2)
    }

    @Test func eligibilityGuardsThePicker() {
        let (fixture, _) = populated()
        let state = fixture.state
        let members: Set<UserID> = [F.alice, F.bob, F.carol, F.eve]
        #expect(HaloBadgeCollection.eligibility(of: F.eve, for: "badge_night", in: state, members: members, issuer: F.alice) == .eligible)
        #expect(HaloBadgeCollection.eligibility(of: F.bob, for: "badge_night", in: state, members: members, issuer: F.alice) == .alreadyHolds)
        #expect(HaloBadgeCollection.eligibility(of: F.alice, for: "badge_night", in: state, members: members, issuer: F.alice) == .issuer)
        #expect(HaloBadgeCollection.eligibility(of: F.dan, for: "badge_night", in: state, members: members, issuer: F.alice) == .notMember)
        #expect(HaloBadgeCollection.eligibility(of: F.eve, for: "badge_missing", in: state, members: members, issuer: F.alice) == .badgeArchived)
    }

    @Test func managementListsActiveBeforeArchived() {
        var fixture = F()
        fixture.define("badge_beta", name: "Beta")
        fixture.define("badge_alpha", name: "Alpha")
        fixture.define("badge_alpha", revision: 2, name: "Alpha", status: .archived)
        #expect(HaloBadgeCollection.managed(fixture.state).map(\.badgeID) == ["badge_beta", "badge_alpha"])
    }
}

@Suite("HaloBadge wire")
struct HaloBadgeWireTests {
    @Test func anchorKeysRoundTrip() {
        let keys: [HaloBadgeAnchor.Key] = [.definition(badgeID: "badge_night", revision: 12), .award(awardID: "award_one"),
                                           .revoke(awardID: "award_one", recipient: F.carol)]
        for key in keys { #expect(HaloBadgeAnchor.Key(stateKey: key.stateKey) == key) }
        for bad in ["", "def:x:1", "def:badge_night:0", "def:badge_night:01", "award:", "revoke:award_one:bob", "other:award_one"] {
            #expect(HaloBadgeAnchor.Key(stateKey: bad) == nil)
        }
    }

    @Test func definitionRoundTripsAndUnknownArtworkDegrades() throws {
        let definition = HaloBadgeDefinition(badgeID: "badge_night", revision: 1, status: .active, name: "Night Owl", description: "",
                                             artwork: .template(F.template))
        let outgoing = try HaloBadgeWire.definition(definition, salt: "salt_abcdefgh")
        #expect(HaloBadgeWire.decodeDefinition(.object(outgoing.content)) == definition)

        var content = outgoing.content
        content["artwork"] = .object(["template": .object(["shape": .string("star"), "material": .string("unobtainium"), "symbol": .string("star")])])
        #expect(HaloBadgeWire.decodeDefinition(.object(content))?.artwork.frame == HaloBadgeTemplate(shape: .medal, material: .gold, symbol: "star"))
    }

    @Test func invalidInputIsRefusedWhenWriting() {
        let definition = HaloBadgeDefinition(badgeID: "badge_night", revision: 1, status: .active, name: "  ", description: "",
                                             artwork: .template(F.template))
        #expect(throws: HaloError.invalidInput("BADGE_NAME")) { try HaloBadgeWire.definition(definition, salt: "salt_abcdefgh") }
        let award = HaloBadgeAward(awardID: "award_one", badgeID: "badge_night", definition: F.id("d"), recipients: [F.bob, F.bob], message: nil)
        #expect(throws: HaloError.invalidInput("BADGE_RECIPIENTS_DUPLICATE")) { try HaloBadgeWire.award(award, salt: "salt_abcdefgh") }
        let empty = HaloBadgeAward(awardID: "award_one", badgeID: "badge_night", definition: F.id("d"), recipients: [], message: nil)
        #expect(throws: HaloError.invalidInput("BADGE_RECIPIENTS")) { try HaloBadgeWire.award(empty, salt: "salt_abcdefgh") }
    }

    @Test func responseMustAgreeWithItsRelation() throws {
        let outgoing = try HaloBadgeWire.response(HaloBadgeResponse(award: F.id("a"), answer: .accept, opID: "op_abcdefgh"))
        #expect(HaloBadgeWire.decodeResponse(.object(outgoing.content), relatesTo: F.id("a")) != nil)
        #expect(HaloBadgeWire.decodeResponse(.object(outgoing.content), relatesTo: F.id("other")) == nil)
    }

    @Test func hashIgnoresRelationButCoversSenderAndRoom() throws {
        let outgoing = try HaloBadgeWire.revoke(HaloBadgeRevocation(award: F.id("a"), awardID: "award_one", recipient: F.bob, reason: nil),
                                                salt: "salt_abcdefgh")
        var stripped = outgoing.content
        stripped.removeValue(forKey: "m.relates_to")
        let hash = outgoing.hash(sender: F.alice, room: F.room)
        #expect(HaloBadgeWire.hash(type: outgoing.type.rawValue, content: stripped, sender: F.alice, room: F.room) == hash)
        #expect(outgoing.hash(sender: F.eve, room: F.room) != hash)
        #expect(outgoing.hash(sender: F.alice, room: F.otherRoom) != hash)
    }

    @Test func newIdentifiersAreValid() {
        var generator = SystemRandomNumberGenerator()
        #expect(HaloBadgeWire.isIdentifier(HaloBadgeWire.newIdentifier(using: &generator)))
    }
}
