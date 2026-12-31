import SwiftUI

/// The side margins that centre a list's content in a readable column.
public struct HaloReadableColumn: Equatable, Sendable {
    public let leading: CGFloat
    public let trailing: CGFloat

    /// - Parameters:
    ///   - width: the width that can be seen, without the safe area.
    ///   - safeArea: the list also runs under the sidebar and the inspector, and its content margins count from its real
    ///     edges: without these insets the column was centred on the window and partly hidden by the sidebar.
    public init(width: CGFloat, safeAreaLeading: CGFloat, safeAreaTrailing: CGFloat, maxWidth: CGFloat, isRegularWidth: Bool) {
        guard isRegularWidth else {
            leading = HaloSpacing.l
            trailing = HaloSpacing.l
            return
        }
        let margin = max(HaloSpacing.l, (width - maxWidth) / 2)
        leading = safeAreaLeading + margin
        trailing = safeAreaTrailing + margin
    }
}

/// Centers grouped `List` content within a readable column on regular-width iPad and Mac windows.
private struct HaloReadableListColumnModifier: ViewModifier {
    let maxWidth: CGFloat
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let column = HaloReadableColumn(
                width: proxy.size.width,
                safeAreaLeading: proxy.safeAreaInsets.leading,
                safeAreaTrailing: proxy.safeAreaInsets.trailing,
                maxWidth: maxWidth,
                isRegularWidth: horizontalSizeClass == .regular
            )
            content
                .contentMargins(.leading, column.leading, for: .scrollContent)
                .contentMargins(.trailing, column.trailing, for: .scrollContent)
        }
    }
}

public extension View {
    /// Applies centered readable horizontal margins on regular-width screens while keeping standard `HaloSpacing.l` margins on compact screens.
    func haloReadableListColumn(maxWidth: CGFloat = HaloLayout.detailContentMaxWidth) -> some View {
        modifier(HaloReadableListColumnModifier(maxWidth: maxWidth))
    }
}
