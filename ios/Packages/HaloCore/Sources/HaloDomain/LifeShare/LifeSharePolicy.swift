import Foundation
import HaloFoundation

/// What the person allows to be shared, and where (LIFESHARE §3.6). Reading health data (HealthKit's permission) and sharing
/// it into a chat (this policy) are separate: nothing is shared because Halo can read it. Manual sharing — preview, then
/// Send — is the default; automatic sharing needs the master switch **and** a per-chat, per-signal opt-in.
public struct LifeSharePolicy: Hashable, Sendable, Codable {
    /// Signals the person shares at all. Off removes the signal from LifeShare's share buttons and from automatic sharing.
    public var sharedSignals: Set<LifeSignal>
    /// Master switch for automatic sharing; off by default.
    public var automaticSharing: Bool
    /// When automatic sharing was turned on: only what happens after it is shared automatically (never retroactively).
    public var automaticSince: Date?
    /// Sleep cards carry the stage timeline (on by default; totals are always shared).
    public var includesSleepStages: Bool
    /// Workout cards carry the average heart rate when it is known (on by default).
    public var includesHeartRate: Bool
    /// Per-chat rules, keyed by room ID; chats without an entry follow the defaults (manual allowed, nothing automatic).
    public private(set) var rooms: [String: RoomLifeRule]

    public init(sharedSignals: Set<LifeSignal> = Set(LifeSignal.allCases), automaticSharing: Bool = false,
                includesSleepStages: Bool = true, includesHeartRate: Bool = true, rooms: [RoomID: RoomLifeRule] = [:]) {
        self.sharedSignals = sharedSignals
        self.automaticSharing = automaticSharing
        self.includesSleepStages = includesSleepStages
        self.includesHeartRate = includesHeartRate
        self.rooms = Dictionary(uniqueKeysWithValues: rooms.map { ($0.key.rawValue, $0.value) })
    }

    public static let `default` = LifeSharePolicy()

    public func rule(for room: RoomID) -> RoomLifeRule { rooms[room.rawValue] ?? RoomLifeRule() }

    public mutating func setRule(_ rule: RoomLifeRule, for room: RoomID) {
        rooms[room.rawValue] = rule.isDefault ? nil : rule
    }

    /// Chats with a rule of their own, for Settings.
    public var configuredRooms: [RoomID] { rooms.keys.sorted().compactMap { try? RoomID($0) } }

    /// Whether `signal` may be shared into `room` by hand.
    public func manualDecision(_ signal: LifeSignal, in room: RoomID) -> LifeShareDecision {
        guard sharedSignals.contains(signal) else { return .signalOff }
        guard !rule(for: room).blocked.contains(signal) else { return .blockedInChat }
        return .allowed
    }

    /// The chats `signal` is shared into automatically, in a stable order. Empty unless the master switch is on.
    public func automaticRooms(for signal: LifeSignal) -> [RoomID] {
        guard automaticSharing, sharedSignals.contains(signal) else { return [] }
        return rooms.keys.sorted().compactMap { key in
            guard let rule = rooms[key], rule.automatic.contains(signal), !rule.blocked.contains(signal) else { return nil }
            return try? RoomID(key)
        }
    }

    /// What the snapshot looks like after the person's "leave out" settings (stages, heart rate), before preview and send.
    public func applied(to payload: LifePayload) -> LifePayload {
        switch payload {
        case .sleep(let sleep): .sleep(includesSleepStages ? sleep : sleep.withoutSegments)
        case .workout(let workout): .workout(includesHeartRate ? workout : workout.withoutHeartRate)
        case .recap(let recap):
            .recap(includesHeartRate ? recap : DailyRecap(sleep: recap.sleep, activity: recap.activity,
                                                          workouts: recap.workouts.map(\.withoutHeartRate), place: recap.place))
        case .activity: payload
        }
    }
}

/// One chat's rule.
public struct RoomLifeRule: Hashable, Sendable, Codable {
    /// Signals never shared into this chat ("Stop sharing" here). Already-sent messages stay: others have received them.
    public var blocked: Set<LifeSignal>
    /// Signals shared automatically into this chat (needs the master switch).
    public var automatic: Set<LifeSignal>

    public init(blocked: Set<LifeSignal> = [], automatic: Set<LifeSignal> = []) {
        self.blocked = blocked
        self.automatic = automatic.subtracting(blocked)
    }

    public var isDefault: Bool { blocked.isEmpty && automatic.isEmpty }

    public mutating func block(_ signal: LifeSignal) {
        blocked.insert(signal)
        automatic.remove(signal)
    }
}

public enum LifeShareDecision: Hashable, Sendable {
    case allowed
    /// The person turned the signal off in LifeShare settings.
    case signalOff
    /// The person stopped sharing it in this chat.
    case blockedInChat
}

// MARK: - Ledger

public enum LifeShareOrigin: String, Hashable, Sendable, Codable {
    case manual, automatic
}

/// One snapshot revision sent (or being sent) to one chat. The ledger is Halo's own intent record, not a copy of Matrix
/// state: it only stops Halo sending the same thing twice (AGENTS §4.1).
public struct LifeShareRecord: Hashable, Sendable {
    public enum State: String, Hashable, Sendable, Codable {
        /// Written before the send; left behind only if Halo stopped mid-send, and then counts as sent (no duplicates).
        case reserved
        /// The message is in the SDK's send queue, which retries and survives restarts by itself.
        case queued
    }

    public let room: RoomID
    public let snapshotID: LifeSnapshotID
    public let revision: Int
    public let fingerprint: String
    public let sentAt: Date
    public let origin: LifeShareOrigin
    public var state: State

    public init(room: RoomID, snapshotID: LifeSnapshotID, revision: Int, fingerprint: String, sentAt: Date,
                origin: LifeShareOrigin, state: State = .reserved) {
        self.room = room
        self.snapshotID = snapshotID
        self.revision = revision
        self.fingerprint = fingerprint
        self.sentAt = sentAt
        self.origin = origin
        self.state = state
    }
}

/// What to do with a snapshot for one chat (PROTOCOL §6).
public enum LifeSharePlan: Hashable, Sendable {
    /// Send it with this revision.
    case send(revision: Int)
    /// The chat already has exactly this.
    case alreadyShared(LifeShareRecord)
    /// The data changed since it was sent automatically; automatic sharing never sends corrections by itself.
    case changedSinceAutomaticShare(LifeShareRecord)
}

public enum LifeShareLedger {
    /// Revision 1 the first time; a repeat of the same data is refused; changed data shared by hand becomes the next revision.
    public static func plan(fingerprint: String, latest: LifeShareRecord?, origin: LifeShareOrigin) -> LifeSharePlan {
        guard let latest else { return .send(revision: 1) }
        if latest.fingerprint == fingerprint { return .alreadyShared(latest) }
        switch origin {
        case .manual: return .send(revision: latest.revision + 1)
        case .automatic: return .changedSinceAutomaticShare(latest)
        }
    }
}

/// Receiving side of revisions: among the loaded LifeShare messages, which are replaced by a later revision from the same
/// sender (PROTOCOL §6). The card of a replaced one says "Updated"; nothing is hidden or edited.
public enum LifeRevisionIndex {
    public struct Key: Hashable, Sendable {
        public let sender: String
        public let snapshotID: LifeSnapshotID
        public init(sender: String, snapshotID: LifeSnapshotID) {
            self.sender = sender
            self.snapshotID = snapshotID
        }
    }

    /// The newest revision per sender and snapshot.
    public static func latest(_ entries: [(sender: String, snapshot: LifeSnapshot)]) -> [Key: Int] {
        var result: [Key: Int] = [:]
        for entry in entries {
            let key = Key(sender: entry.sender, snapshotID: entry.snapshot.id)
            result[key] = max(result[key] ?? 0, entry.snapshot.revision)
        }
        return result
    }
}
