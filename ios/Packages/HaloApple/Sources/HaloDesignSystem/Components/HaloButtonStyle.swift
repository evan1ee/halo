import Foundation

/// Visual role for Halo's capsule buttons (`HaloGlassButtonStyle`).
public enum HaloButtonRole: Equatable, Sendable {
    /// Tactile Liquid Glass capsule with crisp primary ink for primary actions.
    case primary
    /// Quiet recessed capsule for secondary or completed actions (e.g. "Pinned place", "See results").
    case secondary
    /// Red ink on a faint red capsule, for a destructive step shown beside content (e.g. "Withdraw").
    case destructive
}

/// Sizing presets for `HaloGlassButtonStyle`.
public enum HaloButtonSize: Equatable, Sendable {
    /// Standard pill (`minHeight: 44`, generous horizontal padding).
    case regular
    /// Tighter horizontal padding for side-by-side dual buttons (`minHeight: 44`).
    case compact
    /// Compact inline pill for tight cards (`minHeight: 34`).
    case small

    public var horizontalPadding: Double {
        switch self {
        case .regular: 20
        case .compact: 14
        case .small: 12
        }
    }

    public var verticalPadding: Double {
        switch self {
        case .regular, .compact: 10
        case .small: 6
        }
    }

    public var minHeight: Double {
        switch self {
        case .regular, .compact: 44
        case .small: 34
        }
    }
}

/// Pure-Swift contrast and opacity parameters for `HaloGlassButtonStyle` so unit tests verify WCAG AA across surfaces.
public enum HaloButtonMetrics {
    public static func secondaryFillOpacity(dark: Bool) -> Double {
        dark ? 0.08 : 0.055
    }

    /// Faint on purpose: the system's bordered red tint left `Danger` text at 4.1:1 on its own fill.
    public static let destructiveFillOpacity = 0.06

    public static func secondaryForegroundOpacity(highContrast: Bool) -> Double {
        highContrast ? 1.0 : 0.80
    }

    public static func borderOpacity(role: HaloButtonRole, dark: Bool, highContrast: Bool) -> Double {
        if highContrast {
            return role == .primary ? 0.55 : 0.42
        }
        switch (role, dark) {
        case (.primary, false): return 0.16
        case (.primary, true): return 0.22
        case (.secondary, false): return 0.07
        case (.secondary, true): return 0.10
        case (.destructive, _): return 0
        }
    }
}

#if canImport(SwiftUI)
import SwiftUI

/// Tactile Liquid Glass capsule button system.
///
/// Primary actions float as native iOS 26 Liquid Glass capsules with crisp dark/light ink — matching Halo's floating
/// navigation pills and composer chrome without loud stock-blue fills. Secondary and completed actions sit in quiet
/// recessed capsules so visual hierarchy stays clear.
public struct HaloGlassButtonStyle: ButtonStyle {
    public let role: HaloButtonRole
    public let size: HaloButtonSize
    /// Off for a button that is part of a card's content: glass belongs to controls floating over it.
    public let usesGlass: Bool

    public init(role: HaloButtonRole = .primary, size: HaloButtonSize = .regular, usesGlass: Bool = true) {
        self.role = role
        self.size = size
        self.usesGlass = usesGlass
    }

    public func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, role: role, size: size, usesGlass: usesGlass)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let role: HaloButtonRole
        let size: HaloButtonSize
        let usesGlass: Bool

        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
        @Environment(\.haloReduceTransparencyOverride) private var overrideReduceTransparency
        @Environment(\.colorSchemeContrast) private var systemContrast
        @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
        @Environment(\.legibilityWeight) private var legibilityWeight

        private var contrast: ColorSchemeContrast {
            HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
        }

        private var reduceTransparency: Bool {
            HaloAccessibility.reduceTransparency(environment: systemReduceTransparency, override: overrideReduceTransparency)
        }

        private func foreground(highContrast: Bool) -> Color {
            switch role {
            case .primary: HaloColor.textPrimary
            case .secondary: HaloColor.textPrimary.opacity(HaloButtonMetrics.secondaryForegroundOpacity(highContrast: highContrast))
            case .destructive: HaloColor.danger
            }
        }

        var body: some View {
            let dark = colorScheme == .dark
            let highContrast = contrast == .increased
            let stroke = HaloAccessibility.strokeWidth(
                base: highContrast ? 1.0 : 0.75,
                contrast: contrast,
                legibilityWeight: legibilityWeight
            )
            let borderOpacity = HaloButtonMetrics.borderOpacity(role: role, dark: dark, highContrast: highContrast)

            let baseLabel = configuration.label
                .font(size == .small ? HaloTypography.meta.weight(.semibold) : HaloTypography.bodyEmphasis)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .foregroundStyle(foreground(highContrast: highContrast))
                .padding(.horizontal, size.horizontalPadding)
                .padding(.vertical, size.verticalPadding)
                .frame(minHeight: size.minHeight)
                .contentShape(Capsule())

            Group {
                switch role {
                case .primary:
                    if !usesGlass || reduceTransparency || highContrast {
                        baseLabel
                            .background(dark ? HaloColor.bgElevated : HaloColor.bgSecondary, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(HaloColor.textPrimary.opacity(borderOpacity), lineWidth: stroke)
                            }
                    } else {
                        baseLabel
                            .background(HaloColor.bgElevated.opacity(dark ? 0.72 : 0.88), in: Capsule())
                            .haloGlass(.regular.interactive(), in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(HaloColor.textPrimary.opacity(borderOpacity), lineWidth: stroke)
                            }
                            .shadow(
                                color: HaloColor.mediaBackdrop.opacity(dark ? 0.28 : 0.08),
                                radius: dark ? 8 : 6,
                                y: 2
                            )
                    }
                case .secondary:
                    baseLabel
                        .background(
                            HaloColor.textPrimary.opacity(HaloButtonMetrics.secondaryFillOpacity(dark: dark)),
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(HaloColor.textPrimary.opacity(borderOpacity), lineWidth: stroke)
                        }
                case .destructive:
                    baseLabel
                        .background(HaloColor.danger.opacity(HaloButtonMetrics.destructiveFillOpacity), in: Capsule())
                        .overlay {
                            if highContrast {
                                Capsule().strokeBorder(HaloColor.danger.opacity(borderOpacity), lineWidth: stroke)
                            }
                        }
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.42)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}

public extension ButtonStyle where Self == HaloGlassButtonStyle {
    /// Tactile Liquid Glass capsule for primary actions.
    static var haloPrimary: HaloGlassButtonStyle { HaloGlassButtonStyle(role: .primary, size: .regular) }
    /// Quiet recessed capsule for secondary or completed actions.
    static var haloSecondary: HaloGlassButtonStyle { HaloGlassButtonStyle(role: .secondary, size: .regular) }
    /// The primary capsule with a solid fill, for a button inside a card.
    static func haloPrimarySolid(_ size: HaloButtonSize) -> HaloGlassButtonStyle { HaloGlassButtonStyle(role: .primary, size: size, usesGlass: false) }
    /// Red-ink capsule for a destructive step.
    static func haloDestructive(_ size: HaloButtonSize) -> HaloGlassButtonStyle { HaloGlassButtonStyle(role: .destructive, size: size) }
    /// Tactile Liquid Glass capsule with explicit sizing.
    static func haloPrimary(_ size: HaloButtonSize) -> HaloGlassButtonStyle { HaloGlassButtonStyle(role: .primary, size: size) }
    /// Quiet recessed capsule with explicit sizing.
    static func haloSecondary(_ size: HaloButtonSize) -> HaloGlassButtonStyle { HaloGlassButtonStyle(role: .secondary, size: size) }
}

#Preview("HaloGlassButtonStyle — Light") {
    VStack(spacing: HaloSpacing.m) {
        Button { } label: { Label("Choose from Files", systemImage: "folder") }
            .buttonStyle(.haloPrimary)
        HStack(spacing: HaloSpacing.s) {
            Button { } label: { Label("My location", systemImage: "location.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.haloPrimary(.compact))
            Button { } label: { Label("Pinned place", systemImage: "mappin").frame(maxWidth: .infinity) }
                .buttonStyle(.haloSecondary(.compact))
        }
        Button { } label: { Label("See results", systemImage: "list.bullet") }
            .buttonStyle(.haloSecondary)
    }
    .padding()
    .background(HaloColor.bgSecondary)
}

#Preview("HaloGlassButtonStyle — Dark") {
    VStack(spacing: HaloSpacing.m) {
        Button { } label: { Label("Choose from Files", systemImage: "folder") }
            .buttonStyle(.haloPrimary)
        HStack(spacing: HaloSpacing.s) {
            Button { } label: { Label("My location", systemImage: "location.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.haloPrimary(.compact))
            Button { } label: { Label("Pinned place", systemImage: "mappin").frame(maxWidth: .infinity) }
                .buttonStyle(.haloSecondary(.compact))
        }
        Button { } label: { Label("See results", systemImage: "list.bullet") }
            .buttonStyle(.haloSecondary)
    }
    .padding()
    .background(HaloColor.bgSecondary)
    .preferredColorScheme(.dark)
}
#endif
