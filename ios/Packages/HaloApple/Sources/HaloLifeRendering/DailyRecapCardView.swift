import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A day in one card: sleep, activity and workouts.
public struct DailyRecapCardView: View {
    private let snapshot: LifeSnapshot
    @State private var isExpanded = false
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var viewerTimeZone
    @ScaledMetric(relativeTo: .body) private var miniRingDiameter: CGFloat = 52

    private static let maximumWorkoutRows = 8

    public init(snapshot: LifeSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        if case .recap(let recap) = snapshot.payload {
            let style = LifeSignalStyle(.recap)
            LifeCardFrame(
                iconName: style.iconName, accent: style.accent, title: style.title,
                subtitle: LifeCardFormat.headerSubtitle(snapshot, locale: locale),
                showsTheirTime: LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone),
                spokenSummary: spoken(recap, title: style.title), isExpanded: $isExpanded
            ) {
                summary(recap)
            } details: {
                details(recap)
            }
        }
    }

    private func summary(_ recap: DailyRecap) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            if let place = recap.place {
                Label {
                    Text(place).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                } icon: {
                    Image(systemName: "mappin").font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                }
            }
            section(LifeSignalStyle(.sleep)) { sleepSummary(recap.sleep) }
            section(LifeSignalStyle(.activity)) { activitySummary(recap.activity) }
            if !recap.workouts.isEmpty {
                section(LifeSignalStyle(.workout)) { workoutRows(recap.workouts) }
            }
        }
    }

    private func section<Content: View>(_ style: LifeSignalStyle, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Label {
                Text(style.title).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
            } icon: {
                Image(systemName: style.iconName).font(HaloTypography.caption).foregroundStyle(style.accent)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sleepSummary(_ sleep: SleepSummary?) -> some View {
        if let sleep {
            VStack(alignment: .leading, spacing: 0) {
                Text(LifeCardFormat.durationText(minutes: sleep.asleepMinutes, locale: locale))
                    .font(HaloTypography.title)
                    .foregroundStyle(HaloColor.textPrimary)
                Text(LifeCardFormat.timeRangeText(start: sleep.start, end: sleep.end, timeZone: snapshot.timeZone, locale: locale))
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        } else {
            Text("No sleep recorded", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private func headlineTiles(_ activity: ActivitySummary) -> [LifeCardFormat.ActivityTile] {
        LifeCardFormat.activityTiles(activity, locale: locale).filter { [.steps, .distance, .energy].contains($0.metric) }
    }

    @ViewBuilder
    private func activitySummary(_ activity: ActivitySummary?) -> some View {
        if let activity {
            let rings = activity.lifeRings
            let tiles = headlineTiles(activity)
            HStack(alignment: .center, spacing: HaloSpacing.m) {
                if !rings.isEmpty {
                    LifeRingsView(rings: rings, diameter: miniRingDiameter, lineWidth: miniRingDiameter / 9).equatable()
                }
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    ForEach(tiles) { tile in
                        Text("\(Text(tile.metric.label).foregroundStyle(HaloColor.textSecondary)) \(Text(tile.text).foregroundStyle(HaloColor.textPrimary).fontWeight(.semibold))")
                            .font(HaloTypography.meta)
                    }
                    if tiles.isEmpty {
                        Text("No activity recorded", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }
        } else {
            Text("No activity recorded", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private func workoutRows(_ workouts: [WorkoutSummary]) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            ForEach(Array(workouts.prefix(Self.maximumWorkoutRows).enumerated()), id: \.offset) { _, workout in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: HaloSpacing.s) {
                        Image(systemName: LifeWorkoutStyle.symbolName(for: workout.kind))
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.attention)
                        Text(LifeWorkoutStyle.name(for: workout.kind))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textPrimary)
                        Spacer(minLength: HaloSpacing.xs)
                        Text(LifeCardFormat.durationText(seconds: workout.durationSeconds, locale: locale))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                    if isExpanded {
                        Text(LifeCardFormat.timeRangeText(start: workout.start, end: workout.end, timeZone: snapshot.timeZone, locale: locale))
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }
        }
    }

    private func details(_ recap: DailyRecap) -> some View {
        LifeDetailsBlock {
            if let sleep = recap.sleep {
                let chips = LifeCardFormat.sleepChips(sleep)
                if !chips.isEmpty { LifeSleepChips(chips: chips) }
            }
            if let activity = recap.activity {
                let extra = LifeCardFormat.activityTiles(activity, locale: locale).filter { [.exercise, .stand].contains($0.metric) }
                if !extra.isEmpty { LifeActivityTiles(tiles: extra) }
            }
        }
    }

    private func spoken(_ recap: DailyRecap, title: String) -> String {
        var parts = ["\(title), \(LifeCardFormat.headerSubtitle(snapshot, locale: locale))"]
        if let place = recap.place { parts.append(place) }
        if let sleep = recap.sleep {
            parts.append(String(localized: "Sleep \(LifeCardFormat.durationText(minutes: sleep.asleepMinutes, locale: locale)), from \(LifeCardFormat.timeText(sleep.start, timeZone: snapshot.timeZone, locale: locale)) to \(LifeCardFormat.timeText(sleep.end, timeZone: snapshot.timeZone, locale: locale))", bundle: .module))
        } else {
            parts.append(String(localized: "No sleep recorded", bundle: .module))
        }
        if let activity = recap.activity {
            for tile in LifeCardFormat.activityTiles(activity, locale: locale) { parts.append("\(tile.metric.label) \(tile.text)") }
        } else {
            parts.append(String(localized: "No activity recorded", bundle: .module))
        }
        for workout in recap.workouts.prefix(Self.maximumWorkoutRows) {
            parts.append("\(LifeWorkoutStyle.name(for: workout.kind)) \(LifeCardFormat.durationText(seconds: workout.durationSeconds, locale: locale))")
        }
        if LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone) {
            parts.append(String(localized: "Their time", bundle: .module))
        }
        if isExpanded {
            if let sleep = recap.sleep {
                for chip in LifeCardFormat.sleepChips(sleep) {
                    let value = chip.minutes.map { LifeCardFormat.durationText(minutes: $0, locale: locale) } ?? String(localized: "Not recorded", bundle: .module)
                    parts.append("\(chip.stage.lifeName) \(value)")
                }
            }
            if let activity = recap.activity {
                for tile in LifeCardFormat.activityTiles(activity, locale: locale).filter({ [.exercise, .stand].contains($0.metric) }) {
                    parts.append("\(tile.metric.label) \(tile.text)")
                }
            }
        }
        return parts.joined(separator: ". ")
    }
}
