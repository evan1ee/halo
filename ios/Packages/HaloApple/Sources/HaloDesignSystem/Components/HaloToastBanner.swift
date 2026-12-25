import SwiftUI

/// Floating rounded wrapper around `HaloBanner` for transient errors, warnings, and notices.
///
/// Ensures uniform corner radius, shadow token, horizontal padding, and an unclipped 44 pt dismiss hit area across screens.
public struct HaloToastBanner: View {
    private let tone: HaloBanner.Tone
    private let icon: String
    private let message: String
    private let actionTitle: String?
    private let onAction: (() -> Void)?
    private let onDismiss: (() -> Void)?

    public init(
        tone: HaloBanner.Tone,
        icon: String,
        message: String,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.tone = tone
        self.icon = icon
        self.message = message
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
        HaloBanner(
            tone: tone,
            icon: icon,
            message: message,
            actionTitle: actionTitle,
            onAction: onAction,
            onDismiss: onDismiss
        )
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(HaloColor.textSecondary.opacity(0.14), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .shadow(color: HaloColor.mediaBackdrop.opacity(0.14), radius: 10, y: 3)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.bottom, HaloSpacing.s)
    }
}

#Preview("HaloToastBanner") {
    VStack {
        Spacer()
        HaloToastBanner(
            tone: .danger,
            icon: "exclamationmark.triangle.fill",
            message: "Couldn't save your change.",
            actionTitle: "Try again",
            onAction: {},
            onDismiss: {}
        )
    }
    .background(HaloColor.bgPrimary)
}
