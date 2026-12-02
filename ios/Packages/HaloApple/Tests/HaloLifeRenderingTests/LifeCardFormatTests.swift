import Foundation
import HaloDomain
import Testing
#if canImport(UIKit)
import UIKit
#endif
@testable import HaloLifeRendering

@Suite("LifeCardFormat")
struct LifeCardFormatTests {
    private let us = Locale(identifier: "en_US")
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func segment(_ stage: SleepStage, _ fromMinute: Double, _ minutes: Double) -> SleepSegment {
        SleepSegment(stage: stage, start: start.addingTimeInterval(fromMinute * 60), end: start.addingTimeInterval((fromMinute + minutes) * 60))
    }

    @Test("ring laps clamp at 0, half, one, 1.7 and 3")
    func ringLaps() {
        #expect(LifeCardFormat.ringLaps(0) == .init(first: 0, second: 0))
        #expect(LifeCardFormat.ringLaps(0.5) == .init(first: 0.5, second: 0))
        #expect(LifeCardFormat.ringLaps(1) == .init(first: 1, second: 0))
        let overshoot = LifeCardFormat.ringLaps(1.7)
        #expect(overshoot.first == 1)
        #expect(abs(overshoot.second - 0.7) < 1e-9)
        #expect(LifeCardFormat.ringLaps(3) == .init(first: 1, second: 1))
        #expect(LifeCardFormat.ringLaps(-2) == .init(first: 0, second: 0))
        #expect(LifeCardFormat.ringLaps(.nan) == .init(first: 0, second: 0))
    }

    @Test("stage bars are fractions of the night, clamped, and on their stage row")
    func stageBars() {
        let end = start.addingTimeInterval(480 * 60)
        let bars = LifeCardFormat.stageBars(
            segments: [segment(.core, 0, 120), segment(.deep, 120, 60), segment(.awake, 450, 60), segment(.rem, -30, 20), segment(.rem, 200, 0)],
            start: start, end: end)
        #expect(bars.count == 3)
        #expect(bars[0] == .init(stage: .core, row: 2, from: 0, to: 0.25))
        #expect(bars[1] == .init(stage: .deep, row: 3, from: 0.25, to: 0.375))
        #expect(bars[2].stage == .awake && bars[2].row == 0)
        #expect(abs(bars[2].from - 0.9375) < 1e-9 && bars[2].to == 1)
        #expect(LifeCardFormat.stageBars(segments: [segment(.core, 0, 10)], start: start, end: start).isEmpty)
    }

    @Test("rows: awake, REM, core, deep, then a neutral row only when needed")
    func rows() {
        #expect([SleepStage.awake, .rem, .core, .deep].map(LifeCardFormat.stageRow) == [0, 1, 2, 3])
        #expect(LifeCardFormat.stageRow(.asleep) == 4 && LifeCardFormat.stageRow(.inBed) == 4)
        let staged = LifeCardFormat.stageBars(segments: [segment(.core, 0, 10)], start: start, end: start.addingTimeInterval(600))
        let unstaged = LifeCardFormat.stageBars(segments: [segment(.asleep, 0, 10)], start: start, end: start.addingTimeInterval(600))
        #expect(LifeCardFormat.stageRowCount(for: staged) == 4)
        #expect(LifeCardFormat.stageRowCount(for: unstaged) == 5)
    }

    @Test("a nil figure has no tile; recorded zeros stay")
    func tiles() {
        let sparse = ActivitySummary(start: start, end: start, steps: 0, exerciseMinutes: 30)
        let tiles = LifeCardFormat.activityTiles(sparse, locale: us)
        #expect(tiles.map(\.metric) == [.steps, .exercise])
        #expect(tiles[0].text == "0")
        #expect(LifeCardFormat.activityTiles(ActivitySummary(start: start, end: start), locale: us).isEmpty)
        let full = ActivitySummary(start: start, end: start, steps: 1, distanceMeters: 1, activeKilocalories: 1, exerciseMinutes: 1, standHours: 1)
        #expect(LifeCardFormat.activityTiles(full, locale: us).map(\.metric) == LifeCardFormat.ActivityMetric.allCases)
    }

    @Test("sleep chips: all three stages when any is recorded, none when no stages")
    func chips() {
        let staged = SleepSummary(start: start, end: start, asleepMinutes: 400, awakeMinutes: 20, deepMinutes: 60)
        #expect(LifeCardFormat.sleepChips(staged) == [.init(stage: .deep, minutes: 60), .init(stage: .rem, minutes: nil),
                                                      .init(stage: .core, minutes: nil), .init(stage: .awake, minutes: 20)])
        let totals = SleepSummary(start: start, end: start, asleepMinutes: 400)
        #expect(LifeCardFormat.sleepChips(totals).isEmpty)
        #expect(LifeCardFormat.missingSleepFigures(totals) == [.timeInBed, .timeAwake])
        #expect(LifeCardFormat.missingSleepFigures(staged) == [.timeInBed])
    }

    @Test("duration text")
    func durations() {
        let text = LifeCardFormat.durationText(minutes: 470, locale: us)
        #expect(text.contains("7") && text.contains("50"))
        #expect(LifeCardFormat.durationText(minutes: 45, locale: us).contains("45"))
        #expect(!LifeCardFormat.durationText(seconds: -5, locale: us).isEmpty)
    }

    @Test("percentages need a total")
    func percent() {
        #expect(LifeCardFormat.percentText(minutes: 90, of: 360, locale: us) == "25%")
        #expect(LifeCardFormat.percentText(minutes: 10, of: 0, locale: us) == nil)
    }

    @Test("distance follows the viewer's locale")
    func distance() {
        #expect(LifeCardFormat.distanceText(meters: 5_000, locale: Locale(identifier: "de_DE")).contains("km"))
        #expect(LifeCardFormat.distanceText(meters: 5_000, locale: us).contains("mi"))
        #expect(LifeCardFormat.energyText(kilocalories: 620, locale: us).contains("620"))
    }

    @Test("times are shown in the sender's zone and the viewer's clock style")
    func times() throws {
        let singapore = try #require(TimeZone(identifier: "Asia/Singapore"))
        let date = Date(timeIntervalSince1970: 1_796_253_300) // 2026-12-02T23:15:00Z -> 07:15 in Singapore
        // 24-hour locales differ on the leading zero ("7:15" in en_GB on iOS 26, "07:15" in de_DE); the hour must be the sender's.
        let time = LifeCardFormat.timeText(date, timeZone: singapore, locale: Locale(identifier: "en_GB"))
        #expect(time.hasSuffix("7:15") && !time.contains("PM") && !time.contains("AM"))
        let range = LifeCardFormat.timeRangeText(start: date, end: date.addingTimeInterval(3_600), timeZone: singapore, locale: Locale(identifier: "en_GB"))
        #expect(range.hasPrefix(time) && range.hasSuffix("8:15"))
        #expect(LifeCardFormat.timeText(date, timeZone: singapore, locale: Locale(identifier: "en_US")).contains("AM"))
    }

    @Test("their time hint shows only when the offsets differ")
    func theirTime() throws {
        let day = try #require(LocalDay(year: 2026, month: 12, day: 3))
        func snapshot(_ zone: String) -> LifeSnapshot {
            LifeSnapshot(id: .day(.activity, day), createdAt: start, timeZoneID: zone, day: day,
                         payload: .activity(ActivitySummary(start: start, end: start, steps: 1)))
        }
        let utc = try #require(TimeZone(identifier: "UTC"))
        #expect(LifeCardFormat.isTheirTimeDifferent(snapshot("Asia/Singapore"), viewer: utc))
        #expect(!LifeCardFormat.isTheirTimeDifferent(snapshot("UTC"), viewer: utc))
    }

    @Test("every workout kind has a name and a real SF Symbol")
    func workoutStyle() {
        for kind in WorkoutKind.allCases {
            #expect(!LifeWorkoutStyle.name(for: kind).isEmpty)
            #if canImport(UIKit)
            #expect(UIImage(systemName: LifeWorkoutStyle.symbolName(for: kind)) != nil, "\(kind)")
            #endif
        }
        #if canImport(UIKit)
        for name in ["bed.double.fill", "flame.fill", "calendar", "shoeprints.fill", "figure.stand", "chart.bar.xaxis", "arrow.down.app", "globe", "mappin"] {
            #expect(UIImage(systemName: name) != nil, "\(name)")
        }
        #endif
    }
}
