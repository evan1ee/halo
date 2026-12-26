#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// What is still open in the chat, as counts at its top; opens the Dashboard tab of the chat's details.
struct RoomDashboardPill: View {
    let dashboard: RoomDashboard
    let open: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { open() } label: {
            HStack(spacing: HaloSpacing.m) {
                ForEach(dashboard.highlights) { highlight in
                    HStack(spacing: HaloSpacing.xs) {
                        Image(systemName: Self.symbol(highlight.kind))
                            .foregroundStyle(HaloColor.accent)
                        Text(highlight.count, format: .number)
                            .foregroundStyle(HaloColor.textPrimary)
                            .haloNumericTextTransition(reduceMotion: reduceMotion)
                    }
                }
                if dashboard.needsMe {
                    Circle().fill(HaloColor.accent).frame(width: 7, height: 7)
                }
            }
            .font(HaloTypography.captionEmphasis.monospacedDigit())
            // Five counts must fit between the bar's buttons; larger text shows them in the large content viewer.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .lineLimit(1)
            .padding(.horizontal, HaloSpacing.m)
            .frame(minHeight: 44)
            .contentShape(.capsule)
            .haloGlass(.regular.interactive(), in: .capsule)
            .accessibilityShowsLargeContentViewer { Label(spoken, systemImage: "checklist") }
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: dashboard.highlights)
        .accessibilityLabel(String(localized: "Dashboard", bundle: .module))
        .accessibilityValue(spoken)
        .accessibilityHint(String(localized: "Shows what is still open in this chat", bundle: .module))
        .accessibilityIdentifier("room-dashboard-pill")
    }

    private var spoken: String {
        (dashboard.highlights.map(Self.phrase) + (dashboard.needsMe ? [String(localized: "Something is waiting for you", bundle: .module)] : []))
            .formatted(.list(type: .and, width: .narrow))
    }

    static func symbol(_ kind: RoomDashboard.Highlight.Kind) -> String {
        switch kind {
        case .todos: "checklist"
        case .expenses: "dollarsign.circle"
        case .polls: "chart.bar.xaxis"
        case .cards: "giftcard"
        case .badges: "rosette"
        }
    }

    static func phrase(_ highlight: RoomDashboard.Highlight) -> String {
        let count = highlight.count
        return switch highlight.kind {
        case .todos: String(localized: "\(count) open to-dos", bundle: .module)
        case .expenses: String(localized: "\(count) open expenses", bundle: .module)
        case .polls: String(localized: "\(count) open polls", bundle: .module)
        case .cards: String(localized: "\(count) open cards", bundle: .module)
        case .badges: String(localized: "\(count) badges to answer", bundle: .module)
        }
    }
}
#endif
