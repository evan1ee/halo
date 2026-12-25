import SwiftUI

/// WCAG AA/AAA capsule badge tinted with a semantic `FeatureIconTone`.
///
/// Adapts automatically to Dark Mode and Increase Contrast, replacing hand-rolled status pills across Settings,
/// Room Details, and Badges.
public struct HaloStatusPill: View {
    private let text: String
    private let systemImage: String?
    private let tone: FeatureIconTone

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    public init(_ text: String, systemImage: String? = nil, tone: FeatureIconTone) {
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
    }

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let fg = tone.foregroundColor(dark: dark, highContrast: highContrast)
        let bg = tone.backgroundColor(dark: dark)

        return HStack(spacing: HaloSpacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(HaloTypography.captionEmphasis)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(HaloTypography.captionEmphasis)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, HaloSpacing.s)
        .padding(.vertical, HaloSpacing.xxs)
        .background(bg, in: Capsule())
        .overlay {
            if highContrast {
                Capsule().strokeBorder(fg.opacity(0.45), lineWidth: 1)
            }
        }
    }
}

#Preview("HaloStatusPill — Light") {
    HStack(spacing: HaloSpacing.s) {
        HaloStatusPill("Verified device", systemImage: "checkmark.shield.fill", tone: .teal)
        HaloStatusPill("Admin", tone: .amber)
        HaloStatusPill("Pending", systemImage: "clock.fill", tone: .indigo)
    }
    .padding()
}

#Preview("HaloStatusPill — Dark") {
    HStack(spacing: HaloSpacing.s) {
        HaloStatusPill("Verified device", systemImage: "checkmark.shield.fill", tone: .teal)
        HaloStatusPill("Admin", tone: .amber)
    }
    .padding()
    .background(HaloColor.bgPrimary)
    .preferredColorScheme(.dark)
}
