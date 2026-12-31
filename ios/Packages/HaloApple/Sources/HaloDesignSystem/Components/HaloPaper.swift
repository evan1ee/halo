import SwiftUI

public extension EnvironmentValues {
    /// The Paper look of the wide iPad and Mac window: white surfaces, blue for what the person sent, no grey.
    @Entry var haloPaper = false
    /// Set inside a solid blue bubble, whose text is light in both appearances.
    @Entry var haloOnSolidBubble = false
    /// How much of the page's trailing side the floating chat info card covers; 0 while it is closed.
    @Entry var haloTrailingCardWidth: CGFloat = 0
}

/// How a text message is drawn.
public enum HaloTextBubbleStyle: Equatable, Sendable {
    /// A bubble in the pale message colours.
    case filled
    /// The Paper look's own message: solid blue with light text.
    case solid
    /// The Paper look's received message: text straight on the page, with no bubble.
    case bare

    /// Message colours the person chose stay as chosen: Paper changes only Halo's own. Over a picture, received text needs
    /// a bubble to be readable.
    public static func style(isOwn: Bool, paper: Bool, theme: HaloBubbleTheme, hasBackdrop: Bool) -> HaloTextBubbleStyle {
        guard paper, theme == .halo else { return .filled }
        if isOwn { return .solid }
        return hasBackdrop ? .filled : .bare
    }
}

/// Metadata text inside a bubble: `textSecondary`, or light on a solid blue bubble, where grey can't be read.
public struct HaloBubbleSecondaryInk: ShapeStyle {
    public init() {}

    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.haloOnSolidBubble ? HaloColor.onPaperOwn.opacity(Self.solidOpacity) : HaloColor.textSecondary
    }

    /// Public so a test can pin its contrast on the blue.
    public static let solidOpacity = 0.9
}

/// Links, quote bars and actions inside a bubble: `accent`, or light on a solid blue bubble, where blue would vanish.
public struct HaloBubbleAccentInk: ShapeStyle {
    public init() {}

    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.haloOnSolidBubble ? HaloColor.onPaperOwn : HaloColor.accent
    }
}

/// A page that isn't a list: `bgSecondary` grey, or white in the Paper look.
public struct HaloPageFill: ShapeStyle {
    public init() {}

    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.haloPaper ? HaloColor.bgPrimary : HaloColor.bgSecondary
    }
}

/// Chips, fields and cards that stand on a page: `bgSecondary` grey, or pale blue in the Paper look.
public struct HaloSurfaceFill: ShapeStyle {
    public init() {}

    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.haloPaper ? HaloColor.paperCard : HaloColor.bgSecondary
    }
}

/// The sidebar of the Paper look: a white panel that floats just inside the edges of a white column.
public struct HaloPaperPanel: View {
    /// How far the panel stands in from its column; a row that scrolls sideways has to end there too.
    public static let inset: CGFloat = 6
    public init() {}

    public var body: some View {
        ZStack {
            HaloColor.bgPrimary
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(HaloColor.bgPrimary)
                .shadow(color: HaloColor.paperOwn.opacity(0.13), radius: 5, y: 1)
                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(HaloColor.paperOwnCard) }
                .padding(Self.inset)
        }
    }
}

public extension AttributedString {
    /// On a blue bubble a link has the colour of the text around it, so it is underlined.
    func underliningLinks() -> AttributedString {
        var result = self
        for run in runs where run.link != nil { result[run.range].underlineStyle = .single }
        return result
    }
}

public extension View {
    /// Dresses the content of a text bubble for its style. A solid bubble holds the inks of the dark appearance, so names,
    /// quotes and code keep their contrast on the blue; the message's fill itself goes outside of this.
    func haloTextBubbleInks(_ style: HaloTextBubbleStyle) -> some View {
        modifier(TextBubbleInksModifier(isSolid: style == .solid))
    }
}

private struct TextBubbleInksModifier: ViewModifier {
    let isSolid: Bool

    func body(content: Content) -> some View {
        if isSolid {
            content
                .foregroundStyle(HaloColor.onPaperOwn)
                .tint(HaloColor.onPaperOwn)
                .environment(\.haloOnSolidBubble, true)
                .environment(\.colorScheme, .dark)
        } else {
            content
        }
    }
}
