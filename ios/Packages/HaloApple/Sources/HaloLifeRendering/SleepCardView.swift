import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A night's sleep: total asleep, bedtime to wake, a stage timeline and a stage breakdown.
public struct SleepCardView: View {
    private let snapshot: LifeSnapshot
    @State private var isExpanded = false
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var viewerTimeZone

    public init(snapshot: LifeSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        if case .sleep(let sleep) = snapshot.payload {
            let style = LifeSignalStyle(.sleep)
            LifeCardFrame(
                iconName: style.iconName, accent: style.accent, title: style.title,
                subtitle: LifeCardFormat.headerSubtitle(snapshot, locale: locale),
                showsTheirTime: LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone),
                spokenSummary: spoken(sleep, title: style.title), isExpanded: $isExpanded
            ) {
                summary(sleep)
            } details: {
                details(sleep)
            }
        }
    }

    private func range(_ sleep: SleepSummary) -> String {
        LifeCardFormat.timeRangeText(start: sleep.start, end: sleep.end, timeZone: snapshot.timeZone, locale: locale)
    }

    private func summary(_ sleep: SleepSummary) -> some View {
        let bars = LifeCardFormat.stageBars(segments: sleep.segments, start: sleep.start, end: sleep.end)
        let missing = LifeCardFormat.missingSleepFigures(sleep)
        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            HStack(alignment: .top, spacing: HaloSpacing.m) {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(LifeCardFormat.durationText(minutes: sleep.asleepMinutes, locale: locale))
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(HaloColor.textPrimary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text(range(sleep))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                if let score = sleep.score {
                    Spacer(minLength: 0)
                    SleepScoreBadge(score: score)
                }
            }
            if !bars.isEmpty {
                SleepStageTimeline(bars: bars).equatable()
            } else if !sleep.hasStages {
                LifeNote(symbol: "chart.bar.xaxis", text: String(localized: "Stages not recorded", bundle: .module))
            }
            let chips = LifeCardFormat.sleepChips(sleep)
            if !chips.isEmpty {
                LifeSleepChips(chips: chips)
            }
            if !missing.isEmpty {
                LifeNote(symbol: "info.circle", text: missingText(missing))
            }
        }
    }

    private func missingText(_ missing: [LifeCardFormat.SleepFigure]) -> String {
        let names = missing.map { figure in
            switch figure {
            case .timeInBed: String(localized: "time in bed", bundle: .module)
            case .timeAwake: String(localized: "time awake", bundle: .module)
            }
        }
        return String(localized: "Not recorded: \(LifeCardFormat.list(names, locale: locale))", bundle: .module)
    }

    private func details(_ sleep: SleepSummary) -> some View {
        LifeDetailsBlock {
            if let score = sleep.score, score.source == .halo,
               let duration = score.durationPoints, let bedtime = score.bedtimePoints, let interruptions = score.interruptionPoints {
                LifeDetailRow(label: String(localized: "Duration", bundle: .module), value: "\(duration)/\(SleepScore.durationRange.upperBound)")
                LifeDetailRow(label: String(localized: "Bedtime", bundle: .module), value: "\(bedtime)/\(SleepScore.bedtimeRange.upperBound)")
                LifeDetailRow(label: String(localized: "Interruptions", bundle: .module),
                              value: "\(interruptions)/\(SleepScore.interruptionsRange.upperBound)")
                Text("Halo's score uses the weighting Apple publishes for its Sleep Score; it isn't Apple's number.", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            if let inBed = sleep.inBedMinutes {
                LifeDetailRow(label: String(localized: "In bed", bundle: .module),
                              value: LifeCardFormat.durationText(minutes: inBed, locale: locale))
            }
            ForEach([SleepStage.deep, .rem, .core], id: \.self) { stage in
                if let minutes = minutes(of: stage, in: sleep),
                   let percent = LifeCardFormat.percentText(minutes: minutes, of: sleep.asleepMinutes, locale: locale) {
                    LifeDetailRow(label: stage.lifeName,
                                  value: "\(LifeCardFormat.durationText(minutes: minutes, locale: locale)) · \(percent)")
                }
            }
            if sleep.hasStages {
                Text("Percentages are shares of time asleep.", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
    }

    private func minutes(of stage: SleepStage, in sleep: SleepSummary) -> Int? {
        switch stage {
        case .deep: sleep.deepMinutes
        case .rem: sleep.remMinutes
        case .core: sleep.coreMinutes
        default: nil
        }
    }

    private func spoken(_ sleep: SleepSummary, title: String) -> String {
        var parts = [
            "\(title), \(LifeCardFormat.headerSubtitle(snapshot, locale: locale))",
            String(localized: "Asleep \(LifeCardFormat.durationText(minutes: sleep.asleepMinutes, locale: locale)), from \(LifeCardFormat.timeText(sleep.start, timeZone: snapshot.timeZone, locale: locale)) to \(LifeCardFormat.timeText(sleep.end, timeZone: snapshot.timeZone, locale: locale))", bundle: .module),
        ]
        if let score = sleep.score {
            parts.append(String(localized: "Sleep score \(score.value) out of 100, \(SleepScoreBadge.sourceText(score.source))", bundle: .module))
        }
        if sleep.segments.isEmpty && !sleep.hasStages {
            parts.append(String(localized: "Stages not recorded", bundle: .module))
        }
        for chip in LifeCardFormat.sleepChips(sleep) {
            let value = chip.minutes.map { LifeCardFormat.durationText(minutes: $0, locale: locale) } ?? String(localized: "Not recorded", bundle: .module)
            parts.append("\(chip.stage.lifeName) \(value)")
        }
        let missing = LifeCardFormat.missingSleepFigures(sleep)
        if !missing.isEmpty { parts.append(missingText(missing)) }
        if LifeCardFormat.isTheirTimeDifferent(snapshot, viewer: viewerTimeZone) {
            parts.append(String(localized: "Their time", bundle: .module))
        }
        if isExpanded {
            if let score = sleep.score, score.source == .halo {
                parts.append(String(localized: "Score breakdown based on duration, bedtime, and interruptions", bundle: .module))
            }
            if sleep.asleepMinutes > 0 {
                for chip in LifeCardFormat.sleepChips(sleep) {
                    if let minutes = chip.minutes {
                        let pct = Int((Double(minutes) / Double(sleep.asleepMinutes) * 100).rounded())
                        parts.append("\(chip.stage.lifeName) \(pct)%")
                    }
                }
            }
        }
        return parts.joined(separator: ". ")
    }
}

/// The night as coloured bars: one row per stage, x = time.
struct SleepStageTimeline: View, Equatable {
    let bars: [LifeCardFormat.StageBar]
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 72

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.bars == rhs.bars }

    var body: some View {
        let rowCount = LifeCardFormat.stageRowCount(for: bars)
        Canvas { context, size in
            let rowHeight = size.height / CGFloat(rowCount)
            let inset = HaloSpacing.xxs
            for row in 0..<rowCount {
                let track = CGRect(x: 0, y: CGFloat(row) * rowHeight + inset, width: size.width, height: rowHeight - 2 * inset)
                context.fill(Path(roundedRect: track, cornerRadius: track.height / 2), with: .color(HaloColor.textSecondary.opacity(0.08)))
            }
            for bar in bars {
                let x = bar.from * size.width
                let width = max(HaloSpacing.xxs * 2, (bar.to - bar.from) * size.width)
                let rect = CGRect(x: min(x, size.width - width), y: CGFloat(bar.row) * rowHeight + inset, width: width, height: rowHeight - 2 * inset)
                context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(bar.stage.lifeColor))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}


/// The night's score with where it came from: Halo's calculation or Apple Health's number, never ambiguous.
struct SleepScoreBadge: View {
    let score: SleepScore

    static func sourceText(_ source: SleepScore.Source) -> String {
        switch source {
        case .halo: String(localized: "Calculated by Halo", bundle: .module)
        case .appleHealth: String(localized: "From Apple Health", bundle: .module)
        }
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: HaloSpacing.xxs) {
            Text(score.value, format: .number)
                .font(.title.weight(.semibold).monospacedDigit())
                .foregroundStyle(LifeSignalStyle(.sleep).accent)
            Text("Sleep score", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
            Text(Self.sourceText(score.source))
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
        }
        .multilineTextAlignment(.trailing)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("life-sleep-score")
    }
}
