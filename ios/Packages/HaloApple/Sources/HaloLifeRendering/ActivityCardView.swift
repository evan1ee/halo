import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A day's activity: Move, Exercise and Stand rings and the recorded figures.
public struct ActivityCardView: View {
    private let snapshot: LifeSnapshot
    @State private var isExpanded = false
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var viewerTimeZone
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var ringDiameter: CGFloat = 96

    public init(snapshot: LifeSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        if case .activity(let activity) = snapshot.payload {
            let style = LifeSignalStyle(.activity)
            LifeCardFrame(
                iconName: style.iconName, accent: style.accent, title: style.title,
                subtitle: LifeCardFormat.headerSubtitle(snapshot, locale: locale),
                showsTheirTime: LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone),
                spokenSummary: spoken(activity, title: style.title), isExpanded: $isExpanded
            ) {
                summary(activity)
            } details: {
                details(activity)
            }
        }
    }

    private func summary(_ activity: ActivitySummary) -> some View {
        let rings = activity.lifeRings
        let tiles = LifeCardFormat.activityTiles(activity, locale: locale)
        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            if !rings.isEmpty {
                ringsRow(activity, rings: rings)
            }
            if !tiles.isEmpty {
                LifeActivityTiles(tiles: tiles)
            } else if rings.isEmpty {
                LifeNote(symbol: "info.circle", text: String(localized: "No activity recorded", bundle: .module))
            }
        }
    }

    private func ringsRow(_ activity: ActivitySummary, rings: [LifeRingSpec]) -> some View {
        let legend = VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            legendRow(String(localized: "Move", bundle: .module), activity.moveProgress, HaloColor.mention)
            legendRow(String(localized: "Exercise", bundle: .module), activity.exerciseProgress, HaloColor.success)
            legendRow(String(localized: "Stand", bundle: .module), activity.standProgress, HaloColor.accent)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: HaloSpacing.l) {
                LifeRingsView(rings: rings, diameter: ringDiameter, lineWidth: ringDiameter / 9).equatable()
                legend
            }
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                LifeRingsView(rings: rings, diameter: ringDiameter, lineWidth: ringDiameter / 9).equatable()
                legend
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func legendRow(_ name: String, _ progress: Double?, _ tint: Color) -> some View {
        if let progress {
            HStack(spacing: HaloSpacing.s) {
                Circle().fill(tint).frame(width: HaloSpacing.s, height: HaloSpacing.s)
                Text(name).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                Text(progress.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
            }
        }
    }

    private func details(_ activity: ActivitySummary) -> some View {
        LifeDetailsBlock {
            if let goals = activity.goals {
                if let kcal = goals.activeKilocalories {
                    LifeDetailRow(label: String(localized: "Move goal", bundle: .module), value: LifeCardFormat.energyText(kilocalories: kcal, locale: locale))
                }
                if let minutes = goals.exerciseMinutes {
                    LifeDetailRow(label: String(localized: "Exercise goal", bundle: .module), value: LifeCardFormat.durationText(minutes: minutes, locale: locale))
                }
                if let hours = goals.standHours {
                    LifeDetailRow(label: String(localized: "Stand goal", bundle: .module), value: LifeCardFormat.durationText(seconds: hours * 3600, locale: locale))
                }
            } else {
                LifeNote(symbol: "info.circle", text: String(localized: "No goals shared", bundle: .module))
            }
            LifeDetailRow(label: String(localized: "Up to", bundle: .module),
                          value: LifeCardFormat.timeText(activity.end, timeZone: snapshot.timeZone, locale: locale))
        }
    }

    private func spoken(_ activity: ActivitySummary, title: String) -> String {
        var parts = ["\(title), \(LifeCardFormat.headerSubtitle(snapshot, locale: locale))"]
        for tile in LifeCardFormat.activityTiles(activity, locale: locale) {
            parts.append("\(tile.metric.label) \(tile.text)")
        }
        let percent: (Double) -> String = { $0.formatted(.percent.precision(.fractionLength(0)).locale(locale)) }
        if let progress = activity.moveProgress { parts.append(String(localized: "Move goal \(percent(progress))", bundle: .module)) }
        if let progress = activity.exerciseProgress { parts.append(String(localized: "Exercise goal \(percent(progress))", bundle: .module)) }
        if let progress = activity.standProgress { parts.append(String(localized: "Stand goal \(percent(progress))", bundle: .module)) }
        if activity.isEmpty { parts.append(String(localized: "No activity recorded", bundle: .module)) }
        if LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone) {
            parts.append(String(localized: "Their time", bundle: .module))
        }
        if isExpanded {
            if let goals = activity.goals {
                if let kcal = goals.activeKilocalories {
                    parts.append(String(localized: "Move goal \(LifeCardFormat.energyText(kilocalories: kcal, locale: locale))", bundle: .module))
                }
                if let mins = goals.exerciseMinutes {
                    parts.append(String(localized: "Exercise goal \(LifeCardFormat.durationText(minutes: mins, locale: locale))", bundle: .module))
                }
                if let hours = goals.standHours {
                    parts.append(String(localized: "Stand goal \(LifeCardFormat.durationText(seconds: hours * 3600, locale: locale))", bundle: .module))
                }
            } else {
                parts.append(String(localized: "No goals shared", bundle: .module))
            }
            parts.append(String(localized: "Up to \(LifeCardFormat.timeText(activity.end, timeZone: snapshot.timeZone, locale: locale))", bundle: .module))
        }
        return parts.joined(separator: ". ")
    }
}
