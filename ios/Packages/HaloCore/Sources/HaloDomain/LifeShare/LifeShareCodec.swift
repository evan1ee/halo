import Foundation
import HaloFoundation

/// Writes and reads LifeShare messages (docs/lifeshare/PROTOCOL.md, ADR-0029): an `m.room.message` whose `msgtype` is
/// `one.mbm.halo.life.<signal>`, a complete English `body` for every other client, and the snapshot under the namespaced key
/// `one.mbm.halo.life`. Pure; works on Linux. Unknown fields are ignored; anything out of range makes the event fall back to its body.
public enum LifeShareCodec {
    public static let msgtypePrefix = "one.mbm.halo.life."
    /// The content key of the snapshot object (D63 namespace).
    public static let contentKey = "one.mbm.halo.life"
    /// The schema major version this Halo writes and reads (PROTOCOL §5). Additions that old readers can ignore keep it.
    public static let schemaVersion = 1
    /// Content larger than this is refused when sending and rendered as fallback text when received.
    public static let maximumContentBytes = 16 * 1024
    public static let maximumStageSegments = 240
    public static let maximumRecapWorkouts = 8
    public static let maximumPlaceLength = 60

    /// The msgtypes Halo shows as LifeShare cards.
    public static var msgtypes: [String] { LifeSignal.allCases.map(\.msgtype) }

    // MARK: Encoding

    /// The full `m.room.message` content to send, as JSON (`msgtype`, `body`, `m.mentions`, the snapshot object).
    public static func encodeContent(_ snapshot: LifeSnapshot) throws(HaloError) -> Data {
        let content: [String: Any] = [
            "msgtype": snapshot.signal.msgtype,
            "body": LifeFallbackText.body(for: snapshot),
            "m.mentions": [String: Any](),
            contentKey: object(of: snapshot),
        ]
        guard JSONSerialization.isValidJSONObject(content),
              let data = try? JSONSerialization.data(withJSONObject: content, options: [.sortedKeys])
        else { throw .invalidInput("LIFE_ENCODING") }
        guard data.count <= maximumContentBytes else { throw .invalidInput("LIFE_TOO_LARGE") }
        // Never send what Halo itself would refuse to read.
        guard case .snapshot = decode(msgtype: snapshot.signal.msgtype, content: content) else { throw .invalidInput("LIFE_INVALID") }
        return data
    }

    /// A stable fingerprint of what the snapshot says (not when it was made or its revision), to tell a repeat from a change.
    public static func fingerprint(of payload: LifePayload) -> String {
        let object: [String: Any] = ["p": payloadObject(payload)]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325  // FNV-1a 64
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    static func object(of snapshot: LifeSnapshot) -> [String: Any] {
        var object: [String: Any] = [
            "v": schemaVersion,
            "snapshot_id": snapshot.id.rawValue,
            "revision": snapshot.revision,
            "created_at": timestamp(snapshot.createdAt),
            "timezone": snapshot.timeZoneID,
            "day": snapshot.day.description,
        ]
        object[snapshot.signal.rawValue] = payloadObject(snapshot.payload)
        return object
    }

    static func payloadObject(_ payload: LifePayload) -> [String: Any] {
        switch payload {
        case .sleep(let sleep): sleepObject(sleep, includeStages: true)
        case .activity(let activity): activityObject(activity)
        case .workout(let workout): workoutObject(workout)
        case .recap(let recap): recapObject(recap)
        }
    }

    static func sleepObject(_ sleep: SleepSummary, includeStages: Bool) -> [String: Any] {
        var object: [String: Any] = ["start": timestamp(sleep.start), "end": timestamp(sleep.end), "asleep_min": sleep.asleepMinutes]
        object["in_bed_min"] = sleep.inBedMinutes
        object["awake_min"] = sleep.awakeMinutes
        object["deep_min"] = sleep.deepMinutes
        object["rem_min"] = sleep.remMinutes
        object["core_min"] = sleep.coreMinutes
        object["unspecified_min"] = sleep.unspecifiedMinutes
        if let score = sleep.score { object["score"] = scoreObject(score) }
        if includeStages, !sleep.segments.isEmpty, sleep.segments.count <= maximumStageSegments {
            // Both ends are rounded to the minute grid, so rounded segments never overlap; ones that round to nothing are left out.
            object["stages"] = sleep.segments.compactMap { segment -> [String: Any]? in
                let offset = minutes(segment.start.timeIntervalSince(sleep.start)), endOffset = minutes(segment.end.timeIntervalSince(sleep.start))
                guard endOffset > offset else { return nil }
                return ["stage": segment.stage.rawValue, "offset_min": offset, "duration_min": endOffset - offset]
            }
        }
        return object
    }

    static func scoreObject(_ score: SleepScore) -> [String: Any] {
        var object: [String: Any] = ["value": score.value, "source": score.source.rawValue]
        object["duration_pts"] = score.durationPoints
        object["bedtime_pts"] = score.bedtimePoints
        object["interruptions_pts"] = score.interruptionPoints
        return object
    }

    /// PROTOCOL §4: Halo's score carries its three parts, adding up to `value`; a score from Apple Health carries none.
    static func score(_ object: [String: Any]) -> SleepScore? {
        guard let value = bounded(object["value"], SleepScore.range),
              let source = (object["source"] as? String).flatMap(SleepScore.Source.init(rawValue:))
        else { return nil }
        switch source {
        case .appleHealth:
            guard object["duration_pts"] == nil, object["bedtime_pts"] == nil, object["interruptions_pts"] == nil else { return nil }
            return SleepScore(appleHealth: value)
        case .halo:
            guard let duration = bounded(object["duration_pts"], SleepScore.durationRange),
                  let bedtime = bounded(object["bedtime_pts"], SleepScore.bedtimeRange),
                  let interruptions = bounded(object["interruptions_pts"], SleepScore.interruptionsRange),
                  let score = SleepScore(durationPoints: duration, bedtimePoints: bedtime, interruptionPoints: interruptions),
                  score.value == value
            else { return nil }
            return score
        }
    }

    static func activityObject(_ activity: ActivitySummary) -> [String: Any] {
        var object: [String: Any] = ["start": timestamp(activity.start), "end": timestamp(activity.end)]
        object["steps"] = activity.steps
        object["distance_m"] = activity.distanceMeters
        object["active_kcal"] = activity.activeKilocalories
        object["exercise_min"] = activity.exerciseMinutes
        object["stand_h"] = activity.standHours
        if let goals = activity.goals {
            var goalObject: [String: Any] = [:]
            goalObject["active_kcal"] = goals.activeKilocalories
            goalObject["exercise_min"] = goals.exerciseMinutes
            goalObject["stand_h"] = goals.standHours
            object["goals"] = goalObject
        }
        return object
    }

    static func workoutObject(_ workout: WorkoutSummary) -> [String: Any] {
        var object: [String: Any] = [
            "type": workout.kind.rawValue, "start": timestamp(workout.start), "end": timestamp(workout.end),
            "duration_s": workout.durationSeconds,
        ]
        object["distance_m"] = workout.distanceMeters
        object["active_kcal"] = workout.activeKilocalories
        object["avg_hr_bpm"] = workout.averageHeartRate
        return object
    }

    static func recapObject(_ recap: DailyRecap) -> [String: Any] {
        var object: [String: Any] = [:]
        if let sleep = recap.sleep { object["sleep"] = sleepObject(sleep, includeStages: false) }
        if let activity = recap.activity { object["activity"] = activityObject(activity) }
        if !recap.workouts.isEmpty { object["workouts"] = recap.workouts.map(workoutObject) }
        object["place"] = recap.place
        return object
    }

    // MARK: Decoding

    /// The outcome of reading one event.
    public enum Decoded: Hashable, Sendable {
        case snapshot(LifeSnapshot)
        /// The sender's Halo writes a newer major version.
        case newerVersion
        /// Not a valid LifeShare message: show the body.
        case invalid
    }

    /// Reads a whole event as the server sends it (`type`, `content`, …). `nil` when it isn't a LifeShare message at all.
    public static func decode(event json: Data) -> Decoded? {
        guard json.count <= maximumContentBytes * 2,
              let event = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              event["type"] as? String == "m.room.message",
              let content = event["content"] as? [String: Any],
              let msgtype = content["msgtype"] as? String, msgtype.hasPrefix(msgtypePrefix)
        else { return nil }
        return decode(msgtype: msgtype, content: content)
    }

    /// Reads an `m.room.message` content whose msgtype starts with the LifeShare prefix.
    /// An edit (`m.replace`) is never a snapshot: snapshots are immutable (PROTOCOL §6), and an edit's content is whatever its
    /// sender wrote.
    public static func decode(msgtype: String, content: [String: Any]) -> Decoded {
        if (content["m.relates_to"] as? [String: Any])?["rel_type"] as? String == "m.replace" { return .invalid }
        guard let signal = LifeSignal(rawValue: String(msgtype.dropFirst(msgtypePrefix.count))),
              msgtype.hasPrefix(msgtypePrefix),
              let size = try? JSONSerialization.data(withJSONObject: content).count, size <= maximumContentBytes,
              let object = content[contentKey] as? [String: Any],
              let version = integer(object["v"])
        else { return .invalid }
        guard version >= 1 else { return .invalid }
        guard version <= schemaVersion else { return .newerVersion }
        guard let id = (object["snapshot_id"] as? String).flatMap(LifeSnapshotID.init(rawValue:)), id.signal == signal,
              let revision = integer(object["revision"]), (1...1_000).contains(revision),
              let createdAt = (object["created_at"] as? String).flatMap(date),
              let zone = object["timezone"] as? String, (1...64).contains(zone.count),
              let day = (object["day"] as? String).flatMap(LocalDay.init(string:)),
              let body = object[signal.rawValue] as? [String: Any]
        else { return .invalid }
        let payload: LifePayload?
        switch signal {
        case .sleep: payload = sleep(body, stages: true).map(LifePayload.sleep)
        case .activity: payload = activity(body).map(LifePayload.activity)
        case .workout: payload = workout(body).map(LifePayload.workout)
        case .recap: payload = recap(body).map(LifePayload.recap)
        }
        guard let payload else { return .invalid }
        return .snapshot(LifeSnapshot(id: id, revision: revision, createdAt: createdAt, timeZoneID: zone, day: day, payload: payload))
    }

    static func sleep(_ object: [String: Any], stages: Bool) -> SleepSummary? {
        guard let start = (object["start"] as? String).flatMap(date), let end = (object["end"] as? String).flatMap(date),
              start < end, end.timeIntervalSince(start) <= 24 * 3_600,
              let asleep = bounded(object["asleep_min"], 0...1_440)
        else { return nil }
        let span = Int((end.timeIntervalSince(start) / 60).rounded())
        let parts = ["in_bed_min", "awake_min", "deep_min", "rem_min", "core_min", "unspecified_min"].map { key -> Int?? in
            guard object[key] != nil else { return .some(nil) }  // absent: fine
            guard let value = bounded(object[key], 0...1_440) else { return nil }  // present but invalid
            return .some(value)
        }
        guard parts.allSatisfy({ $0 != nil }) else { return nil }
        let values = parts.map { $0 ?? nil }
        // Stage minutes can't add up to more than the asleep time (one minute of rounding per stage allowed), nor asleep exceed the night.
        let stageSum = [values[2], values[3], values[4], values[5]].compactMap { $0 }.reduce(0, +)
        guard asleep <= span + 1, stageSum <= asleep + 4 else { return nil }
        var segments: [SleepSegment] = []
        if stages, let raw = object["stages"] {
            guard let list = raw as? [[String: Any]], list.count <= maximumStageSegments else { return nil }
            var cursor = 0
            for item in list {
                guard let stage = (item["stage"] as? String).flatMap(SleepStage.init(rawValue:)),
                      let offset = bounded(item["offset_min"], 0...1_440), let duration = bounded(item["duration_min"], 1...1_440),
                      offset >= cursor, offset + duration <= span + 1
                else { return nil }
                cursor = offset + duration
                segments.append(SleepSegment(stage: stage, start: start.addingTimeInterval(Double(offset) * 60),
                                             end: start.addingTimeInterval(Double(offset + duration) * 60)))
            }
        }
        var scoreValue: SleepScore?
        if let raw = object["score"] {
            guard let value = (raw as? [String: Any]).flatMap(score) else { return nil }
            scoreValue = value
        }
        return SleepSummary(start: start, end: end, asleepMinutes: asleep, inBedMinutes: values[0], awakeMinutes: values[1],
                            deepMinutes: values[2], remMinutes: values[3], coreMinutes: values[4], unspecifiedMinutes: values[5],
                            segments: segments, score: scoreValue)
    }

    static func activity(_ object: [String: Any]) -> ActivitySummary? {
        guard let start = (object["start"] as? String).flatMap(date), let end = (object["end"] as? String).flatMap(date),
              start <= end, end.timeIntervalSince(start) <= 25 * 3_600
        else { return nil }
        guard let steps = optional(object, "steps", 0...300_000), let distance = optional(object, "distance_m", 0...500_000),
              let kcal = optional(object, "active_kcal", 0...20_000), let exercise = optional(object, "exercise_min", 0...1_440),
              let stand = optional(object, "stand_h", 0...24)
        else { return nil }
        var goals: ActivityGoals?
        if let raw = object["goals"] {
            guard let goalObject = raw as? [String: Any],
                  let move = optional(goalObject, "active_kcal", 0...20_000), let exerciseGoal = optional(goalObject, "exercise_min", 0...1_440),
                  let standGoal = optional(goalObject, "stand_h", 0...24)
            else { return nil }
            goals = ActivityGoals(activeKilocalories: move, exerciseMinutes: exerciseGoal, standHours: standGoal)
        }
        let summary = ActivitySummary(start: start, end: end, steps: steps, distanceMeters: distance, activeKilocalories: kcal,
                                      exerciseMinutes: exercise, standHours: stand, goals: goals)
        return summary.isEmpty ? nil : summary
    }

    static func workout(_ object: [String: Any]) -> WorkoutSummary? {
        guard let type = object["type"] as? String, (1...40).contains(type.count),
              let start = (object["start"] as? String).flatMap(date), let end = (object["end"] as? String).flatMap(date),
              start < end, end.timeIntervalSince(start) <= 48 * 3_600,
              let duration = bounded(object["duration_s"], 1...(48 * 3_600)), Double(duration) <= end.timeIntervalSince(start) + 60,
              let distance = optional(object, "distance_m", 0...1_000_000), let kcal = optional(object, "active_kcal", 0...20_000),
              let heartRate = optional(object, "avg_hr_bpm", 20...250)
        else { return nil }
        return WorkoutSummary(kind: WorkoutKind(rawValue: type) ?? .other, start: start, end: end, durationSeconds: duration,
                              distanceMeters: distance, activeKilocalories: kcal, averageHeartRate: heartRate)
    }

    static func recap(_ object: [String: Any]) -> DailyRecap? {
        var sleepValue: SleepSummary?
        if let raw = object["sleep"] {
            guard let value = (raw as? [String: Any]).flatMap({ sleep($0, stages: false) }) else { return nil }
            sleepValue = value
        }
        var activityValue: ActivitySummary?
        if let raw = object["activity"] {
            guard let value = (raw as? [String: Any]).flatMap(activity) else { return nil }
            activityValue = value
        }
        var workouts: [WorkoutSummary] = []
        if let raw = object["workouts"] {
            guard let list = raw as? [[String: Any]], list.count <= maximumRecapWorkouts else { return nil }
            for item in list {
                guard let value = workout(item) else { return nil }
                workouts.append(value)
            }
        }
        var place: String?
        if let raw = object["place"] {
            guard let text = raw as? String, text.count <= maximumPlaceLength else { return nil }
            place = text
        }
        let recap = DailyRecap(sleep: sleepValue, activity: activityValue, workouts: workouts, place: place)
        return recap.isEmpty ? nil : recap
    }

    // MARK: Primitives

    /// `2026-12-03T00:00:00Z`: UTC, whole seconds. Readers also accept fractional seconds and offsets.
    public static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down)))
    }

    static func date(_ string: String) -> Date? {
        guard string.count <= 40 else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let value = formatter.date(from: string) { return value }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string)
    }

    static func minutes(_ interval: TimeInterval) -> Int { Int((interval / 60).rounded()) }

    static func integer(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        // JSONSerialization may hand back doubles; only whole numbers count.
        if let number = value as? Double, number.rounded() == number, abs(number) < 1e9 { return Int(number) }
        return nil
    }

    static func bounded(_ value: Any?, _ range: ClosedRange<Int>) -> Int? {
        guard let number = integer(value), range.contains(number) else { return nil }
        return number
    }

    /// `.some(nil)` when the key is absent, `.some(value)` when valid, `nil` when present but invalid.
    static func optional(_ object: [String: Any], _ key: String, _ range: ClosedRange<Int>) -> Int?? {
        guard let raw = object[key] else { return .some(nil) }
        guard let value = bounded(raw, range) else { return nil }
        return .some(value)
    }
}
