#if DEBUG
import HaloDomain
import SwiftUI

/// Sample snapshots for previews only; production code never fabricates data.
enum LifePreviewData {
    static let zone = "Asia/Singapore"
    static let day = LocalDay(year: 2026, month: 12, day: 3) ?? LocalDay(Date(timeIntervalSince1970: 0), in: .gmt)
    static var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }

    static func at(hour: Int, minute: Int, dayOffset: Int = 0) -> Date {
        day.start(in: timeZone, plusHours: hour + 24 * dayOffset).addingTimeInterval(Double(minute) * 60)
    }

    static func snapshot(_ payload: LifePayload) -> LifeSnapshot {
        LifeSnapshot(id: .day(payload.signal, day), createdAt: at(hour: 8, minute: 0), timeZoneID: zone, day: day, payload: payload)
    }

    static let sleep: LifeSnapshot = {
        let start = at(hour: -1, minute: 15)
        func seg(_ stage: SleepStage, _ from: Int, _ minutes: Int) -> SleepSegment {
            SleepSegment(stage: stage, start: start.addingTimeInterval(Double(from) * 60), end: start.addingTimeInterval(Double(from + minutes) * 60))
        }
        let segments = [seg(.core, 0, 50), seg(.deep, 50, 70), seg(.core, 120, 60), seg(.rem, 180, 30), seg(.awake, 210, 10),
                        seg(.core, 220, 90), seg(.rem, 310, 45), seg(.core, 355, 60), seg(.rem, 415, 35)]
        let summary = SleepSummary(start: start, end: start.addingTimeInterval(470 * 60), asleepMinutes: 450, inBedMinutes: 470,
                                   awakeMinutes: 20, deepMinutes: 70, remMinutes: 110, coreMinutes: 270, segments: segments)
        return snapshot(.sleep(summary))
    }()

    static let sleepTotalsOnly = snapshot(.sleep(SleepSummary(start: at(hour: -1, minute: 40), end: at(hour: 6, minute: 50), asleepMinutes: 430)))

    static let activity = snapshot(.activity(ActivitySummary(
        start: at(hour: 0, minute: 0), end: at(hour: 18, minute: 30), steps: 9_840, distanceMeters: 7_300, activeKilocalories: 780,
        exerciseMinutes: 42, standHours: 10, goals: ActivityGoals(activeKilocalories: 600, exerciseMinutes: 30, standHours: 12))))

    static let activitySparse = snapshot(.activity(ActivitySummary(start: at(hour: 0, minute: 0), end: at(hour: 12, minute: 0), steps: 3_120)))

    static let workout = snapshot(.workout(WorkoutSummary(
        kind: .running, start: at(hour: 6, minute: 30), end: at(hour: 7, minute: 18), durationSeconds: 2_760, distanceMeters: 8_200,
        activeKilocalories: 520, averageHeartRate: 152)))

    static let recap = snapshot(.recap(DailyRecap(
        sleep: SleepSummary(start: at(hour: -1, minute: 15), end: at(hour: 7, minute: 5), asleepMinutes: 450, deepMinutes: 70, remMinutes: 110, coreMinutes: 270),
        activity: ActivitySummary(start: at(hour: 0, minute: 0), end: at(hour: 22, minute: 0), steps: 11_200, distanceMeters: 8_900,
                                  activeKilocalories: 640, exerciseMinutes: 48, standHours: 12,
                                  goals: ActivityGoals(activeKilocalories: 600, exerciseMinutes: 30, standHours: 12)),
        workouts: [WorkoutSummary(kind: .running, start: at(hour: 6, minute: 30), end: at(hour: 7, minute: 18), durationSeconds: 2_760),
                   WorkoutSummary(kind: .yoga, start: at(hour: 19, minute: 0), end: at(hour: 19, minute: 45), durationSeconds: 2_600)],
        place: "Singapore"))) // l10n:exempt: preview sample data
}

#Preview("Sleep") {
    VStack { SleepCardView(snapshot: LifePreviewData.sleep); SleepCardView(snapshot: LifePreviewData.sleepTotalsOnly) }.padding()
}

#Preview("Activity") {
    VStack { ActivityCardView(snapshot: LifePreviewData.activity); ActivityCardView(snapshot: LifePreviewData.activitySparse) }.padding()
}

#Preview("Workout") {
    WorkoutCardView(snapshot: LifePreviewData.workout).padding()
}

#Preview("Daily Recap") {
    DailyRecapCardView(snapshot: LifePreviewData.recap).padding()
}

#Preview("Own, updated, large type") {
    VStack {
        LifeCardView(content: .snapshot(LifePreviewData.workout), isOwn: true, isSuperseded: true)
        LifeCardView(content: .newerVersion, isOwn: false)
    }
    .padding()
    .environment(\.dynamicTypeSize, .accessibility2)
}
#endif
