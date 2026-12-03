import Foundation

/// A night's sleep score, 0…100 (D164). HealthKit gives apps no access to Apple's Sleep Score, so a score is either
/// **calculated by Halo** from what Health recorded — with its three parts, so anyone can see why — or **typed from Apple
/// Health** by the person in the preview. Cards and the body always say which.
public struct SleepScore: Hashable, Sendable {
    public enum Source: String, Sendable {
        case halo
        case appleHealth = "apple_health"
    }

    public static let range = 0...100
    public static let durationRange = 0...50
    public static let bedtimeRange = 0...30
    public static let interruptionsRange = 0...20

    public let value: Int
    public let source: Source
    /// Halo's parts; all three for `.halo` (adding up to `value`), none for `.appleHealth`.
    public let durationPoints: Int?
    public let bedtimePoints: Int?
    public let interruptionPoints: Int?

    /// Halo's score from its three parts; nil if a part is out of range.
    public init?(durationPoints: Int, bedtimePoints: Int, interruptionPoints: Int) {
        guard Self.durationRange.contains(durationPoints), Self.bedtimeRange.contains(bedtimePoints),
              Self.interruptionsRange.contains(interruptionPoints) else { return nil }
        value = durationPoints + bedtimePoints + interruptionPoints
        source = .halo
        self.durationPoints = durationPoints
        self.bedtimePoints = bedtimePoints
        self.interruptionPoints = interruptionPoints
    }

    /// A score the person copied from Apple Health; nil outside 0…100.
    public init?(appleHealth value: Int) {
        guard Self.range.contains(value) else { return nil }
        self.value = value
        source = .appleHealth
        durationPoints = nil
        bedtimePoints = nil
        interruptionPoints = nil
    }
}

/// Halo's sleep score, using the weighting Apple publishes for its own Sleep Score — duration 50, bedtime 30, interruptions
/// 20 — over figures Health recorded. It is Halo's calculation, not Apple's number, and is labelled so. Nothing is estimated:
/// without recorded awake periods, or without at least `minimumEarlierNights` earlier bedtimes, there is no score.
public enum SleepScoreCalculator {
    /// Earlier nights looked at for the usual bedtime.
    public static let historyNights = 14
    /// Fewer earlier nights than this and "usual bedtime" means nothing: no score.
    public static let minimumEarlierNights = 3
    /// Sleep time that earns the full duration part (the low end of the 7–9 hours recommended for adults).
    public static let fullDurationMinutes = 420
    /// Bedtime within this of the usual one earns the full part; at `bedtimeZeroMinutes` or more, none.
    public static let bedtimeFullMinutes = 30
    public static let bedtimeZeroMinutes = 150
    /// Awake runs shorter than this aren't counted as waking up; this many wake-ups and awake minutes are free.
    public static let wakeUpMinimumMinutes = 2
    public static let freeWakeUps = 2
    public static let freeAwakeMinutes = 10

    /// - Parameters:
    ///   - night: the night with its full stage timeline (before any leave-out).
    ///   - earlierBedtimes: when earlier nights began, most recent first or in any order.
    public static func score(night: SleepSummary, earlierBedtimes: [Date], timeZone: TimeZone) -> SleepScore? {
        guard let bedtime = bedtimePoints(night.start, earlier: earlierBedtimes, timeZone: timeZone),
              let interruptions = interruptionPoints(night)
        else { return nil }
        return SleepScore(durationPoints: durationPoints(asleepMinutes: night.asleepMinutes),
                          bedtimePoints: bedtime, interruptionPoints: interruptions)
    }

    /// 50 at seven hours asleep or more, proportionally less below.
    static func durationPoints(asleepMinutes: Int) -> Int {
        let full = SleepScore.durationRange.upperBound
        guard asleepMinutes < fullDurationMinutes else { return full }
        return max(0, Int((Double(full) * Double(asleepMinutes) / Double(fullDurationMinutes)).rounded()))
    }

    /// 30 when bedtime is within half an hour of the usual (the circular mean of earlier bedtimes), falling to 0 at 2.5 hours.
    static func bedtimePoints(_ bedtime: Date, earlier: [Date], timeZone: TimeZone) -> Int? {
        guard earlier.count >= minimumEarlierNights, let usual = circularMeanMinute(earlier, timeZone: timeZone) else { return nil }
        let distance = circularDistance(minuteOfDay(bedtime, timeZone: timeZone), usual)
        let full = SleepScore.bedtimeRange.upperBound
        if distance <= Double(bedtimeFullMinutes) { return full }
        if distance >= Double(bedtimeZeroMinutes) { return 0 }
        let fraction = (Double(bedtimeZeroMinutes) - distance) / Double(bedtimeZeroMinutes - bedtimeFullMinutes)
        return Int((Double(full) * fraction).rounded())
    }

    /// 20, less two per wake-up beyond the second and one per five awake minutes beyond the first ten, counting only awake
    /// time between falling asleep and the final wake. Nil when the source doesn't record awake periods.
    static func interruptionPoints(_ night: SleepSummary) -> Int? {
        guard night.awakeMinutes != nil, !night.segments.isEmpty,
              let firstSleep = night.segments.firstIndex(where: { $0.stage.isAsleep }),
              let lastSleep = night.segments.lastIndex(where: { $0.stage.isAsleep })
        else { return nil }
        var wakeUps = 0, awakeSeconds: TimeInterval = 0, run: TimeInterval = 0
        for segment in night.segments[firstSleep...lastSleep] {
            if segment.stage == .awake {
                run += segment.duration
            } else if run > 0 {
                awakeSeconds += run
                if run >= Double(wakeUpMinimumMinutes * 60) { wakeUps += 1 }
                run = 0
            }
        }
        let awakeMinutes = Int((awakeSeconds / 60).rounded())
        let penalty = 2 * max(0, wakeUps - freeWakeUps) + max(0, awakeMinutes - freeAwakeMinutes) / 5
        return max(0, SleepScore.interruptionsRange.upperBound - penalty)
    }

    static func minuteOfDay(_ date: Date, timeZone: TimeZone) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// The average clock time on a 24-hour circle, so 23:30 and 00:30 average to midnight, not noon.
    static func circularMeanMinute(_ dates: [Date], timeZone: TimeZone) -> Double? {
        let angles = dates.map { minuteOfDay($0, timeZone: timeZone) / 1_440 * 2 * Double.pi }
        let x = angles.reduce(0) { $0 + cos($1) }, y = angles.reduce(0) { $0 + sin($1) }
        guard x * x + y * y > 1e-9 else { return nil }  // bedtimes spread evenly round the clock: no usual time
        let angle = atan2(y, x)
        return (angle < 0 ? angle + 2 * Double.pi : angle) / (2 * Double.pi) * 1_440
    }

    static func circularDistance(_ a: Double, _ b: Double) -> Double {
        let difference = abs(a - b).truncatingRemainder(dividingBy: 1_440)
        return min(difference, 1_440 - difference)
    }
}
