#if canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import HaloLifeRendering
import SwiftUI

/// The attachment panel's **Share** tab (D163, replaces the Location tab): what's going on in your life, for this chat.
/// Location is Halo's existing location sharing, unchanged (current position or a pinned place, `m.location`); Sleep,
/// Activity, Workout and Daily recap come from LifeShare (ADR-0029), made by the composition root so this feature never
/// imports `FeatureLifeShare`. Without LifeShare the tab is the location view alone.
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
    @ScaledMetric(relativeTo: .headline) private var chipSize: CGFloat = 46

    private var items: [Item] {
        lifeShare == nil ? [.location] : [.location] + LifeSignal.allCases.map(Item.life)
    }

    var body: some View {
        VStack(spacing: 0) {
            if items.count > 1 {
                strip.padding(.top, HaloSpacing.s)
            }
            Group {
                switch item {
                case .location:
                    LocationTab(model: model, input: input)
                case .life(let signal):
                    lifeShare?(signal) { input.dismiss() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("share-tab")
    }

    /// Icons only, centred: five fit on the narrowest phone. Each keeps its name for VoiceOver and a long press.
    private var strip: some View {
        ViewThatFits(in: .horizontal) {
            row.frame(maxWidth: .infinity)
            ScrollView(.horizontal) { row }.scrollIndicators(.hidden)  // the largest text sizes
        }
    }

    private var row: some View {
        HStack(spacing: HaloSpacing.s) {
            ForEach(items, id: \.self) { chip($0) }
        }
        .padding(.horizontal, HaloSpacing.m)
    }

    private func chip(_ chipItem: Item) -> some View {
        let selected = chipItem == item
        return Button {
            HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) { item = chipItem }
        } label: {
            Image(systemName: symbol(chipItem))
                .font(HaloTypography.headline)
                .foregroundStyle(selected ? HaloColor.onAccent : tint(chipItem))
                .frame(width: chipSize, height: chipSize)
                .background(selected ? tint(chipItem) : tint(chipItem).opacity(0.14), in: Circle())
                .overlay { if selected { Circle().strokeBorder(HaloColor.onAccent.opacity(0.35), lineWidth: 1.5).padding(2) } }
                .contentShape(Circle())
                .scaleEffect(selected ? 1.06 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title(chipItem))
        .help(title(chipItem))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("share-chip-\(identifier(chipItem))")
    }

    private func symbol(_ item: Item) -> String {
        switch item {
        case .location: "mappin.and.ellipse"
        case .life(let signal): LifeSignalStyle(signal).iconName
        }
    }

    private func tint(_ item: Item) -> Color {
        switch item {
        case .location: HaloColor.danger
        case .life(let signal): LifeSignalStyle(signal).accent
        }
    }

    private func title(_ item: Item) -> String {
        switch item {
        case .location: String(localized: "Location", bundle: .module)
        case .life(.recap): String(localized: "Recap", bundle: .module)  // short enough for the chip row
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

/// LifeShare for one signal in this chat, inline in the Share tab; `close` closes the panel after a share.
public typealias LifeSharePanel = @MainActor (_ signal: LifeSignal, _ close: @escaping @MainActor () -> Void) -> AnyView
#endif

/// The Card Designer for one chat, made by the app (a feature never imports another feature): a view to present in a sheet over
/// the chat. `close` dismisses it once a card is queued or the person cancels.
public typealias CardDesignerPanel = @MainActor (_ close: @escaping @MainActor () -> Void) -> AnyView
