import SwiftUI

/// Dynamic Type text styles.
///
/// Every text style scales with Dynamic Type; no fixed font sizes are used in feature views.
public enum HaloTypography {
    public static let largeTitle: Font = .largeTitle.bold()
    public static let title: Font = .title2.weight(.semibold)
    public static let title3: Font = .title3.weight(.semibold)
    public static let headline: Font = .headline
    public static let body: Font = .body
    public static let bodyEmphasis: Font = .body.weight(.semibold)
    public static let subheadline: Font = .subheadline
    public static let meta: Font = .footnote
    public static let caption: Font = .caption
    public static let captionEmphasis: Font = .caption.weight(.semibold)
    /// A sender's name over their message.
    public static let senderName: Font = .subheadline.weight(.semibold)
    public static let caption2: Font = .caption2
    public static let caption2Emphasis: Font = .caption2.weight(.semibold)
    public static let code: Font = .body.monospaced()
    public static let codeFootnote: Font = .footnote.monospaced()
    public static let codeMeta: Font = .caption.monospaced()
}
