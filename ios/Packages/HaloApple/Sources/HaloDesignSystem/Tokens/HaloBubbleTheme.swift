import SwiftUI

/// The built-in colour pairs for message bubbles: what the person sends and what they receive. The raw value is what the
/// choice is stored as: never rename one.
///
/// Fills stay pale in Light and deep in Dark, so everything a bubble holds (text, links, quotes, polls, cards) keeps the ink it
/// was drawn for; both sides of a pair, and all pairs, hold text at WCAG AA (`HaloBubbleThemeTests`). In the tonal pairs the
/// received side is a whisper of the sent colour, so the sent side leads; the last three pair two hues of equal weight.
public enum HaloBubbleTheme: String, CaseIterable, Identifiable, Sendable {
    case halo, ocean, mint, rose, honey, slate, dusk, garden, sorbet

    public var id: String { rawValue }

    /// The sent and the received fill; `nil` for Halo's own colours, which come from the asset catalogue.
    public func fills(dark: Bool) -> (sent: FeatureIconTone.RGB, received: FeatureIconTone.RGB)? {
        switch (self, dark) {
        case (.halo, _): nil
        case (.ocean, false): (.hex(0xD3E6FF), .hex(0xF0F4F9))
        case (.ocean, true): (.hex(0x1E3A60), .hex(0x171D26))
        case (.mint, false): (.hex(0xCFEEDD), .hex(0xF0F5F2))
        case (.mint, true): (.hex(0x18402F), .hex(0x171F1B))
        case (.rose, false): (.hex(0xFFDCE5), .hex(0xF8F2F4))
        case (.rose, true): (.hex(0x54283A), .hex(0x221A1D))
        case (.honey, false): (.hex(0xFFE8BA), .hex(0xF7F4EC))
        case (.honey, true): (.hex(0x4A3814), .hex(0x211D16))
        case (.slate, false): (.hex(0xDAE1EB), .hex(0xF3F4F6))
        case (.slate, true): (.hex(0x333C4A), .hex(0x191C21))
        case (.dusk, false): (.hex(0xE2DBFF), .hex(0xFFEEDF))
        case (.dusk, true): (.hex(0x3A3066), .hex(0x35261B))
        case (.garden, false): (.hex(0xD5EFD3), .hex(0xFFF3D3))
        case (.garden, true): (.hex(0x1F4026), .hex(0x352C16))
        case (.sorbet, false): (.hex(0xFFDBE7), .hex(0xE1EFFF))
        case (.sorbet, true): (.hex(0x552A3E), .hex(0x1B2A40))
        }
    }

    public var title: String {
        switch self {
        case .halo: String(localized: "Halo", bundle: .module)
        case .ocean: String(localized: "Ocean", bundle: .module)
        case .mint: String(localized: "Mint", bundle: .module)
        case .rose: String(localized: "Rose", bundle: .module)
        case .honey: String(localized: "Honey", bundle: .module)
        case .slate: String(localized: "Slate", bundle: .module)
        case .dusk: String(localized: "Dusk", bundle: .module)
        case .garden: String(localized: "Garden", bundle: .module)
        case .sorbet: String(localized: "Sorbet", bundle: .module)
        }
    }
}

public extension EnvironmentValues {
    /// The message colours the person chose in Settings; set once at the app's root.
    @Entry var haloBubbleTheme = HaloBubbleTheme.halo
}

/// Continuous corner radii for a message bubble, flattening inner stacked corners within a sender run
/// and tucking a subtle tail corner on the final bubble.
public struct HaloBubbleCorners: Equatable, Sendable {
    public let topLeading: CGFloat
    public let bottomLeading: CGFloat
    public let bottomTrailing: CGFloat
    public let topTrailing: CGFloat

    public init(topLeading: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat, topTrailing: CGFloat) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }

    public init(uniform radius: CGFloat) {
        self.init(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius)
    }

    public static let uniform = HaloBubbleCorners(uniform: HaloRadius.bubble)

    public static func grouped(isOwn: Bool, continuesRun: Bool, endsRun: Bool) -> HaloBubbleCorners {
        let outer = HaloRadius.bubble
        let inner = HaloRadius.bubbleGrouped
        let tail = HaloRadius.bubbleTail
        if isOwn {
            return HaloBubbleCorners(
                topLeading: outer,
                bottomLeading: outer,
                bottomTrailing: endsRun ? tail : inner,
                topTrailing: continuesRun ? inner : outer
            )
        }
        return HaloBubbleCorners(
            topLeading: continuesRun ? inner : outer,
            bottomLeading: endsRun ? tail : inner,
            bottomTrailing: outer,
            topTrailing: outer
        )
    }

    public var hasRoundedCorners: Bool {
        topLeading > 0 || bottomLeading > 0 || bottomTrailing > 0 || topTrailing > 0
    }

    public var radii: RectangleCornerRadii {
        RectangleCornerRadii(
            topLeading: topLeading,
            bottomLeading: bottomLeading,
            bottomTrailing: bottomTrailing,
            topTrailing: topTrailing
        )
    }

    public var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: radii, style: .continuous)
    }
}

/// The fill of a message surface, in the chosen colours. Every surface that stands for a message uses it, so a poll, a voice
/// message and a text of one person always match.
public struct HaloBubbleFill: ShapeStyle {
    private let isOwn: Bool

    public init(isOwn: Bool) { self.isOwn = isOwn }

    public func resolve(in environment: EnvironmentValues) -> Color {
        guard let fills = environment.haloBubbleTheme.fills(dark: environment.colorScheme == .dark) else {
            if !isOwn && environment.hasRoomBackdrop && environment.colorScheme == .light {
                return HaloColor.bgPrimary
            }
            if environment.haloPaper { return isOwn ? HaloColor.paperOwnCard : HaloColor.paperCard }
            return isOwn ? HaloColor.bubbleOwn : HaloColor.bubbleOther
        }
        let fill = isOwn ? fills.sent : fills.received
        return Color(.sRGB, red: fill.r, green: fill.g, blue: fill.b)
    }
}
