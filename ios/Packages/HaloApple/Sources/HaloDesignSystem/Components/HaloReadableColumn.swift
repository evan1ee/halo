import SwiftUI

/// Centers grouped `List` content within a readable column on regular-width iPad and Mac windows.
private struct HaloReadableListColumnModifier: ViewModifier {
    let maxWidth: CGFloat
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let margin = horizontalSizeClass == .regular
                ? max(HaloSpacing.l, (proxy.size.width - maxWidth) / 2)
                : HaloSpacing.l
            content
                .contentMargins(.horizontal, margin, for: .scrollContent)
        }
    }
}

public extension View {
    /// Applies centered readable horizontal margins on regular-width screens while keeping standard `HaloSpacing.l` margins on compact screens.
    func haloReadableListColumn(maxWidth: CGFloat = HaloLayout.detailContentMaxWidth) -> some View {
        modifier(HaloReadableListColumnModifier(maxWidth: maxWidth))
    }
}
