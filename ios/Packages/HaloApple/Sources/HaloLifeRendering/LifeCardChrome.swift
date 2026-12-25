import HaloDesignSystem
import HaloDomain
import SwiftUI

// MARK: - Environment

private struct LifeCardIsOwnKey: EnvironmentKey { static let defaultValue = false }
private struct LifeCardIsSupersededKey: EnvironmentKey { static let defaultValue = false }
private struct LifeCardBubbleCornersKey: EnvironmentKey { static let defaultValue = HaloBubbleCorners.uniform }
private struct LifeCardHasOuterShellKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The viewer sent the card: tint it like an own bubble. Set by `LifeCardView`.
    var lifeCardIsOwn: Bool {
        get { self[LifeCardIsOwnKey.self] }
        set { self[LifeCardIsOwnKey.self] = newValue }
    }

    /// A later revision of the same snapshot exists. Set by `LifeCardView`.
    var lifeCardIsSuperseded: Bool {
        get { self[LifeCardIsSupersededKey.self] }
        set { self[LifeCardIsSupersededKey.self] = newValue }
    }

    var lifeCardBubbleCorners: HaloBubbleCorners {
        get { self[LifeCardBubbleCornersKey.self] }
        set { self[LifeCardBubbleCornersKey.self] = newValue }
    }

    /// When true, `LifeCardView` draws the outer bubble fill, corners, sender name, and footer.
    var lifeCardHasOuterShell: Bool {
        get { self[LifeCardHasOuterShellKey.self] }
        set { self[LifeCardHasOuterShellKey.self] = newValue }
    }
}

// MARK: - Frame

/// The shared card shell: header, summary, expandable details, bubble background, one accessibility element.
struct LifeCardFrame<Summary: View, Details: View>: View {
    let iconName: String
    let accent: Color
    let title: String
    let subtitle: String
    let showsTheirTime: Bool
    let spokenSummary: String
    @Binding var isExpanded: Bool
    let summary: Summary
    let details: Details

    @Environment(\.lifeCardIsOwn) private var isOwn
    @Environment(\.lifeCardIsSuperseded) private var isSuperseded
    @Environment(\.lifeCardBubbleCorners) private var bubbleCorners
    @Environment(\.lifeCardHasOuterShell) private var hasOuterShell
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 36

    init(iconName: String, accent: Color, title: String, subtitle: String, showsTheirTime: Bool, spokenSummary: String,
         isExpanded: Binding<Bool>, @ViewBuilder summary: () -> Summary, @ViewBuilder details: () -> Details) {
        self.iconName = iconName
        self.accent = accent
        self.title = title
        self.subtitle = subtitle
        self.showsTheirTime = showsTheirTime
        self.spokenSummary = spokenSummary
        _isExpanded = isExpanded
        self.summary = summary()
        self.details = details()
    }

    var body: some View {
        let content = VStack(alignment: .leading, spacing: HaloSpacing.m) {
            header
            summary
            if isExpanded {
                details.transition(HaloMotion.fade)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
        .accessibilityHint(String(localized: "Shows or hides more details", bundle: .module))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: isExpanded ? String(localized: "Show less", bundle: .module) : String(localized: "Show more", bundle: .module), toggle)

        if hasOuterShell {
            content
        } else {
            content
                .padding(HaloSpacing.m)
                .frame(maxWidth: LifeCardMetrics.maxWidth, alignment: .leading)
                .background(HaloBubbleFill(isOwn: isOwn), in: bubbleCorners.shape)
                .haloBackdropBase(corners: bubbleCorners)
                .haloContrastBorder(corners: bubbleCorners)
        }
    }

    private func toggle() {
        HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { isExpanded.toggle() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            Image(systemName: iconName)
                .font(.body.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: iconSize, height: iconSize)
                .background(accent.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                Text(subtitle)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                if showsTheirTime || isSuperseded {
                    tags
                }
            }
            Spacer(minLength: HaloSpacing.xs)
            Image(systemName: "chevron.down")
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .padding(.top, HaloSpacing.xs)
        }
    }

    private var tags: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: HaloSpacing.s) { tagViews }
            VStack(alignment: .leading, spacing: HaloSpacing.xs) { tagViews }
        }
    }

    @ViewBuilder
    private var tagViews: some View {
        if showsTheirTime {
            Label {
                Text("Their time", bundle: .module)
            } icon: {
                Image(systemName: "globe")
            }
            .font(HaloTypography.caption)
            .foregroundStyle(HaloColor.textSecondary)
        }
        if isSuperseded {
            Text("Updated", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.accent)
                .padding(.horizontal, HaloSpacing.s)
                .padding(.vertical, HaloSpacing.xxs)
                .background(HaloColor.accent.opacity(0.14), in: Capsule())
        }
    }
}

enum LifeCardMetrics {
    /// Wide enough to read, narrow enough for a chat bubble column.
    static let maxWidth: CGFloat = 320
}

// MARK: - Tiles

/// A small figure with an icon and a label.
struct LifeMetricTile: View {
    let iconName: String
    let label: String
    let value: String
    let tint: Color
    var prominent = false

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Label {
                Text(label).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
            } icon: {
                Image(systemName: iconName).font(HaloTypography.caption).foregroundStyle(tint)
            }
            Text(value)
                .font(prominent ? HaloTypography.title : HaloTypography.bodyEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .minimumScaleFactor(0.8)
        }
        .padding(HaloSpacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HaloColor.bubbleQuote, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
    }
}

/// Lays items out in rows of `columns` (one column at accessibility text sizes).
struct LifeGrid<Item, Cell: View>: View {
    let items: [Item]
    let columns: Int
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        let rows = stride(from: 0, to: items.count, by: max(1, columns)).map { Array(items[$0..<min($0 + max(1, columns), items.count)]) }
        Grid(alignment: .topLeading, horizontalSpacing: HaloSpacing.s, verticalSpacing: HaloSpacing.s) {
            ForEach(rows.indices, id: \.self) { rowIndex in
                GridRow {
                    ForEach(rows[rowIndex].indices, id: \.self) { column in
                        cell(rows[rowIndex][column])
                    }
                }
            }
        }
    }
}

extension DynamicTypeSize {
    /// Columns for tile grids: stacked vertically at accessibility sizes.
    var lifeGridColumns: Int { isAccessibilitySize ? 1 : 2 }
}

// MARK: - Activity

extension LifeCardFormat.ActivityMetric {
    var iconName: String {
        switch self {
        case .steps: "shoeprints.fill"
        case .distance: "location.fill"
        case .energy: "flame.fill"
        case .exercise: "figure.run"
        case .stand: "figure.stand"
        }
    }

    var label: String {
        switch self {
        case .steps: String(localized: "Steps", bundle: .module)
        case .distance: String(localized: "Distance", bundle: .module)
        case .energy: String(localized: "Active Energy", bundle: .module)
        case .exercise: String(localized: "Exercise", bundle: .module)
        case .stand: String(localized: "Stand", bundle: .module)
        }
    }

    var tint: Color {
        switch self {
        case .steps, .distance: HaloColor.accent
        case .energy: HaloColor.mention
        case .exercise: HaloColor.success
        case .stand: HaloColor.accent
        }
    }
}

/// Tiles for the recorded activity figures; a lone tile is shown larger so it still looks intentional.
struct LifeActivityTiles: View {
    let tiles: [LifeCardFormat.ActivityTile]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LifeGrid(items: tiles, columns: dynamicTypeSize.lifeGridColumns) { tile in
            LifeMetricTile(iconName: tile.metric.iconName, label: tile.metric.label, value: tile.text, tint: tile.metric.tint,
                           prominent: tiles.count < 2)
        }
    }
}

struct LifeRingSpec: Equatable {
    let progress: Double
    let tint: Color
}

/// Concentric progress rings, outermost first. Progress above 1 draws a second lap, capped at two.
struct LifeRingsView: View, Equatable {
    let rings: [LifeRingSpec]
    let diameter: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            ForEach(rings.indices, id: \.self) { index in
                ring(rings[index], diameter: diameter - 2 * CGFloat(index) * (lineWidth + 2))
            }
        }
        .frame(width: diameter, height: diameter)
    }

    private func ring(_ spec: LifeRingSpec, diameter: CGFloat) -> some View {
        let laps = LifeCardFormat.ringLaps(spec.progress)
        return ZStack {
            Circle().stroke(spec.tint.opacity(0.2), lineWidth: lineWidth)
            if laps.first > 0 {
                Circle().trim(from: 0, to: laps.first)
                    .stroke(spec.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }
            if laps.second > 0 {
                Circle().trim(from: 0, to: laps.second)
                    .stroke(spec.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .shadow(color: HaloColor.mediaBackdrop.opacity(0.3), radius: 1.5)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(lineWidth / 2)
        .frame(width: diameter, height: diameter)
    }
}

extension ActivitySummary {
    /// Move, Exercise and Stand rings (outermost first) for the goals that exist.
    var lifeRings: [LifeRingSpec] {
        [moveProgress.map { LifeRingSpec(progress: $0, tint: HaloColor.mention) },
         exerciseProgress.map { LifeRingSpec(progress: $0, tint: HaloColor.success) },
         standProgress.map { LifeRingSpec(progress: $0, tint: HaloColor.accent) }].compactMap { $0 }
    }
}

// MARK: - Sleep

extension SleepStage {
    var lifeName: String {
        switch self {
        case .awake: String(localized: "Awake", bundle: .module)
        case .rem: String(localized: "REM", bundle: .module)
        case .core: String(localized: "Core", bundle: .module)
        case .deep: String(localized: "Deep", bundle: .module)
        case .asleep: String(localized: "Asleep, no stage", bundle: .module)
        case .inBed: String(localized: "In bed", bundle: .module)
        }
    }

    var lifeColor: Color {
        switch self {
        case .awake: HaloColor.warning
        case .rem: HaloColor.mention
        case .core: HaloColor.accent.opacity(0.55)
        case .deep: HaloColor.accent
        case .asleep, .inBed: HaloColor.textSecondary.opacity(0.45)
        }
    }
}

/// Breakdown chips: stage colour, name and duration ("Not recorded" for a stage the source left out).
struct LifeSleepChips: View {
    let chips: [LifeCardFormat.SleepChip]
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LifeGrid(items: chips, columns: dynamicTypeSize.lifeGridColumns) { chip in
            HStack(spacing: HaloSpacing.s) {
                Circle().fill(chip.stage.lifeColor).frame(width: HaloSpacing.s, height: HaloSpacing.s)
                VStack(alignment: .leading, spacing: 0) {
                    Text(chip.stage.lifeName)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                    if let minutes = chip.minutes {
                        Text(LifeCardFormat.durationText(minutes: minutes, locale: locale))
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                    } else {
                        Text("Not recorded", bundle: .module)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A line of small secondary text with a symbol.
struct LifeNote: View {
    let symbol: String
    let text: String

    var body: some View {
        Label {
            Text(text).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        } icon: {
            Image(systemName: symbol).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        }
    }
}

struct LifeDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).foregroundStyle(HaloColor.textSecondary)
                Spacer(minLength: HaloSpacing.s)
                Text(value).foregroundStyle(HaloColor.textPrimary)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(label).foregroundStyle(HaloColor.textSecondary)
                Text(value).foregroundStyle(HaloColor.textPrimary)
            }
        }
        .font(HaloTypography.meta)
    }
}

struct LifeDetailsBlock<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Divider()
            content
        }
    }
}
