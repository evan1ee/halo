#if canImport(SwiftUI)
import HaloDomain
import SwiftUI

/// How one material looks: the metal of the rim, and what fills the field inside it (brushed metal, or enamel set in metal).
/// Pure presentation. A medal is a physical object, so it keeps its colours in light and dark appearance; only the shadow and
/// rim light around it change (`HaloBadgeMedal`).
struct HaloBadgeMaterialStyle: Sendable {
    /// Rim metal, from its brightest highlight to its deepest shadow.
    struct Metal: Sendable {
        let highlight: Color
        let light: Color
        let base: Color
        let shadow: Color
        let deep: Color
    }

    let rim: Metal
    /// The field: brushed metal, or a glossy enamel colour (`top` → `bottom`).
    let fieldTop: Color
    let fieldBottom: Color
    /// The engraving inside the field: dark recess for metal, polished metal inlay for enamel.
    let engraving: Color
    let engravingLight: Color
    let isEnamel: Bool

    static func of(_ material: HaloBadgeMaterial) -> HaloBadgeMaterialStyle {
        switch material {
        case .gold: metal(gold)
        case .silver: metal(silver)
        case .bronze: metal(bronze)
        case .roseGold: metal(roseGold)
        case .graphite: metal(graphite)
        case .enamelRuby: enamel(top: hex(0xD8344E), bottom: hex(0x7A1024), rim: gold)
        case .enamelSapphire: enamel(top: hex(0x3866D6), bottom: hex(0x102A6E), rim: silver)
        case .enamelEmerald: enamel(top: hex(0x1F9E6A), bottom: hex(0x0A4A30), rim: gold)
        case .enamelAmethyst: enamel(top: hex(0x8C52D6), bottom: hex(0x3C1868), rim: silver)
        }
    }

    // MARK: Metals

    static let gold = Metal(highlight: hex(0xFFF6D2), light: hex(0xF4D27A), base: hex(0xD9A93A), shadow: hex(0x9A6B14), deep: hex(0x5E3E06))
    static let silver = Metal(highlight: hex(0xFFFFFF), light: hex(0xE6E9EE), base: hex(0xB9BFC8), shadow: hex(0x7C848F), deep: hex(0x464C55))
    static let bronze = Metal(highlight: hex(0xFBDDBD), light: hex(0xE0A46E), base: hex(0xB8743F), shadow: hex(0x7A4520), deep: hex(0x4A2810))
    static let roseGold = Metal(highlight: hex(0xFFEDE6), light: hex(0xF0BBA9), base: hex(0xD48E7A), shadow: hex(0x9A5A4A), deep: hex(0x5E332A))
    static let graphite = Metal(highlight: hex(0xC9CED6), light: hex(0x7E848D), base: hex(0x4C5159), shadow: hex(0x2A2D33), deep: hex(0x131518))

    private static func metal(_ rim: Metal) -> HaloBadgeMaterialStyle {
        HaloBadgeMaterialStyle(rim: rim, fieldTop: rim.light, fieldBottom: rim.shadow, engraving: rim.deep, engravingLight: rim.highlight, isEnamel: false)
    }

    private static func enamel(top: Color, bottom: Color, rim: Metal) -> HaloBadgeMaterialStyle {
        HaloBadgeMaterialStyle(rim: rim, fieldTop: top, fieldBottom: bottom, engraving: rim.light, engravingLight: rim.highlight, isEnamel: true)
    }

    /// The colour of the halo behind a revealed medal: its field for enamel, its rim for metal.
    static func glow(_ material: HaloBadgeMaterial) -> Color {
        let style = of(material)
        return style.isEnamel ? style.fieldTop : style.rim.light
    }

    static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)  // design-token:allow: metallic badge palette helper
    }
}

extension HaloBadgeMaterial {
    /// The name shown in the badge editor.
    public var displayName: String {
        switch self {
        case .gold: String(localized: "Gold", bundle: .module)
        case .silver: String(localized: "Silver", bundle: .module)
        case .bronze: String(localized: "Bronze", bundle: .module)
        case .roseGold: String(localized: "Rose gold", bundle: .module)
        case .graphite: String(localized: "Graphite", bundle: .module)
        case .enamelRuby: String(localized: "Ruby enamel", bundle: .module)
        case .enamelSapphire: String(localized: "Sapphire enamel", bundle: .module)
        case .enamelEmerald: String(localized: "Emerald enamel", bundle: .module)
        case .enamelAmethyst: String(localized: "Amethyst enamel", bundle: .module)
        }
    }
}

extension HaloBadgeShape {
    public var displayName: String {
        switch self {
        case .medal: String(localized: "Medal", bundle: .module)
        case .shield: String(localized: "Shield", bundle: .module)
        case .hexagon: String(localized: "Hexagon", bundle: .module)
        case .rosette: String(localized: "Rosette", bundle: .module)
        }
    }
}
#endif
