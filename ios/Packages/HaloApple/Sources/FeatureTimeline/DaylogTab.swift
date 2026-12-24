#if canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import HaloLifeRendering
import SwiftUI

/// The attachment panel's **Daylog** tab: what can be shared from Apple Health, by name. A tile opens its signal in place;
/// nothing is sent before the preview.
struct DaylogTab: View {
    let input: ComposerInputController
    let lifeShare: LifeSharePanel
    @State private var signal: LifeSignal?
    @AccessibilityFocusState private var backFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if let signal {
                VStack(spacing: 0) {
                    header(signal)
                    lifeShare(signal) { input.dismiss() }
                }
                .transition(.opacity)
            } else {
                tiles.transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daylog-tab")
    }

    private var tiles: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.m) {
                let columns = Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
                LazyVGrid(columns: columns, spacing: HaloSpacing.s) {
                    ForEach(LifeSignal.allCases, id: \.self) { tile($0) }
                }
                Text("You see exactly what they'll see before it's sent.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.top, HaloSpacing.l)
            .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func tile(_ item: LifeSignal) -> some View {
        Button { show(item) } label: {
            HStack(spacing: HaloSpacing.s) {
                // Kept in the button's accessibility tree, as in the More tab: hidden, the audit measures the title over the badge's pixels.
                FeatureIconBadge(systemName: LifeSignalStyle(item).iconName, tone: Self.tone(item), size: 40).accessibilityHidden(false)
                Text(Self.title(item))
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(HaloSpacing.s)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(HaloColor.bgElevated, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.haloPressRow)
        .accessibilityLabel(Self.title(item))
        .accessibilityIdentifier("daylog-tile-\(item.rawValue)")
    }

    private func header(_ item: LifeSignal) -> some View {
        HStack {
            Button { show(nil) } label: {
                Label(Self.title(item), systemImage: "chevron.backward")
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Back to Daylog", bundle: .module))
            .accessibilityFocused($backFocused)
            .accessibilityIdentifier("daylog-back")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, HaloSpacing.xs)
        .onAppear { backFocused = true }
    }

    private func show(_ item: LifeSignal?) {
        HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) { signal = item }
    }

    private static func tone(_ item: LifeSignal) -> FeatureIconTone {
        switch item {
        case .sleep: .indigo
        case .activity: .rose
        case .workout: .green
        case .recap: .violet
        }
    }

    private static func title(_ item: LifeSignal) -> String {
        item == .recap ? String(localized: "Recap", bundle: .module) : LifeSignalStyle(item).title
    }
}

/// LifeShare for one signal in this chat, inline in the Daylog tab; `close` closes the panel after a share.
public typealias LifeSharePanel = @MainActor (_ signal: LifeSignal, _ close: @escaping @MainActor () -> Void) -> AnyView
#endif

/// The Card Designer for one chat, made by the app (a feature never imports another feature): a view to present in a sheet over
/// the chat. `close` dismisses it once a card is queued or the person cancels.
public typealias CardDesignerPanel = @MainActor (_ close: @escaping @MainActor () -> Void) -> AnyView
