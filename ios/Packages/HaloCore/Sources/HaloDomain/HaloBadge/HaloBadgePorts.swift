import Foundation
import HaloFoundation

/// The notify `m.text` sent after an award is anchored: mentions the recipients so they get a push through normal push rules
/// (a hint, never truth: Invariant 2) and every Matrix client shows a readable line. It names neither the badge nor the message,
/// so it never carries more than the room already shows.
public struct HaloBadgeNotice: Sendable, Equatable {
    public let body: String
    public let recipients: [UserID]
    public let award: EventID

    public init(body: String, recipients: [UserID], award: EventID) {
        self.body = body
        self.recipients = recipients
        self.award = award
    }

    public static func awarded(_ award: EventID, to recipients: [UserID]) -> HaloBadgeNotice {
        HaloBadgeNotice(body: coreString("A badge was awarded in this room. Open Halo to see it."), recipients: recipients, award: award)
    }

    public var contentJSON: Data {
        CanonicalJSON.encode(.object([
            "msgtype": .string("m.text"), "body": .string(body),
            "m.mentions": .object(["user_ids": .array(recipients.map { .string($0.rawValue) })]),
            HaloBadgeEventType.notifyKey: .object(["award": .string(award.rawValue)]),
        ]))
    }
}

/// Badge reads and writes over Matrix. Implemented by `MatrixHaloBadgeTransport`.
public protocol HaloBadgeTransportPort: Sendable {
    /// This session's user; nil while signed out.
    func me() async -> UserID?
    /// Whether this user may send `one.mbm.halo.badge.anchor` in `room` now. False when it can't be told (fail-closed).
    func canAdminister(in room: RoomID) async -> Bool
    /// Whether this user may raise the anchor's power level ("Set up Badges").
    func canSetUp(in room: RoomID) async -> Bool
    /// The power level the room requires for anchors now; nil when it can't be read. 100 once "Set up Badges" ran.
    func anchorLevel(in room: RoomID) async -> Int64?
    /// Whether the device's copy of room state holds any badge anchor. Local only: the collection asks this of every chat
    /// before paying for a `read`. False when it can't be told.
    func hasRecords(in room: RoomID) async -> Bool
    /// Whether `room` is encrypted; true when it can't be told.
    func isEncrypted(_ room: RoomID) async -> Bool
    /// Joined members now.
    func members(of room: RoomID) async throws(HaloError) -> Set<UserID>
    /// Sends one badge event (encrypted in an encrypted room) and returns its event ID once the server accepted it.
    func send(_ event: HaloBadgeOutgoing, in room: RoomID) async throws(HaloError) -> EventID
    /// Writes the anchor state event. Throws `.forbidden` when the power level doesn't allow it (enforced by the homeserver).
    func anchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, in room: RoomID) async throws(HaloError)
    func notify(_ notice: HaloBadgeNotice, in room: RoomID) async throws(HaloError)
    /// Sets `events["one.mbm.halo.badge.anchor"]` in `m.room.power_levels` to `level`, keeping every other field.
    func requireAnchorLevel(_ level: Int64, in room: RoomID) async throws(HaloError)
    /// Anchors from the device's copy of room state, every anchored event, and every response or revocation related to an award.
    func read(room: RoomID) async throws(HaloError) -> HaloBadgeRoomRead
}

/// One badge write this device started and hasn't finished: send → anchor → notify. Kept with its exact content, so a retry after
/// a crash or while offline sends the same record (same IDs, same hash). A resend after a lost reply creates a second event with
/// the same IDs; only the one the anchor names counts, so the retry is harmless.
public struct HaloBadgeOutboxEntry: Sendable, Equatable, Identifiable {
    public enum Step: String, Sendable, Equatable {
        case send, anchor, notify
    }

    public let room: RoomID
    public let outgoing: HaloBadgeOutgoing
    /// Nil for a response, which needs no anchor.
    public let anchorKey: HaloBadgeAnchor.Key?
    /// Recipients to mention once anchored; empty for no notice.
    public let notify: [UserID]
    public var step: Step
    public var eventID: EventID?
    /// Milliseconds since 1970 of the last attempt.
    public var attemptedAt: Int64
    /// Failed attempts so far (each a retryable failure); the outbox gives up after `HaloBadgeOutboxEntry.maximumAttempts`.
    public var failures: Int
    /// Milliseconds since 1970 when the person started this write.
    public let createdAt: Int64

    /// A write still failing after this many tries and this long is dropped rather than shown as "Sending…" forever.
    public static let maximumAttempts = 20
    public static let maximumAge: Int64 = 3 * 24 * 60 * 60 * 1000

    public init(room: RoomID, outgoing: HaloBadgeOutgoing, anchorKey: HaloBadgeAnchor.Key?, notify: [UserID], step: Step = .send,
                eventID: EventID? = nil, attemptedAt: Int64, failures: Int = 0, createdAt: Int64? = nil) {
        self.room = room
        self.outgoing = outgoing
        self.anchorKey = anchorKey
        self.notify = notify
        self.step = step
        self.eventID = eventID
        self.attemptedAt = attemptedAt
        self.failures = failures
        self.createdAt = createdAt ?? attemptedAt
    }

    /// Whether a write that just failed again should be given up: tried often enough, and long enough, that it isn't a blip.
    public func isExhausted(at now: Int64) -> Bool {
        failures >= Self.maximumAttempts && now - createdAt >= Self.maximumAge
    }

    /// Unique per write: the anchor's state key, or the response's op ID.
    public var id: String {
        "\(room.rawValue)|\(anchorKey?.stateKey ?? "response:" + (outgoing.content["op_id"]?.string ?? ""))"
    }
}

/// Where outbox entries are kept: `halo_badge_outbox` in the account's search index file, faked in `HaloTestSupport`.
/// An explicit local intent (Invariant 1), never Matrix state.
public protocol HaloBadgeOutboxPort: Sendable {
    func badgeOutbox() async throws(HaloError) -> [HaloBadgeOutboxEntry]
    /// Inserts or replaces by `id`.
    func record(_ entry: HaloBadgeOutboxEntry) async throws(HaloError)
    func removeBadgeOutbox(id: String) async throws(HaloError)
}

/// A badge notice as a chat timeline reads it: which award it points at and whom it mentions. A hint only (Invariant 2): anyone
/// in the room can send one, so the timeline checks the award against the room's anchored records before calling it real.
public struct HaloBadgeNoticeRef: Sendable, Equatable, Hashable {
    public let award: EventID
    public let recipients: [UserID]

    public init(award: EventID, recipients: [UserID]) {
        self.award = award
        self.recipients = recipients
    }

    /// From a whole event's JSON (`content` inside); nil unless it carries the notify key with a valid award event ID.
    public static func decode(eventJSON: Data) -> HaloBadgeNoticeRef? {
        // best-effort: anything that isn't valid JSON isn't a notice
        guard case .object(let event)? = try? CanonicalJSON.parse(eventJSON), case .object(let content)? = event["content"],
              let raw = content[HaloBadgeEventType.notifyKey]?["award"]?.string,
              let award = try? EventID(raw)  // best-effort: a malformed ID isn't a notice
        else { return nil }
        let mentioned = content["m.mentions"]?["user_ids"]?.array?.compactMap(\.string) ?? []
        let recipients = mentioned.prefix(HaloBadgeProtocol.maximumRecipients).compactMap { try? UserID($0) }  // best-effort: invalid IDs dropped
        return HaloBadgeNoticeRef(award: award, recipients: Array(recipients))
    }
}
