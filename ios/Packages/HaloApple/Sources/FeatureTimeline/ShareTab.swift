#if canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import HaloLifeRendering
import SwiftUI

/// The attachment panel's **Share** tab (D163, replaces the Location tab): what's going on in your life, for this chat.
/// On Location, the map fills the entire panel edge-to-edge behind both the floating left vertical rail and the floating
/// bottom tab pill; on Daylog signals (Sleep, Activity, Workout, Recap), the content sits beside the rail. Falls back to
/// a horizontal strip at accessibility text sizes.
struct ShareTab: View {
    enum Item: Hashable {
        case location
        case life(LifeSignal)
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    let lifeShare: LifeSharePanel?
    @State private var item = Item.location
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.haloReduceTransparencyOverride) private var overrideReduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var items: [Item] {
        lifeShare == nil ? [.location] : [.location] + LifeSignal.allCases.map(Item.life)
    }

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var reduceTransparency: Bool {
        HaloAccessibility.reduceTransparency(environment: systemReduceTransparency, override: overrideReduceTransparency)
    }

    private var showsVerticalRail: Bool {
        items.count > 1 && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            stage
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if showsVerticalRail {
                verticalRail
                    .padding(.leading, HaloSpacing.m)
                    .padding(.top, HaloSpacing.m)
                    .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
            } else if items.count > 1 {
                horizontalStrip
                    .padding(.top, HaloSpacing.s)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("share-tab")
    }

    @ViewBuilder private var stage: some View {
        switch item {
        case .location:
            LocationTab(model: model, input: input, insetForRail: showsVerticalRail)
        case .life(let signal):
            lifeShare?(signal) { input.dismiss() }
                .padding(.leading, showsVerticalRail ? 60 : 0)
                .padding(.top, (!showsVerticalRail && items.count > 1) ? 56 : 0)
        }
    }

    /// Floating Liquid Glass vertical rail on the leading edge: five 36 pt squircles clear the bottom tab pill cleanly.
    private var verticalRail: some View {
        let shape = RoundedRectangle(cornerRadius: HaloRadius.medium + 4, style: .continuous)
        let dark = colorScheme == .dark
        let opaque = reduceTransparency || contrast == .increased
        return ViewThatFits(in: .vertical) {
            railStack
            ScrollView(.vertical) { railStack }.scrollIndicators(.hidden)
        }
        .background(
            opaque ? HaloColor.bgElevated : HaloColor.bgElevated.opacity(item == .location ? (dark ? 0.72 : 0.84) : 1),
            in: shape
        )
        .modifier(RailGlassModifier(enabled: item == .location && !opaque, shape: shape, dark: dark))
        .haloContrastBorder(cornerRadius: HaloRadius.medium + 4)
    }

    private var railStack: some View {
        VStack(spacing: HaloSpacing.xs) {
            ForEach(items, id: \.self) { chip($0, size: 36) }
        }
        .padding(HaloSpacing.xs)
    }

    /// Accessibility-size fallback: floating horizontal strip at the top so the stage keeps full width.
    private var horizontalStrip: some View {
        let shape = Capsule()
        let dark = colorScheme == .dark
        return ScrollView(.horizontal) {
            HStack(spacing: HaloSpacing.xs) {
                ForEach(items, id: \.self) { chip($0, size: 42) }
            }
            .padding(HaloSpacing.xs)
            .background(HaloColor.bgElevated.opacity(dark ? 0.82 : 0.90), in: shape)
            .haloGlass(.regular, in: shape)
            .padding(.horizontal, HaloSpacing.m)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ chipItem: Item, size: CGFloat) -> some View {
        let selected = chipItem == item
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let tone = tone(for: chipItem)
        let cornerRadius = FeatureIconBadge.cornerRadius(for: size)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return Button {
            HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) { item = chipItem }
        } label: {
            Image(systemName: symbol(chipItem))
                .font(HaloTypography.body.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(
                    selected
                        ? tone.foregroundColor(dark: dark, highContrast: highContrast)
                        : HaloColor.textSecondary
                )
                .frame(width: size, height: size)
                .background(selected ? tone.backgroundColor(dark: dark) : Color.clear, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title(chipItem))
        .help(title(chipItem))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("share-chip-\(identifier(chipItem))")
    }

    private func tone(for item: Item) -> FeatureIconTone {
        switch item {
        case .location: .blue
        case .life(.sleep): .indigo
        case .life(.activity): .rose
        case .life(.workout): .green
        case .life(.recap): .violet
        }
    }

    private func symbol(_ item: Item) -> String {
        switch item {
        case .location: "mappin.and.ellipse"
        case .life(let signal): LifeSignalStyle(signal).iconName
        }
    }

    private func title(_ item: Item) -> String {
        switch item {
        case .location: String(localized: "Location", bundle: .module)
        case .life(.recap): String(localized: "Recap", bundle: .module)
        case .life(let signal): LifeSignalStyle(signal).title
        }
    }

    private func identifier(_ item: Item) -> String {
        switch item {
        case .location: "location"
        case .life(let signal): signal.rawValue
        }
    }
}

private struct RailGlassModifier<S: Shape>: ViewModifier {
    let enabled: Bool
    let shape: S
    let dark: Bool

    func body(content: Content) -> some View {
        if enabled {
            content
                .haloGlass(.regular, in: shape)
                .shadow(color: HaloColor.mediaBackdrop.opacity(dark ? 0.28 : 0.08), radius: 8, y: 2)
        } else {
            content
        }
    }
}

/// LifeShare for one signal in this chat, inline in the Share tab; `close` closes the panel after a share.
public typealias LifeSharePanel = @MainActor (_ signal: LifeSignal, _ close: @escaping @MainActor () -> Void) -> AnyView
#endif

/// The Card Designer for one chat, made by the app (a feature never imports another feature): a view to present in a sheet over
/// the chat. `close` dismisses it once a card is queued or the person cancels.
public typealias CardDesignerPanel = @MainActor (_ close: @escaping @MainActor () -> Void) -> AnyView
