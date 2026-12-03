import Foundation

/// One raw sleep sample as a health store reports it (HealthKit `sleepAnalysis`), reduced to what normalising needs. `source`
/// is an opaque per-source key (the bundle identifier); it never leaves the device.
public struct SleepSample: Hashable, Sendable {
    public let stage: SleepStage
    public let start: Date
    public let end: Date
    public let source: String

    public init(stage: SleepStage, start: Date, end: Date, source: String) {
        self.stage = stage
        self.start = start
        self.end = end
        self.source = source
    }
}

/// Turns raw sleep samples into one night (LIFESHARE FR-S1…S4). Pure.
///
/// Several sources (an Apple Watch, the iPhone's bedtime, a third-party app) often record the same night; adding them would
/// count it twice. Halo takes **one** source per night: the one with stages, then the most time asleep. Within that source,
/// overlapping samples are flattened by precedence (awake > deep > REM > core > asleep > in bed), and the longest session
/// (samples less than two hours apart) is the night; naps and stray samples are left out. Nothing is estimated: a figure the
/// source didn't record stays `nil`.
public enum SleepNormalizer {
    /// Sessions split where nothing is recorded for longer than this.
    public static let sessionGap: TimeInterval = 2 * 3_600

    /// Where to look for the night that ended on the morning of `day`: from 18:00 the evening before to 18:00 that day.
    public static func window(endingOn day: LocalDay, in zone: TimeZone) -> DateInterval {
        DateInterval(start: day.start(in: zone, plusHours: -6), end: day.start(in: zone, plusHours: 18))
    }

    public static func summarize(_ samples: [SleepSample], in window: DateInterval) -> SleepSummary? {
        let clipped = samples.compactMap { sample -> SleepSample? in
            let start = max(sample.start, window.start), end = min(sample.end, window.end)
            return end > start ? SleepSample(stage: sample.stage, start: start, end: end, source: sample.source) : nil
        }
        let bySource = Dictionary(grouping: clipped, by: \.source)
        let ranked = bySource.map { source, samples -> (source: String, staged: Bool, asleep: TimeInterval) in
            let segments = flatten(samples)
            return (source, samples.contains { [.deep, .rem, .core].contains($0.stage) },
                    segments.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.duration })
        }
        // Ties fall to the source key, so the same samples always give the same night.
        guard let best = ranked.filter({ $0.asleep > 0 }).max(by: { ($0.staged ? 1 : 0, $0.asleep, $1.source) < ($1.staged ? 1 : 0, $1.asleep, $0.source) }),
              let chosen = bySource[best.source]
        else { return nil }

        let sessions = split(flatten(chosen))
        guard let night = sessions.max(by: { asleep($0) < asleep($1) }), let first = night.first, let last = night.last else { return nil }
        let asleepSeconds = asleep(night)
        guard asleepSeconds >= 60 else { return nil }
        let recordedStages = Set(chosen.map(\.stage))
        let staged = best.staged
        func total(_ stage: SleepStage) -> Int { minutes(night.filter { $0.stage == stage }.reduce(0) { $0 + $1.duration }) }
        let unspecified = total(.asleep)
        return SleepSummary(
            start: first.start, end: last.end,
            asleepMinutes: minutes(asleepSeconds),
            inBedMinutes: recordedStages.contains(.inBed) ? minutes(night.reduce(0) { $0 + $1.duration }) : nil,
            awakeMinutes: recordedStages.contains(.awake) ? total(.awake) : nil,
            deepMinutes: staged ? total(.deep) : nil,
            remMinutes: staged ? total(.rem) : nil,
            coreMinutes: staged ? total(.core) : nil,
            unspecifiedMinutes: unspecified > 0 ? unspecified : nil,
            segments: night.count <= LifeShareCodec.maximumStageSegments ? night : [])
    }

    static func precedence(_ stage: SleepStage) -> Int {
        switch stage {
        case .awake: 6
        case .deep: 5
        case .rem: 4
        case .core: 3
        case .asleep: 2
        case .inBed: 1
        }
    }

    /// Non-overlapping segments in time order; at every instant the covering sample of highest precedence wins, and touching
    /// segments of the same stage are joined.
    static func flatten(_ samples: [SleepSample]) -> [SleepSegment] {
        let edges = Array(Set(samples.flatMap { [$0.start, $0.end] })).sorted()
        guard edges.count >= 2 else { return [] }
        var result: [SleepSegment] = []
        for index in 0..<(edges.count - 1) {
            let start = edges[index], end = edges[index + 1]
            let covering = samples.filter { $0.start <= start && $0.end >= end }
            guard let stage = covering.map(\.stage).max(by: { precedence($0) < precedence($1) }) else { continue }
            if let previous = result.last, previous.stage == stage, previous.end == start {
                result[result.count - 1] = SleepSegment(stage: stage, start: previous.start, end: end)
            } else {
                result.append(SleepSegment(stage: stage, start: start, end: end))
            }
        }
        return result
    }

    static func split(_ segments: [SleepSegment]) -> [[SleepSegment]] {
        var sessions: [[SleepSegment]] = []
        for segment in segments {
            if let last = sessions.last?.last, segment.start.timeIntervalSince(last.end) <= sessionGap {
                sessions[sessions.count - 1].append(segment)
            } else {
                sessions.append([segment])
            }
        }
        // A session's leading and trailing "awake" is not part of the night.
        return sessions.map { session in
            var trimmed = session[...]
            while let head = trimmed.first, head.stage == .awake { trimmed = trimmed.dropFirst() }
            while let tail = trimmed.last, tail.stage == .awake || tail.stage == .inBed { trimmed = trimmed.dropLast() }
            return Array(trimmed)
        }.filter { !$0.isEmpty }
    }

    static func asleep(_ session: [SleepSegment]) -> TimeInterval { session.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.duration } }

    static func minutes(_ seconds: TimeInterval) -> Int { Int((seconds / 60).rounded()) }
}

/// Raw daily figures (HealthKit statistics, already merged across sources by the store) rounded into an `ActivitySummary`.
/// A figure outside a plausible range is dropped, not clamped: Halo never shows a number it had to invent.
public enum ActivityNormalizer {
    public static func summary(start: Date, end: Date, steps: Double?, distanceMeters: Double?, activeKilocalories: Double?,
                               exerciseMinutes: Double?, standHours: Double?,
                               moveGoal: Double? = nil, exerciseGoal: Double? = nil, standGoal: Double? = nil) -> ActivitySummary? {
        let summary = ActivitySummary(
            start: start, end: end,
            steps: rounded(steps, 0...300_000), distanceMeters: rounded(distanceMeters, 0...500_000),
            activeKilocalories: rounded(activeKilocalories, 0...20_000), exerciseMinutes: rounded(exerciseMinutes, 0...1_440),
            standHours: rounded(standHours, 0...24),
            goals: ActivityGoals(activeKilocalories: rounded(moveGoal, 1...20_000), exerciseMinutes: rounded(exerciseGoal, 1...1_440),
                                 standHours: rounded(standGoal, 1...24)))
        return summary.isEmpty ? nil : summary
    }

    static func rounded(_ value: Double?, _ range: ClosedRange<Int>) -> Int? {
        guard let value, value.isFinite else { return nil }
        let whole = Int(value.rounded())
        return range.contains(whole) ? whole : nil
    }
}

/// A finished workout from the store, rounded and checked.
public enum WorkoutNormalizer {
    public static func summary(kind: WorkoutKind, start: Date, end: Date, duration: TimeInterval, distanceMeters: Double?,
                               activeKilocalories: Double?, averageHeartRate: Double?) -> WorkoutSummary? {
        let span = end.timeIntervalSince(start)
        guard span > 0, span <= 48 * 3_600 else { return nil }
        // A store's duration excludes pauses; never more than the span it happened in.
        let seconds = Int(min(duration > 0 ? duration : span, span).rounded())
        guard seconds >= 1 else { return nil }
        return WorkoutSummary(
            kind: kind, start: start, end: end, durationSeconds: seconds,
            distanceMeters: ActivityNormalizer.rounded(distanceMeters, 0...1_000_000).flatMap { $0 > 0 ? $0 : nil },
            activeKilocalories: ActivityNormalizer.rounded(activeKilocalories, 0...20_000),
            averageHeartRate: ActivityNormalizer.rounded(averageHeartRate, 20...250))
    }
}
