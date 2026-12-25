import Foundation
import HaloFoundation

/// Everything one room holds for Halo Badge: anchors from the device's copy of room state, and the timeline events the adapter
/// could read (anchored events fetched by ID, responses and revocations from relations and the live timeline).
public struct HaloBadgeRoomRead: Sendable, Equatable {
    public let room: RoomID
    public var anchors: [HaloBadgeAnchor]
    public var events: [HaloBadgeEvent]

    public init(room: RoomID, anchors: [HaloBadgeAnchor], events: [HaloBadgeEvent]) {
        self.room = room
        self.anchors = anchors
        self.events = events
    }
}

/// One anchored revision of a badge.
public struct HaloBadgeRevision: Sendable, Hashable {
    public let eventID: EventID
    public let sender: UserID
    public let timestamp: Int64
    public let definition: HaloBadgeDefinition
}

/// A badge and every valid revision of it, oldest revision first.
public struct HaloBadgeRecord: Sendable, Hashable, Identifiable {
    public let badgeID: String
    public let revisions: [HaloBadgeRevision]

    public var id: String { badgeID }
    /// The highest revision: what management shows and what new awards pin.
    public var current: HaloBadgeRevision { revisions[revisions.count - 1] }
    public var createdBy: UserID { revisions[0].sender }
    public var createdAt: Int64 { revisions[0].timestamp }
    public var updatedAt: Int64 { revisions.map(\.timestamp).max() ?? createdAt }
    public var isArchived: Bool { current.definition.status == .archived }

    /// The newest revision written at or before `moment`; nil before the badge existed.
    func revision(asOf moment: HaloBadgeReducer.Moment) -> HaloBadgeRevision? {
        revisions.filter { HaloBadgeReducer.Moment($0.timestamp, $0.eventID) <= moment }.max { $0.definition.revision < $1.definition.revision }
    }
}

/// One recipient's copy of one award: the unit a collection, a pending list and award history show.
public struct HaloBadgeGrant: Sendable, Hashable, Identifiable {
    public enum Status: String, Sendable, Hashable {
        case pending, accepted, declined, revoked
        /// The recipient already held an active copy of this badge when this award was issued; it never counts.
        case duplicate

        public var isActive: Bool { self == .pending || self == .accepted }
    }

    public struct Revocation: Sendable, Hashable {
        public let eventID: EventID
        public let by: UserID
        public let at: Int64
        public let reason: String?
        /// Whether the recipient had accepted before the revocation.
        public let wasAccepted: Bool
    }

    public let room: RoomID
    public let awardEventID: EventID
    public let awardID: String
    public let badgeID: String
    /// The revision the award was issued with: history shows this, not later edits.
    public let definition: HaloBadgeRevision
    public let issuer: UserID
    public let issuedAt: Int64
    public let recipient: UserID
    /// Nil when there was none, or when the viewer may not see it (`HaloBadgeCollection.visible`).
    public internal(set) var message: String?
    public internal(set) var status: Status
    /// When the recipient answered.
    public internal(set) var answeredAt: Int64?
    public internal(set) var revocation: Revocation?

    public var id: String { "\(awardEventID.rawValue)|\(recipient.rawValue)" }
    public var isSelfAward: Bool { issuer == recipient }
}

/// An anchor that doesn't (yet) prove a record. Shown in award history so nothing disappears silently.
public struct HaloBadgeProblem: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        /// The anchored event isn't on this device yet.
        case missing
        /// The anchored event was redacted.
        case removed
        /// The anchored event can't be decrypted yet (no room key on this device).
        case waitingForKeys
        /// Sender, room, type, key or hash don't match the anchor: tampered or overwritten.
        case changed
        /// Nobody can tell that its sender sent it (`EventOrigin.unproven`).
        case unproven
        /// The content isn't valid v1 badge content.
        case malformed
        /// An award of a badge that doesn't exist in this room, or of a revision of another badge.
        case unknownBadge
        /// An award issued while its badge was archived.
        case archivedBadge
    }

    public let stateKey: String
    public let eventID: EventID?
    public let kind: Kind
}

public struct HaloBadgeRoomState: Sendable, Equatable {
    public let room: RoomID
    public let badges: [String: HaloBadgeRecord]
    /// In award order, then recipient order.
    public let grants: [HaloBadgeGrant]
    public let problems: [HaloBadgeProblem]
}

/// Reduces a room's badge events to badges and grants (docs/badge/DESIGN.md §4). Pure and deterministic: the same events give
/// the same state on every device, in any arrival order, with any duplicates.
///
/// Trust model: an administrative event counts only when a `one.mbm.halo.badge.anchor` state event names it, was sent by the
/// same user, and carries its hash. The homeserver accepts that state event only from a power level allowed to send it, so the
/// anchor is the proof of admin authority at send time; a later demotion doesn't rewrite history. A response counts only when its
/// sender is the recipient. The homeserver alone can't name either sender: an event whose `origin` is unproven changes nothing.
public enum HaloBadgeReducer {
    /// Total order of lifecycle steps: `(origin_server_ts, event_id)`.
    struct Moment: Comparable {
        let timestamp: Int64
        let eventID: String
        init(_ timestamp: Int64, _ eventID: EventID) { self.timestamp = timestamp; self.eventID = eventID.rawValue }
        static func < (lhs: Moment, rhs: Moment) -> Bool {
            lhs.timestamp != rhs.timestamp ? lhs.timestamp < rhs.timestamp : Array(lhs.eventID.utf8).lexicographicallyPrecedes(Array(rhs.eventID.utf8))
        }
    }

    private struct AnchoredAward {
        let event: HaloBadgeEvent
        let award: HaloBadgeAward
        let stateKey: String
    }

    private struct AnchoredRevoke {
        let event: HaloBadgeEvent
        let revocation: HaloBadgeRevocation
    }

    public static func reduce(_ read: HaloBadgeRoomRead) -> HaloBadgeRoomState {
        var events: [EventID: HaloBadgeEvent] = [:]
        for event in read.events where event.room == read.room && events[event.eventID] == nil { events[event.eventID] = event }

        var problems: [HaloBadgeProblem] = []
        var revisions: [String: [HaloBadgeRevision]] = [:]
        var awards: [AnchoredAward] = []
        var revokes: [AnchoredRevoke] = []

        let anchors = read.anchors.filter { $0.room == read.room }.sorted { $0.stateKey < $1.stateKey }
        for anchor in anchors {
            guard let key = anchor.key, let target = anchor.target else { continue }  // not a key or content Halo writes
            func problem(_ kind: HaloBadgeProblem.Kind) { problems.append(HaloBadgeProblem(stateKey: anchor.stateKey, eventID: target.eventID, kind: kind)) }
            guard let event = events[target.eventID] else { problem(.missing); continue }
            let content: CanonicalJSON.Value
            switch event.payload {
            case .redacted: problem(.removed); continue
            case .undecryptable: problem(.waitingForKeys); continue
            case .content(let value): content = value
            }
            guard event.origin.counts else { problem(.unproven); continue }
            guard event.sender == anchor.sender, let type = event.type.flatMap(HaloBadgeEventType.init(rawValue:)), type.needsAnchor,
                  let object = content.object, HaloBadgeWire.hash(type: type.rawValue, content: object, sender: event.sender, room: read.room) == target.hash
            else { problem(.changed); continue }

            switch (key, type) {
            case (.definition(let badgeID, let revision), .definition):
                guard let definition = HaloBadgeWire.decodeDefinition(content) else { problem(.malformed); continue }
                guard definition.badgeID == badgeID, definition.revision == revision else { problem(.changed); continue }
                revisions[badgeID, default: []].append(HaloBadgeRevision(eventID: event.eventID, sender: event.sender, timestamp: event.timestamp,
                                                                          definition: definition))
            case (.award(let awardID), .award):
                guard let award = HaloBadgeWire.decodeAward(content) else { problem(.malformed); continue }
                guard award.awardID == awardID else { problem(.changed); continue }
                awards.append(AnchoredAward(event: event, award: award, stateKey: anchor.stateKey))
            case (.revoke(let awardID, let recipient), .revoke):
                guard let revocation = HaloBadgeWire.decodeRevoke(content, relatesTo: event.relatesTo) else { problem(.malformed); continue }
                guard revocation.awardID == awardID, revocation.recipient == recipient else { problem(.changed); continue }
                revokes.append(AnchoredRevoke(event: event, revocation: revocation))
            default:
                problem(.changed)
            }
        }

        var badges: [String: HaloBadgeRecord] = [:]
        for (badgeID, list) in revisions {
            badges[badgeID] = HaloBadgeRecord(badgeID: badgeID, revisions: list.sorted { $0.definition.revision < $1.definition.revision })
        }

        // Responses: decoded once, grouped by the award they answer.
        var responses: [EventID: [(event: HaloBadgeEvent, response: HaloBadgeResponse)]] = [:]
        for event in events.values where event.type == HaloBadgeEventType.response.rawValue && event.origin.counts {
            guard case .content(let value) = event.payload, let response = HaloBadgeWire.decodeResponse(value, relatesTo: event.relatesTo) else { continue }
            responses[response.award, default: []].append((event, response))
        }
        var revokesByAward: [EventID: [AnchoredRevoke]] = [:]
        for revoke in revokes { revokesByAward[revoke.revocation.award, default: []].append(revoke) }

        var grants: [HaloBadgeGrant] = []
        // The grant that holds a badge for a recipient: later awards check it for duplicates.
        var holders: [String: (index: Int, transitions: [(Moment, HaloBadgeGrant.Status)])] = [:]

        for anchored in awards.sorted(by: { Moment($0.event.timestamp, $0.event.eventID) < Moment($1.event.timestamp, $1.event.eventID) }) {
            let event = anchored.event, award = anchored.award
            let issuedAt = Moment(event.timestamp, event.eventID)
            guard let badge = badges[award.badgeID], let pinned = badge.revisions.first(where: { $0.eventID == award.definition }),
                  Moment(pinned.timestamp, pinned.eventID) <= issuedAt else {
                problems.append(HaloBadgeProblem(stateKey: anchored.stateKey, eventID: event.eventID, kind: .unknownBadge))
                continue
            }
            guard badge.revision(asOf: issuedAt)?.definition.status == .active else {
                problems.append(HaloBadgeProblem(stateKey: anchored.stateKey, eventID: event.eventID, kind: .archivedBadge))
                continue
            }

            for recipient in award.recipients {
                var grant = HaloBadgeGrant(room: read.room, awardEventID: event.eventID, awardID: award.awardID, badgeID: award.badgeID,
                                           definition: pinned, issuer: event.sender, issuedAt: event.timestamp, recipient: recipient,
                                           message: award.message, status: .pending, answeredAt: nil, revocation: nil)
                let holderKey = "\(award.badgeID)|\(recipient.rawValue)"
                if let holder = holders[holderKey], status(of: holder.transitions, at: issuedAt).isActive {
                    grant.status = .duplicate
                    grants.append(grant)
                    continue
                }

                var steps: [(Moment, Step)] = []
                for (stepEvent, response) in responses[event.eventID] ?? [] where stepEvent.sender == recipient {
                    steps.append((Moment(stepEvent.timestamp, stepEvent.eventID), .answer(response.answer, stepEvent)))
                }
                for revoke in revokesByAward[event.eventID] ?? [] where revoke.revocation.recipient == recipient && revoke.revocation.awardID == award.awardID {
                    steps.append((Moment(revoke.event.timestamp, revoke.event.eventID), .revoke(revoke)))
                }
                var transitions: [(Moment, HaloBadgeGrant.Status)] = [(issuedAt, .pending)]
                for (moment, step) in steps.sorted(by: { $0.0 < $1.0 }) where moment >= issuedAt {
                    switch (step, grant.status) {
                    case (.answer(let answer, let stepEvent), .pending):
                        // First answer wins: later ones, from any device or a replay, change nothing.
                        grant.status = answer == .accept ? .accepted : .declined
                        grant.answeredAt = stepEvent.timestamp
                    case (.revoke(let revoke), .pending), (.revoke(let revoke), .accepted):
                        grant.revocation = HaloBadgeGrant.Revocation(eventID: revoke.event.eventID, by: revoke.event.sender, at: revoke.event.timestamp,
                                                                     reason: revoke.revocation.reason, wasAccepted: grant.status == .accepted)
                        grant.status = .revoked
                    default:
                        continue
                    }
                    transitions.append((moment, grant.status))
                }
                holders[holderKey] = (grants.count, transitions)
                grants.append(grant)
            }
        }

        return HaloBadgeRoomState(room: read.room, badges: badges, grants: grants, problems: problems)
    }

    private enum Step {
        case answer(HaloBadgeAnswer, HaloBadgeEvent)
        case revoke(AnchoredRevoke)
    }

    private static func status(of transitions: [(Moment, HaloBadgeGrant.Status)], at moment: Moment) -> HaloBadgeGrant.Status {
        transitions.last { $0.0 <= moment }?.1 ?? .pending
    }
}
