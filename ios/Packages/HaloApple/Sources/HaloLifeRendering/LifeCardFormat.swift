import Foundation
import HaloDomain

/// Pure formatting and geometry helpers for the LifeShare cards. No SwiftUI, so they are unit-testable.
enum LifeCardFormat {
    // MARK: Rings

    /// How much of a ring to draw: the first lap and the overlay lap, both 0...1. The visual stops at two laps.
    struct RingLaps: Equatable {
        let first: Double
        let second: Double
    }

    static func ringLaps(_ progress: Double) -> RingLaps {
        guard !progress.isNaN, progress > 0 else { return RingLaps(first: 0, second: 0) }
        let capped = min(progress, 2)
        return RingLaps(first: min(capped, 1), second: max(0, capped - 1))
    }

    // MARK: Sleep stage timeline

    /// One stretch of one stage, positioned as fractions (0...1) of the night and on a row of the timeline.
    struct StageBar: Equatable {
        let stage: SleepStage
        let row: Int
        let from: Double
        let to: Double
    }

    /// Top to bottom: awake, REM, core, deep; asleep-without-stage and in-bed share a fifth, neutral row.
    static func stageRow(_ stage: SleepStage) -> Int {
        switch stage {
        case .awake: 0
        case .rem: 1
        case .core: 2
        case .deep: 3
        case .asleep, .inBed: 4
        }
    }

    static func stageRowCount(for bars: [StageBar]) -> Int { bars.contains { $0.row == 4 } ? 5 : 4 }

    /// The segments as bars clamped to the night; segments outside it, empty, or reversed are dropped.
    static func stageBars(segments: [SleepSegment], start: Date, end: Date) -> [StageBar] {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return [] }
        return segments.compactMap { segment in
            let lower = max(segment.start, start), upper = min(segment.end, end)
            guard upper > lower else { return nil }
            return StageBar(stage: segment.stage, row: stageRow(segment.stage),
                            from: lower.timeIntervalSince(start) / total, to: upper.timeIntervalSince(start) / total)
        }
    }

    // MARK: Sleep figures

    /// A breakdown chip: a stage and its minutes, `nil` when the source didn't record it.
    struct SleepChip: Equatable {
        let stage: SleepStage
        let minutes: Int?
    }

    /// Deep, REM and Core (all three when any stage was recorded, even unrecorded ones), then Awake and unstaged sleep when recorded.
    static func sleepChips(_ sleep: SleepSummary) -> [SleepChip] {
        var chips: [SleepChip] = []
        if sleep.hasStages {
            chips += [SleepChip(stage: .deep, minutes: sleep.deepMinutes), SleepChip(stage: .rem, minutes: sleep.remMinutes),
                      SleepChip(stage: .core, minutes: sleep.coreMinutes)]
        }
        if let awake = sleep.awakeMinutes { chips.append(SleepChip(stage: .awake, minutes: awake)) }
        if sleep.hasStages, let unspecified = sleep.unspecifiedMinutes { chips.append(SleepChip(stage: .asleep, minutes: unspecified)) }
        return chips
    }

    enum SleepFigure: Equatable { case timeInBed, timeAwake }

    /// Figures a sleep card can't show because they weren't recorded.
    static func missingSleepFigures(_ sleep: SleepSummary) -> [SleepFigure] {
        var missing: [SleepFigure] = []
        if sleep.inBedMinutes == nil { missing.append(.timeInBed) }
        if sleep.awakeMinutes == nil { missing.append(.timeAwake) }
        return missing
    }

    /// `minutes` as a share of `total`, `nil` when there is no total to compare to.
    static func fraction(minutes: Int, of total: Int) -> Double? {
        total > 0 ? Double(minutes) / Double(total) : nil
    }

    static func percentText(minutes: Int, of total: Int, locale: Locale = .current) -> String? {
        fraction(minutes: minutes, of: total).map { $0.formatted(.percent.precision(.fractionLength(0)).locale(locale)) }
    }

    // MARK: Activity

    enum ActivityMetric: CaseIterable, Equatable {
        case steps, distance, energy, exercise, stand
    }

    struct ActivityTile: Equatable, Identifiable {
        let metric: ActivityMetric
        let text: String
        var id: ActivityMetric { metric }
    }

    /// One tile per recorded figure, in a fixed order; a `nil` figure has no tile.
    static func activityTiles(_ activity: ActivitySummary, locale: Locale = .current) -> [ActivityTile] {
        var tiles: [ActivityTile] = []
        if let steps = activity.steps {
            tiles.append(ActivityTile(metric: .steps, text: steps.formatted(.number.locale(locale))))
        }
        if let meters = activity.distanceMeters {
            tiles.append(ActivityTile(metric: .distance, text: distanceText(meters: meters, locale: locale)))
        }
        if let kcal = activity.activeKilocalories {
            tiles.append(ActivityTile(metric: .energy, text: energyText(kilocalories: kcal, locale: locale)))
        }
        if let minutes = activity.exerciseMinutes {
            tiles.append(ActivityTile(metric: .exercise, text: durationText(minutes: minutes, locale: locale)))
        }
        if let hours = activity.standHours {
            tiles.append(ActivityTile(metric: .stand, text: durationText(seconds: hours * 3600, locale: locale)))
        }
        return tiles
    }

    // MARK: Numbers and durations

    static func durationText(seconds: Int, locale: Locale = .current) -> String {
        let value = max(0, seconds)
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = value < 60 ? [.minutes, .seconds] : [.hours, .minutes]
        return Duration.seconds(value).formatted(.units(allowed: allowed, width: .narrow).locale(locale))
    }

    static func durationText(minutes: Int, locale: Locale = .current) -> String {
        durationText(seconds: minutes * 60, locale: locale)
    }

    /// Distance in the viewer's road unit (km or mi).
    static func distanceText(meters: Int, locale: Locale = .current) -> String {
        Measurement(value: Double(meters), unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0...1))).locale(locale))
    }

    /// Energy in kilocalories, formatted for the viewer's locale.
    static func energyText(kilocalories: Int, locale: Locale = .current) -> String {
        Measurement(value: Double(kilocalories), unit: UnitEnergy.kilocalories)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale))
    }

    // MARK: Dates and times (always in the sender's zone)

    static func timeText(_ date: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))
    }

    /// "23:15 – 07:05", in the viewer's 12 or 24 hour preference.
    static func timeRangeText(start: Date, end: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
        timeText(start, timeZone: timeZone, locale: locale) + " \u{2013} " + timeText(end, timeZone: timeZone, locale: locale)
    }

    static func dayText(_ day: LocalDay, timeZone: TimeZone, locale: Locale = .current) -> String {
        let noon = day.start(in: timeZone, plusHours: 12)
        return noon.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }

    /// Weekday, day and month, plus the time for a workout.
    static func headerSubtitle(_ snapshot: LifeSnapshot, locale: Locale = .current) -> String {
        let zone = snapshot.timeZone
        if case .workout(let workout) = snapshot.payload {
            return workout.start.formatted(Date.FormatStyle(locale: locale, timeZone: zone)
                .weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        }
        return dayText(snapshot.day, timeZone: zone, locale: locale)
    }

    /// The moment the snapshot is about, for comparing the sender's UTC offset with the viewer's.
    static func anchorDate(_ snapshot: LifeSnapshot) -> Date {
        switch snapshot.payload {
        case .workout(let workout): workout.start
        case .sleep(let sleep): sleep.end
        case .activity(let activity): activity.end
        case .recap: snapshot.createdAt
        }
    }

    /// Whether the sender's UTC offset at that moment differs from the viewer's.
    static func isTheirTimeDifferent(_ snapshot: LifeSnapshot, viewer: TimeZone = .current) -> Bool {
        let date = anchorDate(snapshot)
        return snapshot.timeZone.secondsFromGMT(for: date) != viewer.secondsFromGMT(for: date)
    }

    /// Items joined as the viewer's language does ("a, b, and c").
    static func list(_ items: [String], locale: Locale = .current) -> String {
        items.formatted(.list(type: .and, width: .standard).locale(locale))
    }
}
