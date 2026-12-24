import SwiftUI

/// The built-in backgrounds for a chat. The raw value is what a person's choice is stored as: never rename one.
///
/// Every colour keeps `HaloColor.textSecondary` at WCAG AA (>= 4.5:1), because times, names and notices are drawn on it
/// without a bubble (`RoomBackdropTests`).
public enum RoomBackdropScene: String, CaseIterable, Identifiable, Sendable {
    case dawn, lagoon, meadow, lavender, sand, blossom, graphite, starlight

    public var id: String { rawValue }

    enum Pattern { case none, dots, waves, rings }

    var pattern: Pattern {
        switch self {
        case .dawn, .graphite: .none
        case .lagoon, .sand: .waves
        case .meadow, .blossom: .rings
        case .lavender, .starlight: .dots
        }
    }

    /// Top-leading to bottom-trailing.
    public func colors(dark: Bool) -> [FeatureIconTone.RGB] {
        switch (self, dark) {
        case (.dawn, false): [.hex(0xFFE3D3), .hex(0xFFDDE6), .hex(0xDFE3FF)]
        case (.dawn, true): [.hex(0x3A2430), .hex(0x2A2140), .hex(0x161D3A)]
        case (.lagoon, false): [.hex(0xD3F0F5), .hex(0xCBE6F8), .hex(0xD6E2FC)]
        case (.lagoon, true): [.hex(0x0D3038), .hex(0x0F2940), .hex(0x141F3C)]
        case (.meadow, false): [.hex(0xE6F3D2), .hex(0xD3EFDB), .hex(0xCDECE6)]
        case (.meadow, true): [.hex(0x24301A), .hex(0x173024), .hex(0x102C2E)]
        case (.lavender, false): [.hex(0xECE2FF), .hex(0xE0DEFF), .hex(0xD6E3FF)]
        case (.lavender, true): [.hex(0x2F2247), .hex(0x252448), .hex(0x1A2543)]
        case (.sand, false): [.hex(0xFBEFD9), .hex(0xF6E5CC), .hex(0xF5DFD0)]
        case (.sand, true): [.hex(0x33291A), .hex(0x35261C), .hex(0x33211F)]
        case (.blossom, false): [.hex(0xFFE4EE), .hex(0xFCDCEB), .hex(0xF1DDF8)]
        case (.blossom, true): [.hex(0x3D1F30), .hex(0x371E38), .hex(0x2A1F40)]
        case (.graphite, false): [.hex(0xE9EBEF), .hex(0xDEE2E9), .hex(0xD8DDE6)]
        case (.graphite, true): [.hex(0x2A2D34), .hex(0x20232A), .hex(0x181A20)]
        case (.starlight, false): [.hex(0xD9E2FA), .hex(0xDCDDF7), .hex(0xE9E0F6)]
        case (.starlight, true): [.hex(0x0E1430), .hex(0x151538), .hex(0x23183F)]
        }
    }

    /// How strongly the white pattern is laid over the colours.
    static func patternOpacity(dark: Bool) -> Double { dark ? 0.05 : 0.45 }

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
        }
    }
}

/// What lies behind a chat's messages; no value is the plain background.
public enum RoomBackdrop: Equatable, Hashable, Sendable {
    case scene(RoomBackdropScene)
    case photo(URL)
}

/// Draws a backdrop to fill the space it is offered; it never asks for more, so a photo's shape can't move the layout.
public struct RoomBackdropView: View {
    private let backdrop: RoomBackdrop
    private let maxPixel: Int

    public init(_ backdrop: RoomBackdrop, maxPixel: Int = 2048) {
        self.backdrop = backdrop
        self.maxPixel = maxPixel
    }

    public var body: some View {
        Group {
            switch backdrop {
            case .scene(let scene): SceneBackdrop(scene: scene)
            case .photo(let url): PhotoBackdrop(url: url, maxPixel: maxPixel).id(url)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SceneBackdrop: View {
    let scene: RoomBackdropScene
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        LinearGradient(
            colors: scene.colors(dark: dark).map { Color(.sRGB, red: $0.r, green: $0.g, blue: $0.b) },
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay {
            Canvas { context, size in
                draw(scene.pattern, in: &context, size: size, color: .white.opacity(RoomBackdropScene.patternOpacity(dark: dark)))
            }
        }
    }

    private func draw(_ pattern: RoomBackdropScene.Pattern, in context: inout GraphicsContext, size: CGSize, color: Color) {
        switch pattern {
        case .none: break
        case .dots:
            var path = Path()
            let step: CGFloat = 26
            for (row, y) in stride(from: step / 2, to: size.height + step, by: step).enumerated() {
                for x in stride(from: row.isMultiple(of: 2) ? step / 2 : step, to: size.width + step, by: step) {
                    let radius: CGFloat = (row + Int(x / step)).isMultiple(of: 3) ? 2.2 : 1.3
                    path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }
            context.fill(path, with: .color(color))
        case .waves:
            var path = Path()
            let length: CGFloat = 90
            for y in stride(from: CGFloat(20), to: size.height + 40, by: 40) {
                path.move(to: CGPoint(x: -length, y: y))
                for x in stride(from: -length, to: size.width + length, by: length) {
                    path.addCurve(
                        to: CGPoint(x: x + length, y: y),
                        control1: CGPoint(x: x + length / 3, y: y - 16), control2: CGPoint(x: x + length * 2 / 3, y: y + 16))
                }
            }
            context.stroke(path, with: .color(color), lineWidth: 1.5)
        case .rings:
            var path = Path()
            let step: CGFloat = 84
            for (row, y) in stride(from: CGFloat(0), to: size.height + step, by: step * 0.75).enumerated() {
                for x in stride(from: row.isMultiple(of: 2) ? 0 : step / 2, to: size.width + step, by: step) {
                    for radius in [CGFloat(10), 20, 30] {
                        path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                    }
                }
            }
            context.stroke(path, with: .color(color), lineWidth: 1.2)
        }
    }
}

private struct PhotoBackdrop: View {
    let url: URL
    let maxPixel: Int
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    #if canImport(UIKit)
    @State private var image: UIImage?
    #endif

    init(url: URL, maxPixel: Int) {
        self.url = url
        self.maxPixel = maxPixel
        #if canImport(UIKit)
        _image = State(initialValue: ImagePipeline.cached(fileURL: url, maxPixel: maxPixel))
        #endif
    }

    var body: some View {
        HaloColor.bgPrimary
            #if canImport(UIKit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .task(id: url) {
                if image == nil { image = await ImagePipeline.decode(fileURL: url, maxPixel: maxPixel) }
            }
            #endif
            // A light veil in the screen's own colour calms a busy or, at night, a bright picture.
            .overlay { HaloColor.bgPrimary.opacity(contrast == .increased ? 0.5 : colorScheme == .dark ? 0.3 : 0.12) }
            .clipped()
    }
}

public extension EnvironmentValues {
    /// Whether this chat has a backdrop, so text without a bubble must bring its own surface (`haloBackdropChip`).
    @Entry var hasRoomBackdrop = false
}

public extension View {
    /// Puts `backdrop` behind a chat. Always the same view structure, so choosing one never rebuilds the message list.
    func haloRoomBackdrop(_ backdrop: RoomBackdrop?) -> some View {
        background {
            if let backdrop { RoomBackdropView(backdrop).ignoresSafeArea() }
        }
    }

    /// A surface for text drawn straight on the chat's background: nothing on the plain one, and enough of the screen's own
    /// colour on a backdrop that `HaloColor.textSecondary` stays readable over any picture. It never changes the layout.
    func haloBackdropChip(cornerRadius: CGFloat = HaloRadius.small) -> some View {
        modifier(BackdropChipModifier(cornerRadius: cornerRadius))
    }

    /// An opaque base under a message surface whose fill is translucent (an own bubble is a 14% tint): on a backdrop it keeps
    /// the colour it has on the plain background instead of letting a picture through its text. A hairline keeps a bubble's edge
    /// where its colour and the backdrop's are close, whatever the person combined.
    func haloBackdropBase(cornerRadius: CGFloat, when isNeeded: Bool = true) -> some View {
        modifier(BackdropBaseModifier(cornerRadius: cornerRadius, isNeeded: isNeeded))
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

    func body(content: Content) -> some View {
        content.glassEffect(
            .regular.tint(hasBackdrop ? HaloColor.bgPrimary.opacity(0.75) : nil).interactive(interactive),
            in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// The chip's strength, public so a test can pin its contrast over a black and a white picture.
public enum RoomBackdropChip {
    public static let opacity = 0.88
}

private struct BackdropChipModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.background {
            if hasBackdrop {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(HaloColor.bgPrimary.opacity(reduceTransparency ? 1 : RoomBackdropChip.opacity))
                    .padding(.horizontal, -HaloSpacing.xs)
                    .padding(.vertical, -1)
            }
        }
    }
}

private struct BackdropBaseModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isNeeded: Bool
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    func body(content: Content) -> some View {
        content.background {
            if hasBackdrop, isNeeded {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(HaloColor.bgPrimary)
            }
        }
        // Above the fill: an opaque message colour would cover a line drawn on the base. Square bases sit inside a clipped card.
        .overlay {
            if hasBackdrop, isNeeded, cornerRadius > 0 {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(HaloColor.textSecondary.opacity(0.3), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct BackdropCaptionModifier: ViewModifier {
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    func body(content: Content) -> some View {
        content
            .foregroundStyle(hasBackdrop ? AnyShapeStyle(HaloColor.textSecondary) : AnyShapeStyle(.secondary))
            .haloBackdropChip()
    }
}
