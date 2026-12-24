import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Rich 4-color palettes designed for graphic chat wallpapers (used directly in Light/Tinted Dark and
/// masked inside pattern strokes for OLED Luminous Ink in Dark Mode).
public enum RoomBackdropPalette: String, CaseIterable, Identifiable, Sendable {
    case meadow, iris, cafe, eucalyptus, azure, sakura, sunset, slate

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .meadow: String(localized: "Meadow sage", bundle: .module)
        case .iris: String(localized: "Twilight iris", bundle: .module)
        case .cafe: String(localized: "Warm café", bundle: .module)
        case .eucalyptus: String(localized: "Botanical mist", bundle: .module)
        case .azure: String(localized: "Coastal azure", bundle: .module)
        case .sakura: String(localized: "Sakura blush", bundle: .module)
        case .sunset: String(localized: "Sunset coral", bundle: .module)
        case .slate: String(localized: "Nordic slate", bundle: .module)
        }
    }

    public func lightColors() -> [FeatureIconTone.RGB] {
        switch self {
        case .meadow: [.hex(0xC6E4B4), .hex(0x94CFB1), .hex(0xE7E9AE), .hex(0x8DC6B8)]
        case .iris: [.hex(0xB7C8F5), .hex(0xC7B8F0), .hex(0x9EC4EC), .hex(0xDBC2F5)]
        case .cafe: [.hex(0xF5DEB8), .hex(0xEFC6AA), .hex(0xE5CBA5), .hex(0xF7E2C6)]
        case .eucalyptus: [.hex(0xCBE4BE), .hex(0xA8D8C2), .hex(0xD8E7BC), .hex(0x98CEBE)]
        case .azure: [.hex(0xA8DCF2), .hex(0x8FC4EE), .hex(0xBCE6E0), .hex(0xCFE1F7)]
        case .sakura: [.hex(0xF8CBD9), .hex(0xFAD4C3), .hex(0xE6C5F2), .hex(0xFDE0E6)]
        case .sunset: [.hex(0xFBC8AE), .hex(0xF5B5C8), .hex(0xFDE0B2), .hex(0xE5BCF0)]
        case .slate: [.hex(0xCCD5E3), .hex(0xBFCBD9), .hex(0xD6DCE6), .hex(0xC2D1DC)]
        }
    }

    public func darkCanvasColors() -> [FeatureIconTone.RGB] {
        switch self {
        case .meadow: [.hex(0x112822), .hex(0x17362C), .hex(0x1D3320), .hex(0x0F2629)]
        case .iris: [.hex(0x13183A), .hex(0x231A44), .hex(0x10243C), .hex(0x2E1B47)]
        case .cafe: [.hex(0x2D2016), .hex(0x3A2319), .hex(0x2A1D16), .hex(0x33261A)]
        case .eucalyptus: [.hex(0x11241B), .hex(0x183327), .hex(0x1E3021), .hex(0x0E2925)]
        case .azure: [.hex(0x0B2235), .hex(0x0E2E47), .hex(0x0D2D31), .hex(0x14203C)]
        case .sakura: [.hex(0x331624), .hex(0x3D1D24), .hex(0x261838), .hex(0x30172C)]
        case .sunset: [.hex(0x361B1A), .hex(0x3B192B), .hex(0x332215), .hex(0x271936)]
        case .slate: [.hex(0x141821), .hex(0x1B2230), .hex(0x161C24), .hex(0x1E2433)]
        }
    }

    public func oledInkColors() -> [FeatureIconTone.RGB] {
        switch self {
        case .meadow: [.hex(0x5EE6A0), .hex(0x7EE081), .hex(0xC8EC72), .hex(0x42D4C0)]
        case .iris: [.hex(0x7AA8FF), .hex(0xB28CFF), .hex(0x5FD0FF), .hex(0xE28BFF)]
        case .cafe: [.hex(0xF7B977), .hex(0xF28B6D), .hex(0xE8D08B), .hex(0xFCA280)]
        case .eucalyptus: [.hex(0x7CE08A), .hex(0x56D6B0), .hex(0xC4E878), .hex(0x48C9C0)]
        case .azure: [.hex(0x4AD2FF), .hex(0x5B9EFF), .hex(0x4DE5CE), .hex(0x85B6FF)]
        case .sakura: [.hex(0xFF8EB4), .hex(0xFFB394), .hex(0xD19CFF), .hex(0xFF99CE)]
        case .sunset: [.hex(0xFF9466), .hex(0xFF78A8), .hex(0xFFCF6E), .hex(0xC48CFF)]
        case .slate: [.hex(0x89A9D9), .hex(0x6BC2D9), .hex(0xB2A8E8), .hex(0x98C4BA)]
        }
    }

    public func lightInk() -> FeatureIconTone.RGB {
        switch self {
        case .meadow: .hex(0x285E45)
        case .iris: .hex(0x363278)
        case .cafe: .hex(0x6B4223)
        case .eucalyptus: .hex(0x27523A)
        case .azure: .hex(0x174E78)
        case .sakura: .hex(0x7A3050)
        case .sunset: .hex(0x7D352B)
        case .slate: .hex(0x36455E)
        }
    }

    func swiftUIColor(_ rgb: FeatureIconTone.RGB) -> Color {
        Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    public func swatchColors(dark: Bool, darkStyle: RoomBackdropGraphicStyle.DarkStyle = .oledInk) -> [Color] {
        let rgbs = dark ? (darkStyle == .oledInk ? oledInkColors() : darkCanvasColors()) : lightColors()
        return rgbs.map(swiftUIColor)
    }
}

/// Halo's 10 clean-room original graphic & scenic chat wallpapers. Stored raw values must never be renamed.
public enum RoomBackdropGraphic: String, CaseIterable, Identifiable, Sendable {
    case everyday, cosmos, cafe, botanical, voyage, pets, seigaiha, peaks, lanterns, editorial

    public enum Family: String, CaseIterable, Sendable {
        case doodle
        case scenic
    }

    public var id: String { rawValue }

    public var family: Family {
        switch self {
        case .everyday, .cosmos, .cafe, .botanical, .voyage, .pets: .doodle
        case .seigaiha, .peaks, .lanterns, .editorial: .scenic
        }
    }

    /// Tiled graphic patterns support mixing with any of the 8 palettes and switching Dark Mode style.
    public var supportsCustomPalette: Bool {
        switch self {
        case .everyday, .cosmos, .cafe, .botanical, .voyage, .pets, .seigaiha: true
        case .peaks, .lanterns, .editorial: false
        }
    }

    public var defaultPalette: RoomBackdropPalette {
        switch self {
        case .everyday: .meadow
        case .cosmos: .iris
        case .cafe: .cafe
        case .botanical: .eucalyptus
        case .voyage: .azure
        case .pets: .sakura
        case .seigaiha: .azure
        case .peaks: .sunset
        case .lanterns: .iris
        case .editorial: .cafe
        }
    }

    public var suggestedBubbleTheme: HaloBubbleTheme {
        switch self {
        case .everyday: .mint
        case .cosmos: .halo
        case .cafe: .honey
        case .botanical: .garden
        case .voyage: .ocean
        case .pets: .rose
        case .seigaiha: .ocean
        case .peaks: .slate
        case .lanterns: .dusk
        case .editorial: .honey
        }
    }

    public var title: String {
        switch self {
        case .everyday: String(localized: "Everyday chat", bundle: .module)
        case .cosmos: String(localized: "Cosmos", bundle: .module)
        case .cafe: String(localized: "Cozy café", bundle: .module)
        case .botanical: String(localized: "Botanical garden", bundle: .module)
        case .voyage: String(localized: "Coastal voyage", bundle: .module)
        case .pets: String(localized: "Cats & paws", bundle: .module)
        case .seigaiha: String(localized: "Artisan waves", bundle: .module)
        case .peaks: String(localized: "Misty peaks", bundle: .module)
        case .lanterns: String(localized: "Lantern dusk", bundle: .module)
        case .editorial: String(localized: "Editorial arches", bundle: .module)
        }
    }
}

/// Visual styling for a `RoomBackdropGraphic`.
public struct RoomBackdropGraphicStyle: Equatable, Hashable, Sendable {
    public enum Intensity: String, CaseIterable, Identifiable, Sendable {
        case subtle, balanced, vivid

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .subtle: String(localized: "Subtle", bundle: .module)
            case .balanced: String(localized: "Balanced", bundle: .module)
            case .vivid: String(localized: "Vivid", bundle: .module)
            }
        }

        public var lightOpacity: Double {
            switch self {
            case .subtle: 0.16
            case .balanced: 0.27
            case .vivid: 0.40
            }
        }

        public var darkTintedOpacity: Double {
            switch self {
            case .subtle: 0.20
            case .balanced: 0.32
            case .vivid: 0.46
            }
        }

        public var oledOpacity: Double {
            switch self {
            case .subtle: 0.28
            case .balanced: 0.44
            case .vivid: 0.62
            }
        }

        public var scenicBoost: Double {
            switch self {
            case .subtle: 0.78
            case .balanced: 1.0
            case .vivid: 1.12
            }
        }
    }

    public enum DarkStyle: String, CaseIterable, Identifiable, Sendable {
        case oledInk, tintedCanvas

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .oledInk: String(localized: "OLED luminous", bundle: .module)
            case .tintedCanvas: String(localized: "Tinted dark", bundle: .module)
            }
        }
    }

    public var palette: RoomBackdropPalette?
    public var intensity: Intensity
    public var darkStyle: DarkStyle

    public static let `default` = RoomBackdropGraphicStyle()

    public init(
        palette: RoomBackdropPalette? = nil,
        intensity: Intensity = .balanced,
        darkStyle: DarkStyle = .oledInk
    ) {
        self.palette = palette
        self.intensity = intensity
        self.darkStyle = darkStyle
    }
}

/// Renders a graphic wallpaper efficiently: tiled patterns are rasterized once into cached `UIImage` tiles
/// for smooth 120 Hz scrolling, while scenic artworks render as crisp full-canvas vectors.
struct GraphicBackdrop: View {
    let graphic: RoomBackdropGraphic
    let style: RoomBackdropGraphicStyle
    let tileScale: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale

    init(graphic: RoomBackdropGraphic, style: RoomBackdropGraphicStyle, tileScale: CGFloat = 1) {
        self.graphic = graphic
        self.style = style
        self.tileScale = min(max(tileScale, 0.35), 1.0)
    }

    var body: some View {
        let dark = colorScheme == .dark
        let palette = style.palette ?? graphic.defaultPalette
        Group {
            if graphic.supportsCustomPalette {
                tiledBody(palette: palette, dark: dark)
            } else {
                Canvas { context, size in
                    RoomBackdropGraphicArt.drawScenic(
                        graphic, in: &context, size: size, dark: dark, boost: style.intensity.scenicBoost)
                }
            }
        }
        .overlay {
            if contrast == .increased {
                HaloColor.bgPrimary.opacity(0.18)
            }
        }
    }

    @ViewBuilder
    private func tiledBody(palette: RoomBackdropPalette, dark: Bool) -> some View {
        let scale = max(2, min(displayScale, 3))
        if dark && style.darkStyle == .oledInk {
            ZStack {
                Color(.sRGB, red: 11.0 / 255.0, green: 14.0 / 255.0, blue: 20.0 / 255.0)
                atmosphericMesh(palette.oledInkColors())
                    .opacity(style.intensity.oledOpacity)
                    .mask {
                        #if canImport(UIKit)
                        Image(uiImage: RoomBackdropGraphicArt.tileImage(
                            for: graphic, color: FeatureIconTone.RGB(r: 1, g: 1, b: 1),
                            scale: scale, tileScale: tileScale, isMask: true))
                            .resizable(resizingMode: .tile)
                        #else
                        Canvas { context, size in
                            RoomBackdropGraphicArt.drawTiledFallback(
                                graphic, in: &context, size: size, color: Color(.sRGB, red: 1, green: 1, blue: 1))
                        }
                        #endif
                    }
            }
        } else {
            let canvas = dark ? palette.darkCanvasColors() : palette.lightColors()
            let ink = dark ? (palette.oledInkColors().first ?? FeatureIconTone.RGB(r: 1, g: 1, b: 1)) : palette.lightInk()
            let opacity = dark ? style.intensity.darkTintedOpacity : style.intensity.lightOpacity
            ZStack {
                atmosphericMesh(canvas)
                #if canImport(UIKit)
                Image(uiImage: RoomBackdropGraphicArt.tileImage(
                    for: graphic, color: ink, scale: scale, tileScale: tileScale, isMask: false))
                    .resizable(resizingMode: .tile)
                    .opacity(opacity)
                #else
                Canvas { context, size in
                    RoomBackdropGraphicArt.drawTiledFallback(
                        graphic, in: &context, size: size,
                        color: Color(.sRGB, red: ink.r, green: ink.g, blue: ink.b).opacity(opacity))
                }
                #endif
            }
        }
    }

    private func atmosphericMesh(_ rgbs: [FeatureIconTone.RGB]) -> some View {
        let colors = rgbs.map { Color(.sRGB, red: $0.r, green: $0.g, blue: $0.b) }
        let c0 = colors[0], c1 = colors[1], c2 = colors[2], c3 = colors[3]
        return MeshGradient(
            width: 3, height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
            ],
            colors: [
                c0, c3, c3,
                c2, c1, c1,
                c2, c2, c1,
            ]
        )
    }
}
