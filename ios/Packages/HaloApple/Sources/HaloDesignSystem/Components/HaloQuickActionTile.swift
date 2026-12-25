import SwiftUI

/// Tactile Liquid Glass quick-action tile used in hero action strips (Room Details, User Profile).
///
/// Honors Reduce Transparency, Increase Contrast, and `haloGlassFallback` automatically through `.haloGlass(...)`.
public struct HaloQuickActionTile: View {
    private let systemImage: String
    private let title: String
    private let isActive: Bool
    private let isBusy: Bool
    private let tint: Color?
    private let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        systemImage: String,
        title: String,
        isActive: Bool = false,
        isBusy: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.title = title
        self.isActive = isActive
        self.isBusy = isBusy
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: HaloRadius.card, style: .continuous)
        let foreground: Color = isActive ? HaloColor.accent : (tint ?? HaloColor.textPrimary)

        Button(action: action) {
            VStack(spacing: HaloSpacing.xs) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .frame(height: 20)
                } else {
                    Image(systemName: systemImage)
                        .font(HaloTypography.headline)
                        .foregroundStyle(foreground)
                        .frame(height: 20)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(foreground)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, HaloSpacing.xs)
            .padding(.vertical, HaloSpacing.s)
            .background(HaloColor.bgElevated.opacity(dark ? 0.72 : 0.88), in: shape)
            .haloGlass(.regular.interactive(), in: shape)
            .shadow(color: HaloColor.mediaBackdrop.opacity(dark ? 0.24 : 0.06), radius: 8, y: 3)
            .contentShape(shape)
        }
        .buttonStyle(.haloPressRow)
        .disabled(isBusy)
    }
}

#Preview("HaloQuickActionTile — Light") {
    HStack(spacing: HaloSpacing.s) {
        HaloQuickActionTile(systemImage: "magnifyingglass", title: "Search") {}
        HaloQuickActionTile(systemImage: "bell.slash.fill", title: "Muted", isActive: true) {}
        HaloQuickActionTile(systemImage: "person.badge.plus", title: "Invite", isBusy: true) {}
    }
    .padding()
    .background(HaloColor.bgSecondary)
}
