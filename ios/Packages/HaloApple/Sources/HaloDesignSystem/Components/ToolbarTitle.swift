import SwiftUI

public extension View {
    /// The floating glass capsule that titles a screen from the navigation bar's principal slot. It is at least 44 pt tall
    /// and grows with Dynamic Type instead of fixing its height and line count, so `performAccessibilityAudit()` doesn't
    /// report "Dynamic Type font sizes are partially unsupported" (AC-UX-8, M21-5). Apple's large content viewer shows the
    /// title enlarged on a long press once the bar can't grow any further.
    func haloToolbarTitle() -> some View {
        modifier(HaloToolbarTitleModifier())
    }
}

private struct HaloToolbarTitleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(HaloTypography.headline)
            .foregroundStyle(HaloColor.textPrimary)
            .padding(.horizontal, HaloSpacing.m)
            .frame(minHeight: HaloToolbarTitle.minimumHeight)
            .glassEffect(.regular, in: .capsule)
            .accessibilityAddTraits(.isHeader)
            .accessibilityShowsLargeContentViewer()
            .accessibilityIdentifier("toolbar-title")
    }
}

/// Metrics of `haloToolbarTitle()`, public so a test can pin them.
public enum HaloToolbarTitle {
    /// Apple's minimum touch-target and bar-item height.
    public static let minimumHeight: CGFloat = 44
}
