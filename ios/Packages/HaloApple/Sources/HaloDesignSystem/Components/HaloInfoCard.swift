import SwiftUI

/// Where the floating chat info card stands on iPad and Mac.
public enum InfoCardLayout {
    public static let width: CGFloat = 340
    public static let maxHeight: CGFloat = 720
    public static let margin: CGFloat = 14
    /// Under the chat's top bar, so the button that opened the card still closes it.
    public static let top: CGFloat = 58
    /// Clear of the message field.
    public static let bottom: CGFloat = 76
    /// The least width messages keep beside the card. A narrower chat runs on under it, as under any popover.
    public static let minimumMessageWidth: CGFloat = 420

    /// How far messages step aside for a card covering `card` points of a page `page` wide.
    public static func messageInset(page: CGFloat, card: CGFloat) -> CGFloat {
        page - card >= minimumMessageWidth ? card : 0
    }
}

public extension View {
    /// The card's surface: white on a plain page, clear glass over a chat's picture.
    func haloInfoCard(overPicture: Bool) -> some View {
        modifier(InfoCardSurface(overPicture: overPicture))
    }
}

private struct InfoCardSurface: ViewModifier {
    let overPicture: Bool
    private var shape: RoundedRectangle { .rect(cornerRadius: 28, style: .continuous) }

    func body(content: Content) -> some View {
        content
            .clipShape(shape)
            .background {
                if !overPicture { shape.fill(HaloColor.bgPrimary) }
            }
            .haloGlass(.regular, in: shape)
            .shadow(color: HaloColor.paperOwn.opacity(0.14), radius: 24, y: 10)
    }
}
