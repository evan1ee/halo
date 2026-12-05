#if canImport(SwiftUI)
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
    public var foregroundInk: Color { usesDarkText ? Color.black.opacity(0.86) : .white }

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

    /// Nine colours for the 3 × 3 mesh, row by row, from the top left.
    var colors: [Color] {
        func c(_ hex: UInt32) -> Color {
            Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        switch self {
        case .sunrise: return [c(0xFF9A5A), c(0xFF6B6B), c(0xC9407A), c(0xFFB86B), c(0xFF7B54), c(0x8E3A9C), c(0xFFD59A), c(0xE0527A), c(0x5B3A9E)]
        case .aurora: return [c(0x0B3D5B), c(0x13787A), c(0x2A9D8F), c(0x16425F), c(0x2BB39A), c(0x6B5BC9), c(0x0E2A47), c(0x3C8DAD), c(0x9B5DE5)]
        case .midnight: return [c(0x0B1030), c(0x1B2160), c(0x2B2F8A), c(0x101646), c(0x27308F), c(0x4B3FA6), c(0x070A24), c(0x1A2058), c(0x362C86)]
        case .rose: return [c(0xFF8FB1), c(0xF0618F), c(0xB83A74), c(0xFFA3C0), c(0xE0507F), c(0x9A2D69), c(0xFFC2D4), c(0xD14A82), c(0x7A2058)]
        case .ocean: return [c(0x3FB6E8), c(0x1D86D6), c(0x1553B5), c(0x37C6D4), c(0x1B77C9), c(0x173F96), c(0x7DDCE0), c(0x2A98C9), c(0x122E78)]
        case .forest: return [c(0x6CBF6E), c(0x2E9B58), c(0x146B45), c(0x8BCB6A), c(0x2C8A4F), c(0x0E5238), c(0xB4D96A), c(0x3F9B52), c(0x0B3F32)]
        case .gold: return [c(0xF7D679), c(0xE8B53D), c(0xB5801F), c(0xFBE49A), c(0xD9A32F), c(0x946313), c(0xFFF0BE), c(0xC98F26), c(0x77500E)]
        case .confetti: return [c(0xFF6FA5), c(0xFFA64D), c(0xF2C94C), c(0xB259E6), c(0xFF7A6B), c(0x4DB6E8), c(0x5C6BE0), c(0x3FC9A8), c(0x7ED957)]
        case .nebula: return [c(0x3B1B7A), c(0x7A2E9E), c(0xC2428E), c(0x1E1458), c(0x5B2A9B), c(0x8E3AA8), c(0x120C3C), c(0x3A2480), c(0x6B2C9A)]
        case .paper: return [c(0xFBF6EA), c(0xF4EBD6), c(0xE9DCBE), c(0xF8F1E0), c(0xEFE4CB), c(0xE2D3B0), c(0xF3E9D2), c(0xE8DBBD), c(0xD9C8A0)]
        }
    }
}

/// An artwork drawn to fill its frame: mesh gradient, a faint drawn pattern and a soft specular sheen. Decorative: hidden from
/// VoiceOver.
public struct CardArtworkView: View {
    let artwork: CardArtwork

    public init(_ artwork: CardArtwork) { self.artwork = artwork }

    public var body: some View {
        ZStack {
            MeshGradient(width: 3, height: 3,
                         points: [[0, 0], [0.5, 0], [1, 0], [0, 0.55], [0.55, 0.45], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                         colors: artwork.colors)
            CardPatternCanvas(pattern: artwork.pattern, tint: artwork.usesDarkText ? .black : .white)
                .opacity(artwork.usesDarkText ? 0.07 : 0.09)
            LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.03), .clear], startPoint: .topLeading, endPoint: .center)
        }
        .accessibilityHidden(true)
    }
}

/// The drawn pattern of an artwork. Deterministic, so a card never changes between draws.
private struct CardPatternCanvas: View {
    let pattern: CardArtwork.Pattern
    let tint: Color

    var body: some View {
        Canvas { context, size in
            var random = SeededRandom(seed: 42)
            let shading = GraphicsContext.Shading.color(tint)
            switch pattern {
            case .rays:
                let origin = CGPoint(x: size.width * 0.82, y: size.height * 1.05)
                for index in 0..<14 {
                    let angle = Double(index) / 14 * .pi + .pi
                    var path = Path()
                    path.move(to: origin)
                    path.addLine(to: CGPoint(x: origin.x + cos(angle - 0.05) * size.width * 1.6, y: origin.y + sin(angle - 0.05) * size.width * 1.6))
                    path.addLine(to: CGPoint(x: origin.x + cos(angle + 0.05) * size.width * 1.6, y: origin.y + sin(angle + 0.05) * size.width * 1.6))
                    path.closeSubpath()
                    if index.isMultiple(of: 2) { context.fill(path, with: shading) }
                }
            case .waves:
                for row in 0..<7 {
                    var path = Path()
                    let baseline = size.height * (0.15 + Double(row) * 0.13)
                    path.move(to: CGPoint(x: 0, y: baseline))
                    for step in stride(from: 0.0, through: size.width, by: 6) {
                        path.addLine(to: CGPoint(x: step, y: baseline + sin(step / size.width * .pi * 3 + Double(row)) * 9))
                    }
                    context.stroke(path, with: shading, lineWidth: 1.4)
                }
            case .stars:
                for _ in 0..<46 {
                    let point = CGPoint(x: random.next() * size.width, y: random.next() * size.height)
                    let radius = 0.6 + random.next() * 1.8
                    context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius, height: radius)), with: shading)
                }
            case .dots:
                for column in stride(from: 8.0, to: size.width, by: 18) {
                    for row in stride(from: 8.0, to: size.height, by: 18) {
                        context.fill(Path(ellipseIn: CGRect(x: column, y: row, width: 3.2, height: 3.2)), with: shading)
                    }
                }
            case .confetti:
                for _ in 0..<38 {
                    let point = CGPoint(x: random.next() * size.width, y: random.next() * size.height)
                    var piece = context
                    piece.translateBy(x: point.x, y: point.y)
                    piece.rotate(by: .degrees(random.next() * 180))
                    piece.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 5 + random.next() * 5, height: 3), cornerRadius: 1), with: shading)
                }
            case .lines:
                for offset in stride(from: -size.height, to: size.width, by: 14) {
                    var path = Path()
                    path.move(to: CGPoint(x: offset, y: size.height))
                    path.addLine(to: CGPoint(x: offset + size.height, y: 0))
                    context.stroke(path, with: shading, lineWidth: 1)
                }
            case .leaves:
                for _ in 0..<26 {
                    let point = CGPoint(x: random.next() * size.width, y: random.next() * size.height)
                    var leaf = context
                    leaf.translateBy(x: point.x, y: point.y)
                    leaf.rotate(by: .degrees(random.next() * 360))
                    leaf.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 16, height: 6)), with: shading)
                }
            case .grid:
                for column in stride(from: 0.0, to: size.width, by: 20) {
                    context.stroke(Path { $0.move(to: CGPoint(x: column, y: 0)); $0.addLine(to: CGPoint(x: column, y: size.height)) }, with: shading, lineWidth: 0.6)
                }
                for row in stride(from: 0.0, to: size.height, by: 20) {
                    context.stroke(Path { $0.move(to: CGPoint(x: 0, y: row)); $0.addLine(to: CGPoint(x: size.width, y: row)) }, with: shading, lineWidth: 0.6)
                }
            }
        }
    }
}

/// A tiny deterministic generator (an LCG): patterns must look the same every time they are drawn.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}
#endif
