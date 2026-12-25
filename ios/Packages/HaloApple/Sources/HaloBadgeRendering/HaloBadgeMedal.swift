#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A Halo Badge drawn as a struck medal: a turned-metal rim, a brushed-metal or enamel field, an engraved symbol (or the badge's
/// own image set into the field), and a soft specular sheen. Vector only, so it renders identically on every device and at every
/// size; below 56 pt the fine detail (knurling, brushing) is dropped so the silhouette and symbol still read at 24 pt.
///
/// Decorative to VoiceOver: callers label the badge with its name and meaning (`HaloBadgeAccessibility`).
public struct HaloBadgeMedal: View, Animatable {
    public enum Content: Sendable {
        case symbol(String)
        case image(Image)
    }

    /// `muted` is for honors that are not current: revoked, from a past membership, or in an archived room. Never shown like a live honor.
    public enum Treatment: Sendable {
        case honored, muted
    }

    let template: HaloBadgeTemplate
    let content: Content
    let size: CGFloat
    let treatment: Treatment
    /// Where the sheen sits across the medal, 0 (top left) … 1 (bottom right). Animated by reveals and device tilt.
    var sheen: CGFloat

    nonisolated public var animatableData: CGFloat {
        get { sheen }
        set { sheen = newValue }
    }

    @Environment(\.colorScheme) private var colorScheme

    public init(template: HaloBadgeTemplate, content: Content? = nil, size: CGFloat, treatment: Treatment = .honored, sheen: CGFloat = 0.32) {
        self.template = template
        self.content = content ?? .symbol(template.symbol)
        self.size = size
        self.treatment = treatment
        self.sheen = sheen
    }

    /// The medal for a badge's artwork; `image` is the decoded custom artwork when there is one (loading it is the caller's job).
    public init(artwork: HaloBadgeArtwork, image: Image? = nil, size: CGFloat, treatment: Treatment = .honored, sheen: CGFloat = 0.32) {
        self.init(template: artwork.frame, content: image.map(Content.image), size: size, treatment: treatment, sheen: sheen)
    }

    private var style: HaloBadgeMaterialStyle { .of(template.material) }
    private var detailed: Bool { size >= 56 }
    private var outline: HaloBadgeOutline { HaloBadgeOutline(template.shape) }
    private var rimWidth: CGFloat { max(2, size * (template.shape == .rosette ? 0.1 : 0.085)) }
    private var width: CGFloat { size * template.shape.aspectRatio }

    public var body: some View {
        ZStack {
            rim
            field
            emblem
            sheenLayer
        }
        .frame(width: width, height: size)
        .compositingGroup()
        .shadow(color: HaloColor.mediaBackdrop.opacity(colorScheme == .dark ? 0.6 : 0.22), radius: size * 0.05, x: 0, y: size * 0.035)
        .overlay {
            // In dark appearance a faint rim light keeps the dark metals (graphite, enamel) from merging into the background.
            if colorScheme == .dark { outline.stroke(HaloColor.mediaOverlayForeground.opacity(0.1), lineWidth: max(0.5, size * 0.006)) }
        }
        .saturation(treatment == .muted ? 0 : 1)
        .opacity(treatment == .muted ? 0.55 : 1)
        .accessibilityHidden(true)
    }

    // MARK: Layers

    private var rim: some View {
        let metal = style.rim
        return ZStack {
            // Turned metal: light catches the rim at two opposite points as it would on a lathe-finished edge.
            outline.fill(AngularGradient(colors: [metal.highlight, metal.base, metal.shadow, metal.deep, metal.shadow, metal.base,
                                                  metal.light, metal.highlight, metal.base, metal.shadow, metal.base, metal.highlight],
                                         center: .center, angle: .degrees(-35)))
            // Bevel: the outer edge lit from the top left.
            outline.strokeBorder(LinearGradient(colors: [metal.highlight.opacity(0.9), metal.deep.opacity(0.8)], startPoint: .topLeading,
                                                endPoint: .bottomTrailing), lineWidth: max(0.75, size * 0.012))
            if detailed { knurling }
        }
    }

    /// Fine milled ticks around the rim, like the edge of a struck coin.
    private var knurling: some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let outer = min(canvasSize.width, canvasSize.height) / 2 - rimWidth * 0.3
            let inner = outer - rimWidth * 0.4
            let ticks = Int(size * 1.1)
            var path = Path()
            for tick in 0..<ticks {
                let angle = CGFloat(tick) / CGFloat(ticks) * 2 * .pi
                path.move(to: CGPoint(x: center.x + inner * cos(angle), y: center.y + inner * sin(angle)))
                path.addLine(to: CGPoint(x: center.x + outer * cos(angle), y: center.y + outer * sin(angle)))
            }
            context.stroke(path, with: .color(style.rim.deep.opacity(0.35)), lineWidth: max(0.5, size * 0.004))
        }
        .mask(outline)
        .opacity(template.shape == .medal ? 1 : 0)
    }

    private var field: some View {
        let inner = outline.inset(by: rimWidth)
        return ZStack {
            inner.fill(LinearGradient(colors: [style.fieldTop, style.fieldBottom], startPoint: .top, endPoint: .bottom))
            if style.isEnamel {
                // Glass-like enamel: a soft glow from below and a highlight pooled at the top.
                inner.fill(RadialGradient(colors: [HaloColor.mediaOverlayForeground.opacity(0.28), .clear], center: UnitPoint(x: 0.5, y: 0.12),
                                          startRadius: 0, endRadius: size * 0.42))
            } else if detailed {
                brushed.mask(inner)
            }
            // The field sits below the rim: a shadow under the rim's inner lip, and a hairline where the two meet.
            inner.strokeBorder(LinearGradient(colors: [style.rim.deep.opacity(0.55), .clear, style.rim.highlight.opacity(0.35)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: max(1, rimWidth * 0.45))
            inner.stroke(style.rim.deep.opacity(0.6), lineWidth: max(0.5, size * 0.006))
        }
    }

    /// Concentric brushing on a metal field, barely visible, catching light the way satin-finished metal does.
    private var brushed: some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let maximum = max(canvasSize.width, canvasSize.height) / 2
            var radius: CGFloat = 1.5
            var index = 0
            while radius < maximum {
                let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                context.stroke(ring, with: .color((index.isMultiple(of: 2) ? style.rim.highlight : style.rim.shadow).opacity(0.12)), lineWidth: 0.6)
                radius += 1.6
                index += 1
            }
        }
    }

    @ViewBuilder private var emblem: some View {
        switch content {
        case .symbol(let name):
            engraved(name)
        case .image(let image):
            image.resizable().scaledToFill()
                .frame(width: width - rimWidth * 2, height: size - rimWidth * 2)
                .clipShape(outline.inset(by: rimWidth))
                .overlay { outline.inset(by: rimWidth).strokeBorder(style.rim.deep.opacity(0.5), lineWidth: max(0.5, size * 0.008)) }
        }
    }

    /// A symbol struck into the field: a recess with a lit lower edge on metal, a polished metal inlay on enamel.
    private func engraved(_ name: String) -> some View {
        let glyph = Image(systemName: name)
        let font = Font.system(size: size * (template.shape == .shield ? 0.34 : 0.38), weight: detailed ? .semibold : .bold)
        let fill: AnyShapeStyle = style.isEnamel
            ? AnyShapeStyle(LinearGradient(colors: [style.rim.highlight, style.rim.light, style.rim.shadow], startPoint: .top, endPoint: .bottom))
            : AnyShapeStyle(LinearGradient(colors: [style.rim.deep, style.rim.shadow], startPoint: .top, endPoint: .bottom))
        return ZStack {
            glyph.font(font).foregroundStyle(style.isEnamel ? style.rim.deep.opacity(0.7) : style.engravingLight.opacity(0.75))
                .offset(y: size * (style.isEnamel ? 0.012 : 0.008))
            glyph.font(font).foregroundStyle(fill)
        }
        .offset(y: template.shape == .shield ? -size * 0.03 : 0)
    }

    private var sheenLayer: some View {
        let start = UnitPoint(x: sheen - 0.45, y: sheen - 0.45), end = UnitPoint(x: sheen + 0.45, y: sheen + 0.45)
        return outline.fill(LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: HaloColor.mediaOverlayForeground.opacity(0.32), location: 0.5),
                                                   .init(color: .clear, location: 0.7)], startPoint: start, endPoint: end))
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }
}
#endif
