#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A card as a premium gift card: credit-card proportions, its drawn artwork, a large emoji, the title in a serif
/// face, "From … · To …", the category and expiry, and a treatment for each status:
/// issued shimmers at its edge, available is bright, redeemed and fulfilled get a ticket notch and a "Waiting for …" band,
/// used and expired are desaturated and stamped, declined and withdrawn are dimmed under a ribbon.
///
/// One VoiceOver element. Reduce Motion drops the shimmer and the stamp's pop. At accessibility text sizes the face grows
/// taller instead of clipping.
public struct HaloCardFace: View {
    let model: CardFaceModel
    /// The collection side it is stacked on: only its upper part shows, so the top line says who gave or got it.
    let side: CardCollection.Side?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var emojiSize: CGFloat = 40
    @State private var bandHeight: CGFloat = 0

    public static let aspectRatio: CGFloat = 1.586
    @State private var shimmerDone = false
    private static let corner: CGFloat = 22

    public init(_ model: CardFaceModel, stackedOn side: CardCollection.Side? = nil) {
        self.model = model
        self.side = side
    }

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    private var ink: Color { model.artwork.usesDarkText ? HaloColor.mediaBackdrop.opacity(0.86) : HaloColor.mediaOverlayForeground }
    private var secondaryInk: Color { model.artwork.usesDarkText ? HaloColor.mediaBackdrop.opacity(0.62) : HaloColor.mediaOverlayForeground.opacity(0.94) }
    private var hasTicket: Bool { model.status == .redeemed || model.status == .fulfilled }
    private var isFaded: Bool { model.status == .completed || model.status == .expired }
    private var isDimmed: Bool { model.status == .rejected || model.status == .cancelled }

    public var body: some View {
        content
            .background {
                ZStack {
                    CardArtworkView(model.artwork).saturation(saturation).opacity(isDimmed ? 0.62 : 1)
                    // Hue-matched directional readability scrim keeps jewel colours vibrant while holding text at WCAG AA >= 4.5:1.
                    if !model.artwork.usesDarkText {
                        let scrim = model.artwork.scrimSpec
                        LinearGradient(
                            colors: [model.artwork.scrimColor.opacity(scrim.top), model.artwork.scrimColor.opacity(scrim.bottom)],
                            startPoint: .top, endPoint: .bottom
                        )
                        .accessibilityHidden(true)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: max(4, Self.corner - 6), style: .continuous)
                    .inset(by: 7)
                    .strokeBorder(model.artwork.frameTint, lineWidth: 0.9)
                    .allowsHitTesting(false)
            }
            .clipShape(TicketShape(corner: Self.corner, notchRadius: hasTicket ? 11 : 0, notchFromBottom: bandHeight),
                       style: FillStyle(eoFill: true))
            .overlay { stampOrRibbon }
            .overlay { if model.status == .issued { shimmerBorder } }
            .overlay {
                RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                    .strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .shadow(color: HaloColor.mediaBackdrop.opacity(0.18), radius: 5, y: 3)  // kept tight: a wider one darkened the timestamp above the next row
            .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.status)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.accessibilityLabel)
            .accessibilityIdentifier("card-face")
    }

    private var saturation: Double {
        switch model.status {
        case .completed, .expired: 0.18
        case .rejected, .cancelled: 0.05
        default: 1
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        VStack(spacing: 0) {
            main
                .padding(HaloSpacing.m)
            if let waiting = model.waitingFor, hasTicket {
                ticketBand(waiting)
            }
        }
        .foregroundStyle(ink)
        .opacity(isDimmed ? 0.7 : 1)
        .modifier(CardProportions(isLarge: isLarge))
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: HaloSpacing.xs) {
                    leadingTop
                    Spacer(minLength: HaloSpacing.xs)
                    chip(symbol: nil, text: statusText).foregroundStyle(statusInk)
                }
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    leadingTop
                    chip(symbol: nil, text: statusText).foregroundStyle(statusInk)
                }
            }
            Spacer(minLength: HaloSpacing.xxs)
            // At accessibility sizes the emoji sits above the title, so the text gets the card's whole width.
            (isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.xs)) : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.m))) {
                if let emoji = model.emoji, !emoji.isEmpty {
                    Text(emoji)
                        .font(.system(size: emojiSize))  // design-token:allow: scaled emoji artwork inside card face
                        .shadow(color: HaloColor.mediaBackdrop.opacity(0.18), radius: 3, y: 2)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(model.title.isEmpty ? String(localized: "Your card's title", bundle: .module) : model.title)
                        .font(.system(.title3, design: .serif, weight: .bold))
                        .lineLimit(isLarge ? nil : 2)
                        .minimumScaleFactor(isLarge ? 1 : 0.75)
                        .fixedSize(horizontal: false, vertical: isLarge)
                        .opacity(model.title.isEmpty ? 0.6 : 1)
                    if let description = model.description, !description.isEmpty {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(secondaryInk)
                            .lineLimit(isLarge ? nil : 2)
                            .fixedSize(horizontal: false, vertical: isLarge)
                    }
                }
            }
            Spacer(minLength: HaloSpacing.xxs)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.fromTo)
                    .font(.caption.weight(.semibold))
                    .lineLimit(isLarge ? nil : 1)
                    .minimumScaleFactor(isLarge ? 1 : 0.8)
                    .fixedSize(horizontal: false, vertical: isLarge)
                if let expiry = model.expiryLine {
                    Text(expiry).font(.caption2).foregroundStyle(secondaryInk)
                        .fixedSize(horizontal: false, vertical: isLarge)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var leadingTop: some View {
        if let side {
            Text(model.party(on: side))
                .font(.caption.weight(.semibold))
                .lineLimit(isLarge ? nil : 1)
        } else {
            chip(symbol: model.category.symbolName, text: model.category.displayName)
        }
    }

    private var statusText: String { (side == nil ? nil : model.untilLine) ?? CardText.status(model.status) }

    private func chip(symbol: String?, text: String) -> some View {
        HStack(spacing: HaloSpacing.xxs) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, HaloSpacing.s)
        .padding(.vertical, HaloSpacing.xxs + 1)
        .background(model.artwork.usesDarkText ? HaloColor.mediaBackdrop.opacity(0.08) : model.artwork.scrimColor.opacity(0.48), in: .capsule)
        .overlay {
            if !model.artwork.usesDarkText {
                Capsule().strokeBorder(model.artwork.frameTint.opacity(0.55), lineWidth: 0.5)
            }
        }
    }

    /// Available is bright, the rest take the card's ink.
    private var statusInk: Color { model.status == .accepted ? (model.artwork.usesDarkText ? .black : .white) : ink }

    private func ticketBand(_ name: String) -> some View {
        VStack(spacing: 0) {
            Line()
                .stroke(secondaryInk.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(height: 1)
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: "hourglass").imageScale(.small).accessibilityHidden(true)
                Text(CardText.waiting(for: name))
                    .font(.caption.weight(.semibold))
                    .lineLimit(isLarge ? nil : 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s)
            .background(HaloColor.mediaBackdrop.opacity(model.artwork.usesDarkText ? 0.05 : 0.16))
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bandHeight = $0 }
    }

    // MARK: Overlays

    @ViewBuilder private var stampOrRibbon: some View {
        Group {
            switch model.status {
            case .completed: stamp(String(localized: "USED", bundle: .module), color: HaloColor.success)
            case .expired: stamp(String(localized: "EXPIRED", bundle: .module), color: HaloColor.danger)
            case .rejected: ribbon(String(localized: "DECLINED", bundle: .module))
            case .cancelled: ribbon(String(localized: "WITHDRAWN", bundle: .module))
            default: EmptyView()
            }
        }
        .allowsHitTesting(false)
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.status)
    }

    private func stamp(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.title, design: .rounded, weight: .heavy))
            .tracking(3)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.xs)
            .background(HaloColor.mediaOverlayForeground.opacity(0.88), in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous).strokeBorder(color, lineWidth: 3) }
            .rotationEffect(.degrees(-12))
            .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
    }

    private func ribbon(_ text: String) -> some View {
        Text(text)
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .tracking(4)
            .foregroundStyle(HaloColor.mediaOverlayForeground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, HaloSpacing.xs)
            .background(HaloColor.mediaOverlayBackground)
            .padding(.horizontal, -HaloSpacing.xl)  // longer than the card is wide, so the tilted ends still reach its sides
            .rotationEffect(.degrees(-16))
            // Clip to the card, not to the ribbon's own box: rotation doesn't grow the box, which cut the ribbon to a wedge.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .transition(.opacity)
    }

    /// A light that runs round the edge of an issued card. Driven by the clock, not by a repeating animation: a `repeatForever`
    /// transaction started on appear also animated the face's own layout (its text kept sliding from zero size), and a still
    /// renderer caught it collapsed. It runs three sweeps when the card appears, then rests (a screen that never stops redrawing
    /// costs battery and never settles for the accessibility audit). A sent card shimmers once while the app runs: scrolling a chat
    /// of offered cards doesn't restart every light. Reduce Motion pauses it.
    private var shimmerBorder: some View {
        let resting = reduceMotion || shimmerDone || model.cardKey.map(Self.shimmered.contains) == true
        return TimelineView(AnimationTimelineSchedule(minimumInterval: 1.0 / 30, paused: resting)) { context in
            let period = Self.shimmerPeriod
            let angle = resting ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period * 360
            RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                .strokeBorder(
                    // Faint white, never clear: a fade to clear white drew a dark arc.
                    AngularGradient(stops: [.init(color: .white.opacity(0.12), location: 0), .init(color: .white.opacity(0.95), location: 0.12),
                                            .init(color: .white.opacity(0.12), location: 0.3), .init(color: .white.opacity(0.12), location: 1)],
                                    center: .center, angle: .degrees(angle)),
                    lineWidth: 3)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            shimmerDone = false
            try? await Task.sleep(for: .seconds(Self.shimmerPeriod * 3))  // best-effort: cancelled when the card leaves the screen
            shimmerDone = true
            if let key = model.cardKey { Self.shimmered.insert(key) }
        }
    }

    private static let shimmerPeriod = 3.4
    /// Sent cards whose shimmer has played (or was cut short by scrolling away) in this run of the app.
    @MainActor private static var shimmered: Set<String> = []
}

/// Credit-card proportions, except at accessibility sizes, where the text decides the height.
private struct CardProportions: ViewModifier {
    let isLarge: Bool

    func body(content: Content) -> some View {
        if isLarge {
            content.frame(maxWidth: .infinity, minHeight: 220)
        } else {
            content.aspectRatio(HaloCardFace.aspectRatio, contentMode: .fit)
        }
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}

/// A rounded card with, optionally, a half circle cut out of both sides `notchFromBottom` above its bottom edge: the ticket.
struct TicketShape: Shape {
    var corner: CGFloat
    var notchRadius: CGFloat
    var notchFromBottom: CGFloat

    var animatableData: CGFloat {
        get { notchRadius }
        set { notchRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
        guard notchRadius > 0, notchFromBottom > 0 else { return path }
        let y = rect.maxY - notchFromBottom
        path.addEllipse(in: CGRect(x: rect.minX - notchRadius, y: y - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
        path.addEllipse(in: CGRect(x: rect.maxX - notchRadius, y: y - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
        return path
    }
}

#Preview("Statuses") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach(CardModule.Status.allCases, id: \.self) { status in
                HaloCardFace(CardFaceModel(
                    title: "Breakfast in bed", description: "I'll bring you breakfast in bed, just the way you like it.", emoji: "🥐",
                    category: .service, artwork: .sunrise, issuer: "Alex", recipient: "Sam",
                    expiresAt: Date().addingTimeInterval(86_400 * 9), status: status,
                    waitingFor: status == .redeemed ? "Alex" : status == .fulfilled ? "Sam" : nil))
            }
        }
        .padding()
    }
}
#endif
