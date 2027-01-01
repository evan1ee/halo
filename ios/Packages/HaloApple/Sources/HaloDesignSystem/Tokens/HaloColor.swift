import SwiftUI

/// Semantic colour tokens.
///
/// Backed by `Colors.xcassets` in `HaloDesignSystem` with Light, Dark, and Increase Contrast variants.
/// Feature views and the app composition root use these tokens instead of raw system colours.
public enum HaloColor {
    /// Primary screen background (`bg.primary`).
    public static let bgPrimary = Color("BgPrimary", bundle: .module)
    /// Grouped backgrounds and composer (`bg.secondary`).
    public static let bgSecondary = Color("BgSecondary", bundle: .module)
    /// Sheets and panels (`bg.elevated`).
    public static let bgElevated = Color("BgElevated", bundle: .module)

    /// Body text (`text.primary`).
    public static let textPrimary = Color("TextPrimary", bundle: .module)
    /// Metadata and timestamps (`text.secondary`).
    public static let textSecondary = Color("TextSecondary", bundle: .module)

    /// Primary actions, own bubbles, links (`accent`, system blue).
    public static let accent = Color("Accent", bundle: .module)
    /// Small accent text on message surfaces, where `accent` is too light to read (`accent.ink`).
    public static let accentInk = Color("AccentInk", bundle: .module)
    /// Text and glyphs on an `accent` or `accentInk` fill (`onAccent`).
    public static let onAccent = Color("OnAccent", bundle: .module)

    /// Unread badge fill (`attention`, burnt orange).
    public static let attention = Color("Attention", bundle: .module)
    /// Count on the unread badge (`onAttention`).
    public static let onAttention = Color("OnAttention", bundle: .module)

    /// Mention badge fill (`mention`).
    public static let mention = Color("Mention", bundle: .module)
    /// Count on the mention badge (`onMention`).
    public static let onMention = Color("OnMention", bundle: .module)

    /// Completed, sent (`success`).
    public static let success = Color("Success", bundle: .module)
    /// Pending, unverified (`warning`, amber — distinct from `attention`).
    public static let warning = Color("Warning", bundle: .module)
    /// Failed, destructive (`danger`).
    public static let danger = Color("Danger", bundle: .module)

    /// Own message bubble fill (`bubble.own`).
    public static let bubbleOwn = Color("BubbleOwn", bundle: .module)
    /// Others' message bubble fill (`bubble.other`).
    public static let bubbleOther = Color("BubbleOther", bundle: .module)
    /// The lighter card a reply quotes its original in, inside either bubble (`bubble.quote`).
    public static let bubbleQuote = Color("BubbleQuote", bundle: .module)

    /// The person's own text bubble in the Paper look of iPad and Mac: solid blue with `onPaperOwn` text (`paper.own`).
    public static let paperOwn = Color("PaperOwn", bundle: .module)
    /// Text on `paperOwn`, which is dark enough for white in both appearances (`onAccent` turns dark in dark mode).
    public static let onPaperOwn = Color.white
    /// The person's own polls, files and cards in the Paper look: pale, so what they hold keeps its ink (`paper.ownCard`).
    public static let paperOwnCard = Color("PaperOwnCard", bundle: .module)
    /// A surface on white paper: others' cards, fields and chips, where a phone uses grey (`paper.card`).
    public static let paperCard = Color("PaperCard", bundle: .module)

    /// Full-screen media viewer backdrop (always dark for photo/video legibility).
    public static let mediaBackdrop = Color.black
    /// Translucent dark scrim behind media chrome and duration badges.
    public static let mediaOverlayBackground = Color.black.opacity(0.62)
    /// High-contrast foreground on media overlays and dark viewer chrome.
    public static let mediaOverlayForeground = Color.white

    /// Night-sky backdrop gradient stops for silent effect previews (always dark for particle legibility).
    public static let effectPreviewNightTop = Color(red: 0.05, green: 0.06, blue: 0.16)
    public static let effectPreviewNightBottom = Color(red: 0.12, green: 0.1, blue: 0.24)

    /// Asset bundle for every semantic colour token (used by contrast tests).
    public static let assetBundle: Bundle = .module
}
