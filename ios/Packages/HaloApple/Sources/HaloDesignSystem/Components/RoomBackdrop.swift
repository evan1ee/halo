import SwiftUI

/// The built-in backgrounds for a chat. The raw value is what a person's choice is stored as: never rename one.
///
/// Every colour stop — and its tinted motif overlay at `patternOpacity(dark:)` — keeps `HaloColor.textSecondary` at
/// WCAG AA (>= 4.5:1), because timestamps and sender names sit directly on scenes without boxes (`RoomBackdropTests`).
public enum RoomBackdropScene: String, CaseIterable, Identifiable, Sendable {
    case dawn, lagoon, meadow, lavender, sand, blossom, graphite, starlight, paper, aurora, doodle, terracotta

    public enum Category: String, CaseIterable, Identifiable, Sendable {
        case atmosphere, textured, illustrated

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .atmosphere: String(localized: "Atmosphere", bundle: .module)
            case .textured: String(localized: "Textured", bundle: .module)
            case .illustrated: String(localized: "Illustrated", bundle: .module)
            }
        }
    }

    public var id: String { rawValue }

    public var category: Category {
        switch self {
        case .dawn, .lagoon, .aurora, .terracotta: .atmosphere
        case .meadow, .lavender, .sand, .graphite, .paper: .textured
        case .blossom, .starlight, .doodle: .illustrated
        }
    }

    public var suggestedBubbleTheme: HaloBubbleTheme {
        switch self {
        case .dawn: .rose
        case .lagoon: .ocean
        case .meadow: .mint
        case .lavender: .dusk
        case .sand: .honey
        case .blossom: .sorbet
        case .graphite: .slate
        case .starlight: .halo
        case .paper: .slate
        case .aurora: .mint
        case .doodle: .halo
        case .terracotta: .honey
        }
    }

    /// Off-center focal point for the 3×3 `MeshGradient`, adding calm editorial movement while staying inside the safe interior.
    var meshCenter: SIMD2<Float> {
        switch self {
        case .dawn: [0.64, 0.36]
        case .lagoon: [0.42, 0.56]
        case .meadow: [0.44, 0.54]
        case .lavender: [0.58, 0.42]
        case .sand: [0.56, 0.48]
        case .blossom: [0.60, 0.38]
        case .graphite: [0.38, 0.44]
        case .starlight: [0.62, 0.34]
        case .paper: [0.46, 0.42]
        case .aurora: [0.36, 0.38]
        case .doodle: [0.46, 0.52]
        case .terracotta: [0.60, 0.44]
        }
    }

    var motif: RoomBackdropMotif {
        switch self {
        case .dawn: .sunbeams
        case .lagoon: .tide
        case .meadow: .botanical
        case .lavender: .ripples
        case .sand: .dunes
        case .blossom: .petals
        case .graphite: .linen
        case .starlight: .constellation
        case .paper: .paper
        case .aurora: .aurora
        case .doodle: .doodles
        case .terracotta: .arches
        }
    }

    /// Four atmospheric corner colours: top-leading, center/bottom-trailing, bottom-leading, top-trailing.
    public func colors(dark: Bool) -> [FeatureIconTone.RGB] {
        switch (self, dark) {
        case (.dawn, false): [.hex(0xFFE6D8), .hex(0xFFE2EC), .hex(0xE4E8FF), .hex(0xFFF2DF)]
        case (.dawn, true): [.hex(0x341F2B), .hex(0x251D3A), .hex(0x151B34), .hex(0x382324)]
        case (.lagoon, false): [.hex(0xD6F3F6), .hex(0xD5ECFC), .hex(0xE0E9FF), .hex(0xD9F5EE)]
        case (.lagoon, true): [.hex(0x0B2B33), .hex(0x0E243B), .hex(0x121C36), .hex(0x0D2E2E)]
        case (.meadow, false): [.hex(0xE7F4D8), .hex(0xD9F1E0), .hex(0xD6EFEA), .hex(0xEEF6E1)]
        case (.meadow, true): [.hex(0x1E2B17), .hex(0x142B20), .hex(0x0F2729), .hex(0x222E1E)]
        case (.lavender, false): [.hex(0xEFE5FF), .hex(0xE6E4FF), .hex(0xDFEAFF), .hex(0xF6EBFF)]
        case (.lavender, true): [.hex(0x2A1E40), .hex(0x212040), .hex(0x17213B), .hex(0x301E3D)]
        case (.sand, false): [.hex(0xFAF0DD), .hex(0xF7E9D3), .hex(0xF6E4D8), .hex(0xFCF5E8)]
        case (.sand, true): [.hex(0x2E2518), .hex(0x302219), .hex(0x2C1E1B), .hex(0x272118)]
        case (.blossom, false): [.hex(0xFFE7F0), .hex(0xFDE2EF), .hex(0xF3E4FA), .hex(0xFFF0F5)]
        case (.blossom, true): [.hex(0x361C2B), .hex(0x301B33), .hex(0x241C38), .hex(0x382028)]
        case (.graphite, false): [.hex(0xECEEF2), .hex(0xE4E7EE), .hex(0xE3E7EE), .hex(0xF1F3F6)]
        case (.graphite, true): [.hex(0x24272E), .hex(0x1C1F26), .hex(0x16181E), .hex(0x282C34)]
        case (.starlight, false): [.hex(0xE1E8FC), .hex(0xE2E3FA), .hex(0xECE5F9), .hex(0xDAE8FA)]
        case (.starlight, true): [.hex(0x0D132B), .hex(0x131433), .hex(0x1F1638), .hex(0x0B172E)]
        case (.paper, false): [.hex(0xF7F4ED), .hex(0xF2EEE4), .hex(0xF5F1E9), .hex(0xFAF7F1)]
        case (.paper, true): [.hex(0x1E1D1B), .hex(0x191816), .hex(0x1C1B19), .hex(0x22201D)]
        case (.aurora, false): [.hex(0xDAF5EC), .hex(0xDCF0FD), .hex(0xEAE6FF), .hex(0xE2F7E9)]
        case (.aurora, true): [.hex(0x0C292A), .hex(0x102038), .hex(0x22183B), .hex(0x0D2B22)]
        case (.doodle, false): [.hex(0xECF0F6), .hex(0xE7ECF5), .hex(0xEEF0F7), .hex(0xE9EEF4)]
        case (.doodle, true): [.hex(0x161A24), .hex(0x141926), .hex(0x191826), .hex(0x151D26)]
        case (.terracotta, false): [.hex(0xFCE5D8), .hex(0xFADFD8), .hex(0xF8E6DF), .hex(0xFDECE0)]
        case (.terracotta, true): [.hex(0x331E18), .hex(0x361C20), .hex(0x2B1B1B), .hex(0x2E2017)]
        }
    }

    /// Scene-harmonized ink for the subtle motif overlay.
    public func patternInk(dark: Bool) -> FeatureIconTone.RGB {
        switch (self, dark) {
        case (.dawn, false): .hex(0x8A4E3B)
        case (.dawn, true): .hex(0xF5D1C4)
        case (.lagoon, false): .hex(0x1F6A78)
        case (.lagoon, true): .hex(0xA8E2EA)
        case (.meadow, false): .hex(0x3D6E48)
        case (.meadow, true): .hex(0xB8E0C0)
        case (.lavender, false): .hex(0x5E4B9A)
        case (.lavender, true): .hex(0xD0C2F7)
        case (.sand, false): .hex(0x87633E)
        case (.sand, true): .hex(0xE3CAA6)
        case (.blossom, false): .hex(0x9E4B6E)
        case (.blossom, true): .hex(0xF4C2D7)
        case (.graphite, false): .hex(0x4E586B)
        case (.graphite, true): .hex(0xC7CEDB)
        case (.starlight, false): .hex(0x44559A)
        case (.starlight, true): .hex(0xC3D1F7)
        case (.paper, false): .hex(0x7A705C)
        case (.paper, true): .hex(0xD8D1C2)
        case (.aurora, false): .hex(0x296E67)
        case (.aurora, true): .hex(0xADE5D8)
        case (.doodle, false): .hex(0x4F607A)
        case (.doodle, true): .hex(0xBFC9DC)
        case (.terracotta, false): .hex(0x96503C)
        case (.terracotta, true): .hex(0xEBC1B2)
        }
    }

    /// How strongly the tinted motif is laid over the colours (pinned to WCAG AA by `RoomBackdropTests`).
    static func patternOpacity(dark: Bool) -> Double { dark ? 0.08 : 0.06 }

    public var title: String {
        switch self {
        case .dawn: String(localized: "Dawn", bundle: .module)
        case .lagoon: String(localized: "Lagoon", bundle: .module)
        case .meadow: String(localized: "Meadow", bundle: .module)
        case .lavender: String(localized: "Lavender", bundle: .module)
        case .sand: String(localized: "Sand", bundle: .module)
        case .blossom: String(localized: "Blossom", bundle: .module)
        case .graphite: String(localized: "Graphite", bundle: .module)
        case .starlight: String(localized: "Starlight", bundle: .module)
        case .paper: String(localized: "Warm paper", bundle: .module)
        case .aurora: String(localized: "Aurora", bundle: .module)
        case .doodle: String(localized: "Halo doodles", bundle: .module)
        case .terracotta: String(localized: "Terracotta", bundle: .module)
        }
    }
}

/// Distinguishes plain, WCAG-verified scenes, rich graphic artwork, and arbitrary user photos so chrome adapts honestly.
public enum RoomBackdropKind: Equatable, Sendable {
    case none
    case scene
    case graphic
    case photo
}

/// What lies behind a chat's messages; no value is the plain background.
public enum RoomBackdrop: Equatable, Hashable, Sendable {
    /// Visual tuning applied over a user's photo wallpaper.
    public struct PhotoStyle: Equatable, Hashable, Sendable {
        public static let blurRange: ClosedRange<Double> = 0...24
        public static let dimRange: ClosedRange<Double> = 0...0.65

        public var blur: Double
        public var dim: Double
        public var autoDimInDarkMode: Bool

        public static let `default` = PhotoStyle()

        public init(blur: Double = 0, dim: Double = 0.12, autoDimInDarkMode: Bool = true) {
            self.blur = blur.isFinite ? min(max(blur, Self.blurRange.lowerBound), Self.blurRange.upperBound) : 0
            self.dim = dim.isFinite ? min(max(dim, Self.dimRange.lowerBound), Self.dimRange.upperBound) : 0.12
            self.autoDimInDarkMode = autoDimInDarkMode
        }

        /// The effective veil opacity drawn in `HaloColor.bgPrimary` over the photo.
        public func effectiveVeilOpacity(dark: Bool, increasedContrast: Bool) -> Double {
            if increasedContrast { return max(dim, 0.5) }
            if dark && autoDimInDarkMode { return min(Self.dimRange.upperBound, max(dim, 0.34)) }
            return dim
        }
    }

    case scene(RoomBackdropScene, showsPattern: Bool = true)
    case graphic(RoomBackdropGraphic, style: RoomBackdropGraphicStyle = .default)
    case photo(URL, style: PhotoStyle = .default)

    public var kind: RoomBackdropKind {
        switch self {
        case .scene: .scene
        case .graphic: .graphic
        case .photo: .photo
        }
    }
}

/// Draws a backdrop to fill the space it is offered; it never asks for more, so a photo's shape can't move the layout.
public struct RoomBackdropView: View {
    private let backdrop: RoomBackdrop
    private let maxPixel: Int
    private let tileScale: CGFloat

    public init(_ backdrop: RoomBackdrop, maxPixel: Int = 2048, tileScale: CGFloat = 1) {
        self.backdrop = backdrop
        self.maxPixel = maxPixel
        self.tileScale = tileScale
    }

    public var body: some View {
        Group {
            switch backdrop {
            case .scene(let scene, let showsPattern):
                SceneBackdrop(scene: scene, showsPattern: showsPattern)
            case .graphic(let graphic, let style):
                GraphicBackdrop(graphic: graphic, style: style, tileScale: tileScale)
            case .photo(let url, let style):
                PhotoBackdrop(url: url, style: style, maxPixel: maxPixel).id(url)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SceneBackdrop: View {
    let scene: RoomBackdropScene
    let showsPattern: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let palette = scene.colors(dark: dark).map { Color(.sRGB, red: $0.r, green: $0.g, blue: $0.b) }
        let c0 = palette[0], c1 = palette[1], c2 = palette[2], c3 = palette[3]
        let ink = scene.patternInk(dark: dark)
        let inkColor = Color(.sRGB, red: ink.r, green: ink.g, blue: ink.b)
        let center = scene.meshCenter

        // Asymmetric 3×3 mesh keeps every interpolated pixel inside the convex hull of the WCAG-verified stops.
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0.0, 0.0], [center.x, 0.0], [1.0, 0.0],
                [0.0, center.y], center, [1.0, center.y],
                [0.0, 1.0], [center.x, 1.0], [1.0, 1.0],
            ],
            colors: [
                c0, c3, c3,
                c2, c1, c1,
                c2, c2, c1,
            ]
        )
        .overlay {
            if showsPattern {
                Canvas { context, size in
                    RoomBackdropPatterns.draw(
                        scene.motif, in: &context, size: size,
                        color: inkColor.opacity(RoomBackdropScene.patternOpacity(dark: dark)))
                }
            }
        }
    }
}

private struct PhotoBackdrop: View {
    let url: URL
    let style: RoomBackdrop.PhotoStyle
    let maxPixel: Int
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    #if canImport(UIKit)
    @State private var image: UIImage?
    #endif

    init(url: URL, style: RoomBackdrop.PhotoStyle, maxPixel: Int) {
        self.url = url
        self.style = style
        self.maxPixel = maxPixel
        #if canImport(UIKit)
        _image = State(initialValue: ImagePipeline.cached(fileURL: url, maxPixel: maxPixel))
        #endif
    }

    var body: some View {
        HaloColor.bgPrimary
            #if canImport(UIKit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(style.blur > 0 ? 1.08 : 1)
                        .blur(radius: style.blur)
                }
            }
            .task(id: url) {
                if image == nil { image = await ImagePipeline.decode(fileURL: url, maxPixel: maxPixel) }
            }
            #endif
            // Calms busy or bright pictures with the user's chosen dim veil (plus automatic dark-mode protection).
            .overlay {
                HaloColor.bgPrimary.opacity(
                    style.effectiveVeilOpacity(dark: colorScheme == .dark, increasedContrast: contrast == .increased))
            }
            .clipped()
    }
}

public extension EnvironmentValues {
    /// Whether this chat has any backdrop (scene or photo).
    @Entry var hasRoomBackdrop = false
    /// Distinguishes plain, WCAG-verified scenes, and arbitrary user photos so chrome avoids unnecessary boxes on scenes.
    @Entry var roomBackdropKind = RoomBackdropKind.none
}

private func resolvedBackdropKind(kind: RoomBackdropKind, hasBackdrop: Bool) -> RoomBackdropKind {
    kind != .none ? kind : (hasBackdrop ? .photo : .none)
}

public extension View {
    /// Puts `backdrop` behind a chat. Always the same view structure, so choosing one never rebuilds the message list.
    func haloRoomBackdrop(_ backdrop: RoomBackdrop?) -> some View {
        background {
            if let backdrop { RoomBackdropView(backdrop).ignoresSafeArea() }
        }
    }

    /// Sets both `roomBackdropKind` and `hasRoomBackdrop` for the chat content and preview surfaces.
    func haloRoomBackdropEnvironment(_ backdrop: RoomBackdrop?) -> some View {
        environment(\.roomBackdropKind, backdrop?.kind ?? .none)
            .environment(\.hasRoomBackdrop, backdrop != nil)
    }

    /// A protective surface for bare text drawn directly on the chat's background.
    ///
    /// On verified scenes it draws nothing (avoiding boxy white rectangles); on photos it draws a translucent
    /// `BgPrimary` pill so `HaloColor.textSecondary` stays readable over any picture. It never changes the layout.
    func haloBackdropChip(cornerRadius: CGFloat = HaloRadius.small) -> some View {
        modifier(BackdropChipModifier(cornerRadius: cornerRadius))
    }

    /// A subtle frosted capsule for floating date dividers (`Today`, `Yesterday`) over any backdrop.
    /// Never changes layout size.
    func haloBackdropPill() -> some View {
        modifier(BackdropPillModifier())
    }

    /// An opaque base under a message surface whose fill is translucent (an own bubble is a 14% tint): on a backdrop it keeps
    /// the colour it has on the plain background instead of letting a picture through its text. A fine hairline keeps a bubble's
    /// edge calm and crisp, strengthening under Increase Contrast.
    func haloBackdropBase(cornerRadius: CGFloat, when isNeeded: Bool = true) -> some View {
        modifier(BackdropBaseModifier(corners: HaloBubbleCorners(uniform: cornerRadius), isNeeded: isNeeded))
    }

    /// `haloBackdropBase` using grouped continuous bubble corners.
    func haloBackdropBase(corners: HaloBubbleCorners, when isNeeded: Bool = true) -> some View {
        modifier(BackdropBaseModifier(corners: corners, isNeeded: isNeeded))
    }

    /// `haloBackdropChip` for text in the system's secondary style, which is too faint for a coloured background.
    func haloBackdropCaption() -> some View { modifier(BackdropCaptionModifier()) }
}

public extension View {
    /// The message field's glass. Over a backdrop it is tinted with the screen's own colour, or its placeholder would drown in a
    /// dark picture.
    func haloComposerGlass(cornerRadius: CGFloat, interactive: Bool) -> some View {
        modifier(ComposerGlassModifier(cornerRadius: cornerRadius, interactive: interactive))
    }
}

private struct ComposerGlassModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.haloPaper) private var paper
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.haloGlassFallback) private var fallback
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.haloReduceTransparencyOverride) private var overrideReduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        let contrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
        let opaque = fallback
            || HaloAccessibility.reduceTransparency(environment: systemReduceTransparency, override: overrideReduceTransparency)
            || contrast == .increased
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if opaque {
            content
                .background(HaloColor.bgElevated, in: shape)
                .overlay {
                    shape.strokeBorder(
                        HaloColor.textSecondary.opacity(HaloAccessibility.borderOpacity(base: 0.25, contrast: contrast)),
                        lineWidth: HaloAccessibility.strokeWidth(base: 0.75, contrast: contrast, legibilityWeight: legibilityWeight)
                    )
                }
        } else if paper && !hasBackdrop {
            // Glass on white paper is white only while the window is active: macOS draws it grey in a window behind others.
            content
                .background { shape.fill(HaloColor.bgElevated).shadow(color: HaloColor.paperOwn.opacity(0.10), radius: 8, y: 2) }
                .overlay { shape.strokeBorder(HaloColor.paperOwnCard) }
        } else {
            let tintOpacity = colorScheme == .dark ? 0.50 : 0.46
            content.glassEffect(
                .regular.tint(hasBackdrop ? HaloColor.bgPrimary.opacity(tintOpacity) : nil).interactive(interactive),
                in: shape)
        }
    }
}

/// The chip's strength, public so a test can pin its contrast over a black and a white picture.
public enum RoomBackdropChip {
    public static let opacity = 0.88
    public static let scenePillOpacity = 0.72
    /// Smoked translucent capsule opacity behind white date-divider text (clears WCAG AA >= 4.5:1 even over white).
    public static let smokedPillOpacity = 0.60

    /// Frosted micro-capsule fill opacity over graphic and scenic wallpapers (keeps `TextSecondary` at WCAG AA >= 4.5:1).
    public static func graphicOpacity(dark: Bool) -> Double { dark ? 0.84 : 0.82 }
}

private struct BackdropChipModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let effective = resolvedBackdropKind(kind: kind, hasBackdrop: hasBackdrop)
        let opaque = reduceTransparency || contrast == .increased
        let fillOpacity = opaque
            ? 1.0
            : (effective == .graphic ? RoomBackdropChip.graphicOpacity(dark: colorScheme == .dark) : RoomBackdropChip.opacity)
        content.background {
            if effective == .photo || effective == .graphic {
                Capsule()
                    .fill(opaque ? AnyShapeStyle(HaloColor.bgPrimary) : AnyShapeStyle(.ultraThinMaterial))
                    .overlay {
                        Capsule().fill(HaloColor.bgPrimary.opacity(fillOpacity))
                    }
                    .overlay {
                        Capsule().strokeBorder(HaloColor.textSecondary.opacity(contrast == .increased ? 0.35 : 0.14), lineWidth: 0.5)
                    }
                    .padding(.horizontal, -HaloSpacing.s)
                    .padding(.vertical, -1.5)
            }
        }
    }
}

private struct BackdropPillModifier: ViewModifier {
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let effective = resolvedBackdropKind(kind: kind, hasBackdrop: hasBackdrop)
        let opaque = reduceTransparency || contrast == .increased
        let usesSmokedGlass = !opaque && (effective == .photo || effective == .graphic)
        let opacity: Double = opaque ? 1 : ((effective == .photo || effective == .graphic) ? RoomBackdropChip.opacity : RoomBackdropChip.scenePillOpacity)
        content
            .foregroundStyle(
                usesSmokedGlass
                    ? AnyShapeStyle(HaloColor.mediaOverlayForeground)
                    : (effective == .none ? AnyShapeStyle(.secondary) : AnyShapeStyle(HaloColor.textSecondary))
            )
            .background {
                if usesSmokedGlass {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Capsule().fill(HaloColor.mediaBackdrop.opacity(RoomBackdropChip.smokedPillOpacity))
                        }
                        .overlay {
                            Capsule().strokeBorder(HaloColor.mediaOverlayForeground.opacity(0.16), lineWidth: 0.5)
                        }
                        .padding(.horizontal, -HaloSpacing.s)
                        .padding(.vertical, -HaloSpacing.xxs)
                } else if effective != .none {
                    Capsule()
                        .fill(HaloColor.bgPrimary.opacity(opacity))
                        .overlay {
                            Capsule().strokeBorder(HaloColor.textSecondary.opacity(contrast == .increased ? 0.35 : 0.14), lineWidth: 0.5)
                        }
                        .padding(.horizontal, -HaloSpacing.s)
                        .padding(.vertical, -HaloSpacing.xxs)
                }
            }
    }
}

private struct BackdropBaseModifier: ViewModifier {
    let corners: HaloBubbleCorners
    let isNeeded: Bool
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        let effective = resolvedBackdropKind(kind: kind, hasBackdrop: hasBackdrop)
        let contrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
        let highContrast = contrast == .increased
        let dark = colorScheme == .dark
        let strokeColor: Color = highContrast
            ? HaloColor.textSecondary.opacity(0.45)
            : (dark ? HaloColor.mediaOverlayForeground.opacity(0.11) : HaloColor.textPrimary.opacity(0.08))
        let strokeWidth: CGFloat = highContrast
            ? HaloAccessibility.strokeWidth(base: 1, contrast: contrast, legibilityWeight: legibilityWeight)
            : 0.5

        content.background {
            if effective != .none, isNeeded {
                corners.shape
                    .fill(HaloColor.bgPrimary)
                    .shadow(
                        color: (!dark && corners.hasRoundedCorners) ? HaloColor.mediaBackdrop.opacity(0.08) : .clear,
                        radius: 3.5, x: 0, y: 1.5
                    )
            }
        }
        // Above the fill: an opaque message colour would cover a line drawn on the base. Square bases sit inside a clipped card.
        .overlay {
            if effective != .none, isNeeded, corners.hasRoundedCorners {
                corners.shape
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct BackdropCaptionModifier: ViewModifier {
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    func body(content: Content) -> some View {
        let effective = resolvedBackdropKind(kind: kind, hasBackdrop: hasBackdrop)
        content
            .foregroundStyle(effective != .none ? AnyShapeStyle(HaloColor.textSecondary) : AnyShapeStyle(.secondary))
            .haloBackdropChip()
    }
}
