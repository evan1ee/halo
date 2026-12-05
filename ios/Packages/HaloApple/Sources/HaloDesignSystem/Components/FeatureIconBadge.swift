import Foundation

/// Soft semantic tint palette for Halo feature icons (`FeatureIconBadge`), matching the tonal weight of `AvatarTint`
/// so feature rows and composer tiles sit calmly beside letter avatars while staying distinct by colour and squircle shape.
///
/// Every `(background, foreground)` pair meets WCAG AA (>= 4.5:1) in Light and Dark mode, and WCAG AAA (>= 7.0:1) under
/// Increase Contrast (`FeatureIconBadgeTests`).
public enum FeatureIconTone: String, CaseIterable, Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public let r: Double
        public let g: Double
        public let b: Double

        public init(r: Double, g: Double, b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }

        static func hex(_ value: UInt32) -> RGB {
            RGB(
                r: Double((value >> 16) & 0xFF) / 255,
                g: Double((value >> 8) & 0xFF) / 255,
                b: Double(value & 0xFF) / 255
            )
        }
    }

    case blue
    case rose
    case violet
    case amber
    case indigo
    case orange
    case teal
    case green

    public func background(dark: Bool) -> RGB {
        switch (self, dark) {
        case (.blue, false): .hex(0xE6F0FF)
        case (.blue, true): .hex(0x1D2C44)
        case (.rose, false): .hex(0xFFE8EC)
        case (.rose, true): .hex(0x3E1F29)
        case (.violet, false): .hex(0xEEEAFF)
        case (.violet, true): .hex(0x2A2545)
        case (.amber, false): .hex(0xFFF1D6)
        case (.amber, true): .hex(0x3C2D17)
        case (.indigo, false): .hex(0xE8ECFF)
        case (.indigo, true): .hex(0x232847)
        case (.orange, false): .hex(0xFFEAD9)
        case (.orange, true): .hex(0x3F271A)
        case (.teal, false): .hex(0xE2F6F2)
        case (.teal, true): .hex(0x183333)
        case (.green, false): .hex(0xE5F7EA)
        case (.green, true): .hex(0x193323)
        }
    }

    public func foreground(dark: Bool, highContrast: Bool = false) -> RGB {
        switch (self, dark, highContrast) {
        case (.blue, false, false): .hex(0x1957C9)
        case (.blue, false, true): .hex(0x0F3D99)
        case (.blue, true, false): .hex(0x82B8FF)
        case (.blue, true, true): .hex(0xA8CEFF)

        case (.rose, false, false): .hex(0xBD2245)
        case (.rose, false, true): .hex(0x8F1431)
        case (.rose, true, false): .hex(0xFF8DA4)
        case (.rose, true, true): .hex(0xFFB0C0)

        case (.violet, false, false): .hex(0x5240D4)
        case (.violet, false, true): .hex(0x3A2BA6)
        case (.violet, true, false): .hex(0xB9ADFF)
        case (.violet, true, true): .hex(0xD1C8FF)

        case (.amber, false, false): .hex(0x8F5400)
        case (.amber, false, true): .hex(0x693D00)
        case (.amber, true, false): .hex(0xFFCB66)
        case (.amber, true, true): .hex(0xFFDC94)

        case (.indigo, false, false): .hex(0x3245C2)
        case (.indigo, false, true): .hex(0x202E94)
        case (.indigo, true, false): .hex(0x9EAEFF)
        case (.indigo, true, true): .hex(0xC0CAFF)

        case (.orange, false, false): .hex(0xB34007)
        case (.orange, false, true): .hex(0x852D00)
        case (.orange, true, false): .hex(0xFFA86B)
        case (.orange, true, true): .hex(0xFFC499)

        case (.teal, false, false): .hex(0x0D6B63)
        case (.teal, false, true): .hex(0x074D47)
        case (.teal, true, false): .hex(0x66E3D6)
        case (.teal, true, true): .hex(0x96F0E7)

        case (.green, false, false): .hex(0x186E32)
        case (.green, false, true): .hex(0x0E4F22)
        case (.green, true, false): .hex(0x72E699)
        case (.green, true, true): .hex(0xA1F2BC)
        }
    }
}

/// The glyph rendered inside a `FeatureIconBadge`.
public enum FeatureIconGlyph: Equatable, Sendable {
    /// An SF Symbol rendered with hierarchical style.
    case system(String)
    /// Halo's 6-spoke prize-wheel glyph (replaces `chart.pie.fill`).
    case luckyWheel
}

#if canImport(SwiftUI)
import SwiftUI

public extension FeatureIconTone {
    func backgroundColor(dark: Bool) -> Color {
        let rgb = background(dark: dark)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    func foregroundColor(dark: Bool, highContrast: Bool = false) -> Color {
        let rgb = foreground(dark: dark, highContrast: highContrast)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b)
    }
}

/// A crisp 6-spoke prize-wheel symbol that scales cleanly in feature badges and chat card headers.
public struct LuckyWheelSymbol: View {
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    public init() {}

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let stroke = HaloAccessibility.strokeWidth(
                base: max(1.25, side * 0.085),
                contrast: contrast,
                legibilityWeight: legibilityWeight
            )
            let radius = max(1, (side - stroke) / 2)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let hub = max(2.2, side * 0.22)

            ZStack {
                Path { path in
                    path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    for angleDegrees in [0.0, 60.0, 120.0] {
                        let radians = angleDegrees * .pi / 180
                        let dx = cos(radians) * radius
                        let dy = sin(radians) * radius
                        path.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
                        path.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
                    }
                }
                .stroke(style: StrokeStyle(lineWidth: stroke, lineCap: .round))

                Circle()
                    .frame(width: hub, height: hub)
                    .position(center)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A soft-tinted continuous squircle holding a feature glyph (`DESIGN_SYSTEM.md` §7).
///
/// Used for preset utility rows in Chats (`52 pt`) and interactive feature tiles in the composer's More panel (`36 pt` and `28 pt`).
/// Keeping feature icons in tinted squircles separates them cleanly from circular chat/person avatars while matching `AvatarTint`'s calm weight.
public struct FeatureIconBadge: View {
    private let glyph: FeatureIconGlyph
    private let tone: FeatureIconTone
    private let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    public init(_ glyph: FeatureIconGlyph, tone: FeatureIconTone, size: CGFloat = 52) {
        self.glyph = glyph
        self.tone = tone
        self.size = size
    }

    public init(systemName: String, tone: FeatureIconTone, size: CGFloat = 52) {
        self.init(.system(systemName), tone: tone, size: size)
    }

    /// Continuous squircle radius proportional to badge size (~27%, matching iOS icon proportions).
    public static func cornerRadius(for size: CGFloat) -> CGFloat {
        (size * 0.27).rounded(.toNearestOrAwayFromZero)
    }

    /// Glyph point size proportional to badge size (controls SF Symbol optical stroke weight).
    public static func symbolPointSize(for size: CGFloat) -> CGFloat {
        (size * 0.43).rounded(.toNearestOrAwayFromZero)
    }

    /// Fixed square optical box for the glyph inside the squircle (~50% of badge size) so narrow, tall, and wide
    /// SF Symbols share the exact same visual footprint across every row and grid tile.
    public static func glyphBoxSize(for size: CGFloat) -> CGFloat {
        (size * 0.50).rounded(.toNearestOrAwayFromZero)
    }

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let radius = Self.cornerRadius(for: size)
        let glyphBox = Self.glyphBoxSize(for: size)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let foreground = tone.foregroundColor(dark: dark, highContrast: highContrast)

        ZStack {
            shape.fill(tone.backgroundColor(dark: dark))
            switch glyph {
            case .system(let name):
                Image(systemName: name)
                    .resizable()
                    .scaledToFit()
                    .font(.system(size: Self.symbolPointSize(for: size), weight: .semibold))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(foreground)
                    .frame(width: glyphBox, height: glyphBox)
            case .luckyWheel:
                LuckyWheelSymbol()
                    .foregroundStyle(foreground)
                    .frame(width: glyphBox, height: glyphBox)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if highContrast {
                shape.strokeBorder(
                    foreground.opacity(HaloAccessibility.borderOpacity(base: 0.35, contrast: contrast)),
                    lineWidth: HaloAccessibility.strokeWidth(base: 1, contrast: contrast, legibilityWeight: legibilityWeight)
                )
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("FeatureIconBadge — Light") {
    VStack(spacing: HaloSpacing.m) {
        HStack(spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: "photo.on.rectangle.angled", tone: .blue, size: 52)
            FeatureIconBadge(systemName: "heart.text.square", tone: .rose, size: 52)
            FeatureIconBadge(systemName: "giftcard", tone: .violet, size: 52)
            FeatureIconBadge(systemName: "circle.hexagongrid.fill", tone: .amber, size: 52)
        }
        HStack(spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: "die.face.5.fill", tone: .indigo, size: 36)
            FeatureIconBadge(.luckyWheel, tone: .orange, size: 36)
            FeatureIconBadge(systemName: "checklist", tone: .teal, size: 28)
            FeatureIconBadge(systemName: "dollarsign.circle", tone: .green, size: 28)
            FeatureIconBadge(systemName: "chart.bar.xaxis", tone: .blue, size: 28)
        }
    }
    .padding()
}

#Preview("FeatureIconBadge — Dark") {
    VStack(spacing: HaloSpacing.m) {
        HStack(spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: "photo.on.rectangle.angled", tone: .blue, size: 52)
            FeatureIconBadge(systemName: "heart.text.square", tone: .rose, size: 52)
            FeatureIconBadge(systemName: "giftcard", tone: .violet, size: 52)
            FeatureIconBadge(systemName: "circle.hexagongrid.fill", tone: .amber, size: 52)
        }
        HStack(spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: "die.face.5.fill", tone: .indigo, size: 36)
            FeatureIconBadge(.luckyWheel, tone: .orange, size: 36)
            FeatureIconBadge(systemName: "checklist", tone: .teal, size: 28)
            FeatureIconBadge(systemName: "dollarsign.circle", tone: .green, size: 28)
            FeatureIconBadge(systemName: "chart.bar.xaxis", tone: .blue, size: 28)
        }
    }
    .padding()
    .background(HaloColor.bgPrimary)
    .preferredColorScheme(.dark)
}
#endif
