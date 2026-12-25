#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The drawn artworks of a card (ADR-0030: drawn templates only in v1, nothing uploaded). A card names one by `art.template`;
/// an unknown or newer name falls back to the default of the card's category, so a card from a newer Halo still looks like a
/// card. Pure presentation: colours and a pattern, no logic.
public enum CardArtwork: String, CaseIterable, Identifiable, Sendable {
    case sunrise, aurora, midnight, rose, ocean, forest, gold, confetti, nebula, paper

    public var id: String { rawValue }

    /// The artwork for `id`, or the category's default when `id` isn't one of ours.
    public static func resolve(_ id: String, category: CardModule.Category) -> CardArtwork {
        CardArtwork(rawValue: id) ?? defaultArtwork(for: category)
    }

    /// What a card of `category` looks like until someone picks another artwork.
    public static func defaultArtwork(for category: CardModule.Category) -> CardArtwork {
        switch category {
        case .experience: .sunrise
        case .gift: .rose
        case .service: .ocean
        case .time: .midnight
        case .privilege: .gold
        case .challenge: .forest
        case .mystery: .nebula
        case .friendship: .confetti
        }
    }

    /// The name shown under a swatch.
    public var displayName: String {
        switch self {
        case .sunrise: String(localized: "Sunrise", bundle: .module)
        case .aurora: String(localized: "Aurora", bundle: .module)
        case .midnight: String(localized: "Midnight", bundle: .module)
        case .rose: String(localized: "Rose", bundle: .module)
        case .ocean: String(localized: "Ocean", bundle: .module)
        case .forest: String(localized: "Forest", bundle: .module)
        case .gold: String(localized: "Gold", bundle: .module)
        case .confetti: String(localized: "Confetti", bundle: .module)
        case .nebula: String(localized: "Nebula", bundle: .module)
        case .paper: String(localized: "Paper", bundle: .module)
        }
    }

    /// Text on this artwork is dark (only the light "paper" does that); everywhere else it is white.
    public var usesDarkText: Bool { self == .paper }

    /// Signature centre hue of the artwork's mesh gradient, used for subtle studio preview backlighting.
    public var ambientColor: Color { colors[4] }

    /// High-contrast glyph ink over this artwork (dark charcoal on `paper`, crisp white on every other artwork).
    public var foregroundInk: Color { usesDarkText ? HaloColor.mediaBackdrop.opacity(0.86) : HaloColor.mediaOverlayForeground }

    enum Pattern { case rays, waves, stars, dots, confetti, lines, leaves, grid }

    var pattern: Pattern {
        switch self {
        case .sunrise: .rays
        case .aurora: .waves
        case .midnight: .stars
        case .rose: .dots
        case .ocean: .waves
        case .forest: .leaves
        case .gold: .lines
        case .confetti: .confetti
        case .nebula: .stars
        case .paper: .grid
        }
    }

    /// Nine jewel-toned sRGB hex stops for the 3 × 3 mesh (pinned to WCAG AA >= 4.5:1 with `scrimSpec` by `CardArtworkTests`).
    var colorHexStops: [UInt32] {
        switch self {
        case .sunrise: [0xC9464E, 0xB5355B, 0x8E2762, 0xC44744, 0xA42E5C, 0x6E246F, 0xBE543B, 0x8F285B, 0x4B226E]
        case .aurora: [0x0A3854, 0x10666B, 0x1E7D74, 0x123C58, 0x1F8070, 0x5143A8, 0x0C2540, 0x2A6E8C, 0x6F3EB8]
        case .midnight: [0x0B1034, 0x171E5C, 0x272D80, 0x0F1545, 0x20287D, 0x3D3591, 0x070A24, 0x141A4D, 0x2C2470]
        case .rose: [0xB83A65, 0xA82E5C, 0x851F4E, 0xC2436E, 0x9C2858, 0x701B4A, 0xAE3862, 0x8C2354, 0x57143C]
        case .ocean: [0x1970A8, 0x155EA8, 0x114394, 0x197C94, 0x145B9E, 0x12367D, 0x1E7D94, 0x1B6D96, 0x0E2866]
        case .forest: [0x2B7849, 0x1D6B41, 0x105236, 0x357D44, 0x1E663D, 0x0C422E, 0x3B7A3E, 0x226B3F, 0x093328]
        case .gold: [0xAD7517, 0x9C6512, 0x804E0B, 0xB37B1A, 0x945F10, 0x6E430A, 0xA87016, 0x88570F, 0x563507]
        case .confetti: [0xB8356E, 0xB5571F, 0x9E6F16, 0x7A32A8, 0xB53E3B, 0x1E6D99, 0x3D49B0, 0x1C7D68, 0x337D2E]
        case .nebula: [0x361870, 0x69248A, 0x992D72, 0x1C1252, 0x4D2287, 0x782D91, 0x110B38, 0x331E73, 0x5A2385]
        case .paper: [0xFAF4E6, 0xF3E9D4, 0xE8D9B8, 0xF7F0DF, 0xEFE3C8, 0xE2D1AD, 0xF2E7CE, 0xE7D9B9, 0xD9C69D]
        }
    }

    /// Hue-matched directional readability scrim so rich artwork never gets washed out by a muddy neutral black overlay.
    var scrimSpec: (hex: UInt32, top: Double, bottom: Double) {
        switch self {
        case .sunrise: (0x3A0E20, 0.16, 0.44)
        case .aurora: (0x071C2E, 0.12, 0.36)
        case .midnight: (0x05081C, 0.08, 0.32)
        case .rose: (0x380C22, 0.14, 0.42)
        case .ocean: (0x071E38, 0.12, 0.38)
        case .forest: (0x061E16, 0.12, 0.38)
        case .gold: (0x2E1C04, 0.24, 0.48)
        case .confetti: (0x24102E, 0.18, 0.44)
        case .nebula: (0x120829, 0.10, 0.36)
        case .paper: (0x000000, 0, 0)
        }
    }

    /// Metallic or letterpress hairline frame tint inlaid inside the card edge.
    var frameSpec: (hex: UInt32, opacity: Double) {
        switch self {
        case .sunrise: (0xFFD6B2, 0.42)
        case .aurora: (0xB8F0E6, 0.36)
        case .midnight: (0xBACCFF, 0.38)
        case .rose: (0xFFCCE0, 0.40)
        case .ocean: (0xBCE8FF, 0.38)
        case .forest: (0xBCECCC, 0.38)
        case .gold: (0xFFE8A3, 0.48)
        case .confetti: (0xFFE0F0, 0.38)
        case .nebula: (0xE0C4FF, 0.38)
        case .paper: (0x6E5535, 0.34)
        }
    }

    var scrimColor: Color { Self.color(scrimSpec.hex) }
    var frameTint: Color { Self.color(frameSpec.hex).opacity(frameSpec.opacity) }

    /// Nine colours for the 3 × 3 mesh, row by row, from the top left.
    var colors: [Color] { colorHexStops.map(Self.color) }

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)  // design-token:allow: card mesh artwork palette helper
    }
}

/// An artwork drawn to fill its frame: jewel-toned mesh gradient, printmaking foil pattern and a soft diagonal specular sheen.
/// Decorative: hidden from VoiceOver.
public struct CardArtworkView: View {
    let artwork: CardArtwork

    public init(_ artwork: CardArtwork) { self.artwork = artwork }

    public var body: some View {
        ZStack {
            MeshGradient(width: 3, height: 3,
                         points: [[0, 0], [0.5, 0], [1, 0], [0, 0.55], [0.55, 0.45], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                         colors: artwork.colors)
            CardPatternCanvas(pattern: artwork.pattern, tint: artwork.usesDarkText ? Color(red: 0.43, green: 0.33, blue: 0.21) : .white)  // design-token:allow: paper foil pattern art ink
                .opacity(artwork.usesDarkText ? 0.16 : 0.13)
            LinearGradient(colors: [HaloColor.mediaOverlayForeground.opacity(0.18), HaloColor.mediaOverlayForeground.opacity(0.03), .clear], startPoint: .topLeading, endPoint: .center)
        }
        .accessibilityHidden(true)
    }
}

/// The drawn printmaking pattern of an artwork. Deterministic, so a card never changes between draws.
private struct CardPatternCanvas: View {
    let pattern: CardArtwork.Pattern
    let tint: Color

    var body: some View {
        Canvas { context, size in
            var random = SeededRandom(seed: 42)
            let shading = GraphicsContext.Shading.color(tint)
            let softShading = GraphicsContext.Shading.color(tint.opacity(0.62))
            switch pattern {
            case .rays:
                // Concentric delicate sunrise horizon arcs + soft light-flare beams from the lower-trailing corner.
                let origin = CGPoint(x: size.width * 0.84, y: size.height * 0.90)
                for index in 0..<9 {
                    let radius = 34 + CGFloat(index) * 28
                    context.stroke(
                        Path(ellipseIn: CGRect(x: origin.x - radius, y: origin.y - radius, width: radius * 2, height: radius * 2)),
                        with: softShading, lineWidth: 1.0
                    )
                }
                for (a0, a1) in [(-158.0, -142.0), (-128.0, -112.0)] {
                    var beam = Path()
                    beam.move(to: origin)
                    beam.addLine(to: CGPoint(x: origin.x + cos(a0 * .pi / 180) * size.width * 1.4,
                                             y: origin.y + sin(a0 * .pi / 180) * size.width * 1.4))
                    beam.addLine(to: CGPoint(x: origin.x + cos(a1 * .pi / 180) * size.width * 1.4,
                                             y: origin.y + sin(a1 * .pi / 180) * size.width * 1.4))
                    beam.closeSubpath()
                    context.fill(beam, with: .color(tint.opacity(0.32)))
                }
            case .waves:
                for row in 0..<8 {
                    var path = Path()
                    let baseline = size.height * (0.10 + Double(row) * 0.12)
                    path.move(to: CGPoint(x: 0, y: baseline))
                    for step in stride(from: 0.0, through: size.width, by: 6) {
                        path.addLine(to: CGPoint(x: step, y: baseline + sin(step / size.width * .pi * 3 + Double(row) * 0.7) * 9))
                    }
                    context.stroke(path, with: row.isMultiple(of: 2) ? shading : softShading, lineWidth: row.isMultiple(of: 2) ? 1.2 : 0.85)
                }
            case .stars:
                // Dashed constellation links + 4-point starburst sparkles + micro-stars.
                var links = Path()
                links.move(to: CGPoint(x: size.width * 0.62, y: size.height * 0.18))
                links.addLine(to: CGPoint(x: size.width * 0.73, y: size.height * 0.12))
                links.addLine(to: CGPoint(x: size.width * 0.83, y: size.height * 0.25))
                links.addLine(to: CGPoint(x: size.width * 0.78, y: size.height * 0.42))
                links.move(to: CGPoint(x: size.width * 0.18, y: size.height * 0.78))
                links.addLine(to: CGPoint(x: size.width * 0.30, y: size.height * 0.67))
                links.addLine(to: CGPoint(x: size.width * 0.41, y: size.height * 0.74))
                context.stroke(links, with: softShading, style: StrokeStyle(lineWidth: 0.8, dash: [2, 4]))

                for (nx, ny, r) in [(0.73, 0.12, 7.0), (0.83, 0.25, 5.0), (0.30, 0.67, 6.0), (0.89, 0.64, 5.0), (0.14, 0.19, 4.0)] {
                    var s = Path()
                    let c = CGPoint(x: size.width * nx, y: size.height * ny)
                    let inner = r * 0.26
                    s.move(to: CGPoint(x: c.x, y: c.y - r))
                    s.addLine(to: CGPoint(x: c.x + inner, y: c.y - inner))
                    s.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    s.addLine(to: CGPoint(x: c.x + inner, y: c.y + inner))
                    s.addLine(to: CGPoint(x: c.x, y: c.y + r))
                    s.addLine(to: CGPoint(x: c.x - inner, y: c.y + inner))
                    s.addLine(to: CGPoint(x: c.x - r, y: c.y))
                    s.addLine(to: CGPoint(x: c.x - inner, y: c.y - inner))
                    s.closeSubpath()
                    context.fill(s, with: shading)
                }
                for _ in 0..<32 {
                    let point = CGPoint(x: random.next() * size.width, y: random.next() * size.height)
                    let radius = 0.7 + random.next() * 1.6
                    context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius, height: radius)), with: softShading)
                }
            case .dots:
                // Staggered silk rosette rings (outer ring, soft inner ring, pearl center).
                let spacing: CGFloat = 52
                var rowIndex = 0
                for y in stride(from: CGFloat(14), to: size.height + spacing, by: spacing) {
                    let xOffset = rowIndex.isMultiple(of: 2) ? CGFloat(0) : spacing / 2
                    rowIndex += 1
                    for x in stride(from: CGFloat(-spacing), to: size.width + spacing, by: spacing) {
                        let cx = x + xOffset
                        context.stroke(Path(ellipseIn: CGRect(x: cx - 20, y: y - 20, width: 40, height: 40)), with: shading, lineWidth: 0.8)
                        context.stroke(Path(ellipseIn: CGRect(x: cx - 10, y: y - 10, width: 20, height: 20)), with: softShading, lineWidth: 0.65)
                        context.fill(Path(ellipseIn: CGRect(x: cx - 1.8, y: y - 1.8, width: 3.6, height: 3.6)), with: shading)
                    }
                }
            case .confetti:
                for _ in 0..<40 {
                    let point = CGPoint(x: random.next() * size.width, y: random.next() * size.height)
                    var piece = context
                    piece.translateBy(x: point.x, y: point.y)
                    piece.rotate(by: .degrees(random.next() * 180))
                    let w = 5 + random.next() * 7
                    let h: CGFloat = random.next() > 0.35 ? 2.8 : 4.2
                    piece.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 1.2), with: shading)
                }
            case .lines:
                // Guilloché flowing wave lines + top-trailing concentric medallion arcs.
                for i in 0..<14 {
                    let y0 = CGFloat(i) * 18 + 6
                    var wave = Path()
                    wave.move(to: CGPoint(x: -20, y: y0))
                    wave.addQuadCurve(to: CGPoint(x: size.width * 0.5, y: y0), control: CGPoint(x: size.width * 0.25, y: y0 - 26))
                    wave.addQuadCurve(to: CGPoint(x: size.width + 20, y: y0), control: CGPoint(x: size.width * 0.75, y: y0 + 26))
                    context.stroke(wave, with: i.isMultiple(of: 2) ? shading : softShading, lineWidth: 0.85)
                }
                let hub = CGPoint(x: size.width * 0.84, y: size.height * 0.16)
                for radius in [48, 68, 88] as [CGFloat] {
                    context.stroke(
                        Path(ellipseIn: CGRect(x: hub.x - radius, y: hub.y - radius, width: radius * 2, height: radius * 2)),
                        with: softShading, lineWidth: 0.85
                    )
                }
            case .leaves:
                // Sculpted pointed botanical leaf silhouettes with fine central midrib and side veins.
                let specs: [(CGFloat, CGFloat, Double, CGFloat)] = [
                    (0.82, 0.28, -28, 1.18),
                    (0.91, 0.54, 18, 0.94),
                    (0.73, 0.74, -42, 0.84),
                    (0.12, 0.78, 36, 0.76),
                ]
                for (nx, ny, deg, scale) in specs {
                    var leaf = context
                    leaf.translateBy(x: size.width * nx, y: size.height * ny)
                    leaf.rotate(by: .degrees(deg))
                    leaf.scaleBy(x: scale, y: scale)
                    var outline = Path()
                    outline.move(to: CGPoint(x: 0, y: -30))
                    outline.addCurve(to: CGPoint(x: 0, y: 30), control1: CGPoint(x: 18, y: -16), control2: CGPoint(x: 18, y: 18))
                    outline.addCurve(to: CGPoint(x: 0, y: -30), control1: CGPoint(x: -18, y: 18), control2: CGPoint(x: -18, y: -16))
                    outline.closeSubpath()
                    leaf.fill(outline, with: .color(tint.opacity(0.45)))
                    leaf.stroke(outline, with: shading, lineWidth: 1.0)
                    var veins = Path()
                    veins.move(to: CGPoint(x: 0, y: -24)); veins.addLine(to: CGPoint(x: 0, y: 24))
                    veins.move(to: CGPoint(x: 0, y: -8)); veins.addLine(to: CGPoint(x: -10, y: -14))
                    veins.move(to: CGPoint(x: 0, y: -2)); veins.addLine(to: CGPoint(x: 10, y: -8))
                    veins.move(to: CGPoint(x: 0, y: 8)); veins.addLine(to: CGPoint(x: -9, y: 2))
                    veins.move(to: CGPoint(x: 0, y: 14)); veins.addLine(to: CGPoint(x: 8, y: 8))
                    leaf.stroke(veins, with: softShading, lineWidth: 0.85)
                }
            case .grid:
                // Letterpress double-hairline inset stationery border.
                let outer = CGRect(origin: .zero, size: size).insetBy(dx: 14, dy: 14)
                let inner = CGRect(origin: .zero, size: size).insetBy(dx: 19, dy: 19)
                context.stroke(Path(roundedRect: outer, cornerRadius: 12, style: .continuous), with: shading, lineWidth: 1.0)
                context.stroke(Path(roundedRect: inner, cornerRadius: 9, style: .continuous),
                               with: softShading, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
            }
        }
    }
}

/// A tiny deterministic generator (an LCG): patterns must look the same every time they are drawn.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(1 << 53)
    }
}
#endif
