import HaloDesignSystem
import HaloDomain
import SwiftUI

/// One finished workout: type, duration, time span and the recorded figures.
public struct WorkoutCardView: View {
    private let snapshot: LifeSnapshot
    @State private var isExpanded = false
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var viewerTimeZone
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(snapshot: LifeSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        if case .workout(let workout) = snapshot.payload {
            let style = LifeSignalStyle(.workout)
            let title = LifeWorkoutStyle.name(for: workout.kind)
            LifeCardFrame(
                iconName: LifeWorkoutStyle.symbolName(for: workout.kind), accent: style.accent, title: title,
                subtitle: LifeCardFormat.headerSubtitle(snapshot, locale: locale),
                showsTheirTime: LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone),
                spokenSummary: spoken(workout, title: title), isExpanded: $isExpanded
            ) {
                summary(workout)
            } details: {
                details(workout)
            }
        }
    }

    private struct Figure: Identifiable {
        let id: String
        let symbol: String
        let label: String
        let value: String
        let tint: Color
    }

    private func figures(_ workout: WorkoutSummary) -> [Figure] {
        var result: [Figure] = []
        if workout.kind.hasDistance, let meters = workout.distanceMeters {
            result.append(Figure(id: "distance", symbol: "location.fill", label: String(localized: "Distance", bundle: .module),
                                 value: LifeCardFormat.distanceText(meters: meters, locale: locale), tint: HaloColor.accent))
        }
        if let kcal = workout.activeKilocalories {
            result.append(Figure(id: "energy", symbol: "flame.fill", label: String(localized: "Active Energy", bundle: .module),
                                 value: LifeCardFormat.energyText(kilocalories: kcal, locale: locale), tint: HaloColor.mention))
        }
        if let bpm = workout.averageHeartRate {
            result.append(Figure(id: "heart", symbol: "heart.fill", label: String(localized: "Heart Rate", bundle: .module),
                                 value: String(localized: "avg \(bpm) bpm", bundle: .module), tint: HaloColor.danger))
        }
        return result
    }

    private func summary(_ workout: WorkoutSummary) -> some View {
        let figures = figures(workout)
        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(LifeCardFormat.durationText(seconds: workout.durationSeconds, locale: locale))
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(LifeCardFormat.timeRangeText(start: workout.start, end: workout.end, timeZone: snapshot.timeZone, locale: locale))
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            if !figures.isEmpty {
                LifeGrid(items: figures, columns: dynamicTypeSize.lifeGridColumns) { figure in
                    LifeMetricTile(iconName: figure.symbol, label: figure.label, value: figure.value, tint: figure.tint,
                                   prominent: figures.count < 2)
                }
            }
        }
    }

    private func details(_ workout: WorkoutSummary) -> some View {
        LifeDetailsBlock {
            LifeDetailRow(label: String(localized: "Started", bundle: .module),
                          value: LifeCardFormat.timeText(workout.start, timeZone: snapshot.timeZone, locale: locale))
            LifeDetailRow(label: String(localized: "Ended", bundle: .module),
                          value: LifeCardFormat.timeText(workout.end, timeZone: snapshot.timeZone, locale: locale))
            LifeDetailRow(label: String(localized: "Elapsed time", bundle: .module),
                          value: LifeCardFormat.durationText(seconds: Int(workout.end.timeIntervalSince(workout.start)), locale: locale))
        }
    }

    private func spoken(_ workout: WorkoutSummary, title: String) -> String {
        var parts = [
            "\(title), \(LifeCardFormat.headerSubtitle(snapshot, locale: locale))",
            LifeCardFormat.durationText(seconds: workout.durationSeconds, locale: locale),
            String(localized: "From \(LifeCardFormat.timeText(workout.start, timeZone: snapshot.timeZone, locale: locale)) to \(LifeCardFormat.timeText(workout.end, timeZone: snapshot.timeZone, locale: locale))", bundle: .module),
        ]
        for figure in figures(workout) { parts.append("\(figure.label) \(figure.value)") }
        if LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone) {
            parts.append(String(localized: "Their time", bundle: .module))
        }
        if isExpanded {
            parts.append(String(localized: "Started \(LifeCardFormat.timeText(workout.start, timeZone: snapshot.timeZone, locale: locale))", bundle: .module))
            parts.append(String(localized: "Ended \(LifeCardFormat.timeText(workout.end, timeZone: snapshot.timeZone, locale: locale))", bundle: .module))
            parts.append(String(localized: "Elapsed time \(LifeCardFormat.durationText(seconds: Int(workout.end.timeIntervalSince(workout.start)), locale: locale))", bundle: .module))
        }
        return parts.joined(separator: ". ")
    }
}
