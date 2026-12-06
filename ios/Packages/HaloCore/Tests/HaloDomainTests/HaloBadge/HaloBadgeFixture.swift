import Foundation
import HaloDomain
import HaloFoundation

/// Builds badge events the way writers will: content from `HaloBadgeWire`, anchors with `HaloBadgeOutgoing.hash`, so the wire
/// shape and the trust check are exercised together.
struct HaloBadgeFixture {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")  // room admin
    static let dan = try! UserID("@dan:x.org")  // second admin
    static let bob = try! UserID("@bob:x.org")
    static let carol = try! UserID("@carol:y.org")
    static let eve = try! UserID("@eve:x.org")  // member without power
    static let room = try! RoomID("!room:x.org")
    static let otherRoom = try! RoomID("!other:x.org")
    // swiftlint:enable force_try

    static let template = HaloBadgeTemplate(shape: .medal, material: .gold, symbol: "moon.stars")

    static func id(_ raw: String) -> EventID {
        // swiftlint:disable:next force_try
        try! EventID("$" + raw)
    }

    var room = HaloBadgeFixture.room
    var anchors: [HaloBadgeAnchor] = []
    var events: [HaloBadgeEvent] = []
    private var clock: Int64 = 1_000

    init(room: RoomID = HaloBadgeFixture.room) { self.room = room }

    var read: HaloBadgeRoomRead { HaloBadgeRoomRead(room: room, anchors: anchors, events: events) }
    var state: HaloBadgeRoomState { HaloBadgeReducer.reduce(read) }

    mutating func tick() -> Int64 {
        clock += 1_000
        return clock
    }

    /// Sends `outgoing` as a timeline event and, when `anchored`, its anchor from the same sender.
    @discardableResult
    mutating func send(_ outgoing: HaloBadgeOutgoing, as sender: UserID, id raw: String, anchorKey: HaloBadgeAnchor.Key?,
                       anchorSender: UserID? = nil, relatesTo: EventID? = nil, at timestamp: Int64? = nil) -> EventID {
        let eventID = Self.id(raw)
        events.append(HaloBadgeEvent(eventID: eventID, room: room, sender: sender, timestamp: timestamp ?? tick(), type: outgoing.type.rawValue,
                                     relatesTo: relatesTo, payload: .content(.object(outgoing.content))))
        if let anchorKey {
            anchors.append(HaloBadgeAnchor(room: room, stateKey: anchorKey.stateKey, sender: anchorSender ?? sender,
                                           contentJSON: HaloBadgeWire.anchorContentJSON(event: eventID, hash: outgoing.hash(sender: sender, room: room))))
        }
        return eventID
    }

    @discardableResult
    mutating func define(_ badgeID: String = "badge_night", revision: Int64 = 1, name: String = "Night Owl", status: HaloBadgeStatus = .active,
                         as sender: UserID = alice, anchored: Bool = true, id raw: String? = nil) -> EventID {
        let definition = HaloBadgeDefinition(badgeID: badgeID, revision: revision, status: status, name: name, description: "Late-night help",
                                             artwork: .template(Self.template))
        // swiftlint:disable:next force_try
        let outgoing = try! HaloBadgeWire.definition(definition, salt: "salt_\(badgeID)_\(revision)")
        return send(outgoing, as: sender, id: raw ?? "def_\(badgeID)_\(revision)",
                    anchorKey: anchored ? .definition(badgeID: badgeID, revision: revision) : nil)
    }

    @discardableResult
    mutating func award(_ awardID: String = "award_one", badge: String = "badge_night", definition: EventID, to recipients: [UserID],
                        message: String? = "Thank you", as sender: UserID = alice, anchored: Bool = true, at timestamp: Int64? = nil) -> EventID {
        let award = HaloBadgeAward(awardID: awardID, badgeID: badge, definition: definition, recipients: recipients, message: message)
        // swiftlint:disable:next force_try
        let outgoing = try! HaloBadgeWire.award(award, salt: "salt_\(awardID)")
        return send(outgoing, as: sender, id: "ev_\(awardID)", anchorKey: anchored ? .award(awardID: awardID) : nil, at: timestamp)
    }

    @discardableResult
    mutating func respond(_ answer: HaloBadgeAnswer, to award: EventID, as sender: UserID, id raw: String, at timestamp: Int64? = nil) -> EventID {
        // swiftlint:disable:next force_try
        let outgoing = try! HaloBadgeWire.response(HaloBadgeResponse(award: award, answer: answer, opID: "op_id_\(raw)"))
        return send(outgoing, as: sender, id: raw, anchorKey: nil, relatesTo: award, at: timestamp)
    }

    @discardableResult
    mutating func revoke(_ award: EventID, awardID: String = "award_one", recipient: UserID, reason: String? = "Mistake",
                         as sender: UserID = alice, id raw: String, anchored: Bool = true) -> EventID {
        // swiftlint:disable:next force_try
        let outgoing = try! HaloBadgeWire.revoke(HaloBadgeRevocation(award: award, awardID: awardID, recipient: recipient, reason: reason), salt: "salt_\(raw)")
        return send(outgoing, as: sender, id: raw, anchorKey: anchored ? .revoke(awardID: awardID, recipient: recipient) : nil, relatesTo: award)
    }

    func grant(_ recipient: UserID, award: EventID? = nil) -> HaloBadgeGrant? {
        state.grants.first { $0.recipient == recipient && (award == nil || $0.awardEventID == award) }
    }
}
