import Foundation
import HaloFoundation

// LifeShare domain models (docs/features/LIFESHARE.md §7, docs/lifeshare/PROTOCOL.md, ADR-0029). Pure; works on Linux.
// LifeShare is its own system: nothing here depends on Interactive Messages (ADR-0028).

/// A kind of life signal a person can share. Location is not a LifeShare signal of its own: it reuses Halo's existing
/// `m.location` sharing (LIFESHARE §3.4, founder 2026-12-03).
public enum LifeSignal: String, Sendable, Codable, CaseIterable, Hashable, Comparable {
    case sleep, activity, workout, recap

    /// The `m.room.message` `msgtype` of this signal (PROTOCOL §2).
    public var msgtype: String { LifeShareCodec.msgtypePrefix + rawValue }

    public static func < (lhs: Self, rhs: Self) -> Bool { (allCases.firstIndex(of: lhs) ?? 0) < (allCases.firstIndex(of: rhs) ?? 0) }
}

/// A calendar day in the sender's time zone, written `yyyy-MM-dd` on the wire.
public struct LocalDay: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard (1970...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day `date` falls on in `timeZone`.
    public init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1970
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    public init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var description: String {
        let y = String(year), m = month < 10 ? "0\(month)" : "\(month)", d = day < 10 ? "0\(day)" : "\(day)"
        return "\(y)-\(m)-\(d)"
    }

    /// The instant this day starts in `timeZone`, plus `hours` of wall-clock time (which may be negative or past 24).
    public func start(in timeZone: TimeZone, plusHours hours: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // Wall-clock hours: 18:00 stays 18:00 on a daylight-saving day (the calendar normalises day overflow).
        let days = Int((Double(hours) / 24).rounded(.down)), hour = hours - 24 * days
        return calendar.date(from: DateComponents(year: year, month: month, day: day + days, hour: hour))
            ?? Date(timeIntervalSince1970: 0)
    }

    /// The day before or after this one.
    public func adding(days: Int) -> LocalDay {
        let utc = TimeZone(identifier: "UTC") ?? .current
        return LocalDay(start(in: utc, plusHours: 12 + 24 * days), in: utc)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day) }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let value = LocalDay(string: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "day"))
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// A snapshot's identity (PROTOCOL §4): the signal plus what it describes, so the same day or workout always gets the same ID
/// on every device. `sleep:2026-12-03` (the morning of waking), `activity:2026-12-03`, `recap:2026-12-03`,
/// `workout:2026-12-03T06:30:00Z` (its start; no HealthKit identifier leaves the device).
public struct LifeSnapshotID: Hashable, Sendable, Codable, RawRepresentable, CustomStringConvertible {
    public let rawValue: String

    public init?(rawValue: String) {
        guard (3...80).contains(rawValue.count), let colon = rawValue.firstIndex(of: ":"),
              LifeSignal(rawValue: String(rawValue[..<colon])) != nil,
              rawValue.allSatisfy({ $0.isASCII && !$0.isWhitespace })
        else { return nil }
        self.rawValue = rawValue
    }

    public static func day(_ signal: LifeSignal, _ day: LocalDay) -> LifeSnapshotID {
        LifeSnapshotID(unchecked: "\(signal.rawValue):\(day)")
    }

    public static func workout(startingAt start: Date) -> LifeSnapshotID {
        LifeSnapshotID(unchecked: "workout:\(LifeShareCodec.timestamp(start))")
    }

    private init(unchecked: String) { rawValue = unchecked }

    /// The signal named before the colon.
    public var signal: LifeSignal? { rawValue.split(separator: ":").first.flatMap { LifeSignal(rawValue: String($0)) } }
    public var description: String { rawValue }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let value = LifeSnapshotID(rawValue: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "snapshot_id"))
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - Sleep

/// A sleep stage as HealthKit's `HKCategoryValueSleepAnalysis` defines it (iOS 16+), under Halo's own names.
public enum SleepStage: String, Sendable, Codable, CaseIterable, Hashable {
    case inBed = "in_bed"
    case awake
    /// Asleep, but the source didn't say which stage (older devices, third-party apps).
    case asleep
    case core
    case deep
    case rem

    public var isAsleep: Bool { self == .asleep || self == .core || self == .deep || self == .rem }
}

/// One stretch of one stage.
public struct SleepSegment: Hashable, Sendable {
    public let stage: SleepStage
    public let start: Date
    public let end: Date

    public init(stage: SleepStage, start: Date, end: Date) {
        self.stage = stage
        self.start = start
        self.end = end
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// One night's sleep. Every optional figure is absent when the sources didn't record it; none is ever estimated (LIFESHARE FR-S3).
public struct SleepSummary: Hashable, Sendable {
    /// When the night began (in bed, or the first sleep) and ended (the last sleep or wake).
    public let start: Date
    public let end: Date
    /// Time asleep, any stage.
    public let asleepMinutes: Int
    public let inBedMinutes: Int?
    public let awakeMinutes: Int?
    public let deepMinutes: Int?
    public let remMinutes: Int?
    public let coreMinutes: Int?
    /// Asleep without a stage.
    public let unspecifiedMinutes: Int?
    /// The night as non-overlapping stages, in order; empty when only totals are shared or known.
    public let segments: [SleepSegment]
    /// Halo's calculated score or one typed from Apple Health (D164); nil when there is none.
    public let score: SleepScore?

    public init(start: Date, end: Date, asleepMinutes: Int, inBedMinutes: Int? = nil, awakeMinutes: Int? = nil,
                deepMinutes: Int? = nil, remMinutes: Int? = nil, coreMinutes: Int? = nil, unspecifiedMinutes: Int? = nil,
                segments: [SleepSegment] = [], score: SleepScore? = nil) {
        self.start = start
        self.end = end
        self.asleepMinutes = asleepMinutes
        self.inBedMinutes = inBedMinutes
        self.awakeMinutes = awakeMinutes
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.coreMinutes = coreMinutes
        self.unspecifiedMinutes = unspecifiedMinutes
        self.segments = segments
        self.score = score
    }

    /// Whether the source recorded stages (deep, REM or core), not just "asleep".
    public var hasStages: Bool { deepMinutes != nil || remMinutes != nil || coreMinutes != nil }

    /// The same night without the stage timeline (for the daily recap, and when the person leaves it out).
    public var withoutSegments: SleepSummary {
        SleepSummary(start: start, end: end, asleepMinutes: asleepMinutes, inBedMinutes: inBedMinutes, awakeMinutes: awakeMinutes,
                     deepMinutes: deepMinutes, remMinutes: remMinutes, coreMinutes: coreMinutes,
                     unspecifiedMinutes: unspecifiedMinutes, segments: [], score: score)
    }

    /// The same night with another score, or none.
    public func with(score: SleepScore?) -> SleepSummary {
        SleepSummary(start: start, end: end, asleepMinutes: asleepMinutes, inBedMinutes: inBedMinutes, awakeMinutes: awakeMinutes,
                     deepMinutes: deepMinutes, remMinutes: remMinutes, coreMinutes: coreMinutes,
                     unspecifiedMinutes: unspecifiedMinutes, segments: segments, score: score)
    }
}

// MARK: - Activity

/// The person's Move, Exercise and Stand goals, when Activity rings are set up.
public struct ActivityGoals: Hashable, Sendable {
    public let activeKilocalories: Int?
    public let exerciseMinutes: Int?
    public let standHours: Int?

    public init(activeKilocalories: Int? = nil, exerciseMinutes: Int? = nil, standHours: Int? = nil) {
        self.activeKilocalories = activeKilocalories
        self.exerciseMinutes = exerciseMinutes
        self.standHours = standHours
    }

    public var isEmpty: Bool { activeKilocalories == nil && exerciseMinutes == nil && standHours == nil }
}

/// One day's activity up to `end`. HealthKit's statistics merge overlapping sources (iPhone and Watch) before Halo sees them.
public struct ActivitySummary: Hashable, Sendable {
    public let start: Date
    public let end: Date
    public let steps: Int?
    public let distanceMeters: Int?
    public let activeKilocalories: Int?
    public let exerciseMinutes: Int?
    public let standHours: Int?
    public let goals: ActivityGoals?

    public init(start: Date, end: Date, steps: Int? = nil, distanceMeters: Int? = nil, activeKilocalories: Int? = nil,
                exerciseMinutes: Int? = nil, standHours: Int? = nil, goals: ActivityGoals? = nil) {
        self.start = start
        self.end = end
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.activeKilocalories = activeKilocalories
        self.exerciseMinutes = exerciseMinutes
        self.standHours = standHours
        self.goals = goals.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// No figure was recorded at all.
    public var isEmpty: Bool {
        steps == nil && distanceMeters == nil && activeKilocalories == nil && exerciseMinutes == nil && standHours == nil
    }

    /// Progress toward each goal, 0… (may pass 1); `nil` where the figure or the goal is missing or the goal is 0.
    public var moveProgress: Double? { Self.progress(activeKilocalories, goals?.activeKilocalories) }
    public var exerciseProgress: Double? { Self.progress(exerciseMinutes, goals?.exerciseMinutes) }
    public var standProgress: Double? { Self.progress(standHours, goals?.standHours) }

    static func progress(_ value: Int?, _ goal: Int?) -> Double? {
        guard let value, let goal, goal > 0 else { return nil }
        return Double(value) / Double(goal)
    }
}

// MARK: - Workout

/// A workout type. Unknown HealthKit types become `other`; receivers treat an unknown wire value as `other` too.
public enum WorkoutKind: String, Sendable, Codable, CaseIterable, Hashable {
    case running, walking, hiking, cycling, swimming, rowing, elliptical, stairs
    case strength, hiit, yoga, pilates, dance, cooldown, mindfulness
    case soccer, basketball, tennis, badminton, golf, skiing, snowboarding, climbing, boxing, martialArts = "martial_arts"
    case other

    /// Distance makes sense for this kind (the card shows it only then, and only when recorded).
    public var hasDistance: Bool { [.running, .walking, .hiking, .cycling, .swimming, .rowing, .skiing].contains(self) }
}

/// One finished workout.
public struct WorkoutSummary: Hashable, Sendable {
    public let kind: WorkoutKind
    public let start: Date
    public let end: Date
    /// Time actually working out (pauses excluded), in seconds.
    public let durationSeconds: Int
    public let distanceMeters: Int?
    public let activeKilocalories: Int?
    /// Only when heart-rate reading is authorised and samples exist.
    public let averageHeartRate: Int?

    public init(kind: WorkoutKind, start: Date, end: Date, durationSeconds: Int, distanceMeters: Int? = nil,
                activeKilocalories: Int? = nil, averageHeartRate: Int? = nil) {
        self.kind = kind
        self.start = start
        self.end = end
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.activeKilocalories = activeKilocalories
        self.averageHeartRate = averageHeartRate
    }

    public var withoutHeartRate: WorkoutSummary {
        WorkoutSummary(kind: kind, start: start, end: end, durationSeconds: durationSeconds, distanceMeters: distanceMeters,
                       activeKilocalories: activeKilocalories, averageHeartRate: nil)
    }
}

// MARK: - Daily recap

/// One day in one card: last night's sleep, the day's activity and workouts, and optionally a place name the person typed.
public struct DailyRecap: Hashable, Sendable {
    public let sleep: SleepSummary?
    public let activity: ActivitySummary?
    public let workouts: [WorkoutSummary]
    /// A short place the person chose to add ("Singapore"); never filled in automatically.
    public let place: String?

    public init(sleep: SleepSummary?, activity: ActivitySummary?, workouts: [WorkoutSummary], place: String? = nil) {
        self.sleep = sleep?.withoutSegments
        self.activity = activity.flatMap { $0.isEmpty ? nil : $0 }
        self.workouts = Array(workouts.sorted { $0.start < $1.start }.prefix(LifeShareCodec.maximumRecapWorkouts))
        let trimmed = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.place = trimmed.isEmpty ? nil : String(trimmed.prefix(LifeShareCodec.maximumPlaceLength))
    }

    /// Nothing to show: the recap isn't offered then.
    public var isEmpty: Bool { sleep == nil && activity == nil && workouts.isEmpty }
}

// MARK: - Snapshot

/// What a snapshot holds.
public enum LifePayload: Hashable, Sendable {
    case sleep(SleepSummary)
    case activity(ActivitySummary)
    case workout(WorkoutSummary)
    case recap(DailyRecap)

    public var signal: LifeSignal {
        switch self {
        case .sleep: .sleep
        case .activity: .activity
        case .workout: .workout
        case .recap: .recap
        }
    }
}

/// An immutable snapshot of one signal, as sent in one message (PROTOCOL §4). A later change of the same data is a new message
/// with the same `id` and a higher `revision` (PROTOCOL §6); messages already sent are never edited.
public struct LifeSnapshot: Hashable, Sendable {
    public let id: LifeSnapshotID
    public let revision: Int
    public let createdAt: Date
    /// The sender's IANA time zone, for showing bedtimes and days as the sender lived them.
    public let timeZoneID: String
    /// The day it is about, in that time zone.
    public let day: LocalDay
    public let payload: LifePayload

    public init(id: LifeSnapshotID, revision: Int = 1, createdAt: Date, timeZoneID: String, day: LocalDay, payload: LifePayload) {
        self.id = id
        self.revision = revision
        self.createdAt = createdAt
        self.timeZoneID = timeZoneID
        self.day = day
        self.payload = payload
    }

    public var signal: LifeSignal { payload.signal }
    /// The sender's time zone; the receiver's own when the identifier is unknown here.
    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    public func with(revision: Int, createdAt: Date? = nil) -> LifeSnapshot {
        LifeSnapshot(id: id, revision: revision, createdAt: createdAt ?? self.createdAt, timeZoneID: timeZoneID, day: day, payload: payload)
    }
}

/// What a timeline row knows about a LifeShare message (PROTOCOL §8).
public enum LifeTimelineContent: Hashable, Sendable {
    case snapshot(LifeSnapshot)
    /// A newer schema major version than this Halo reads: the row shows the body and a hint to update Halo.
    case newerVersion
}
