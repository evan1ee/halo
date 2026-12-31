import CoreGraphics

/// Spacing scale in points.
public enum HaloSpacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
}

/// Corner radius scale in points.
public enum HaloRadius {
    /// 6 pt — chips
    public static let small: CGFloat = 6
    /// 12 pt — cards and form fields
    public static let medium: CGFloat = 12
    /// 16 pt — large interactive cards and quick-action tiles
    public static let card: CGFloat = 16
    /// 18 pt — message bubbles (continuous corners)
    public static let bubble: CGFloat = 18
    /// 22 pt — composer and search pills
    public static let composer: CGFloat = 22
    /// 6 pt — inner stacked corners between consecutive bubbles in a sender run
    public static let bubbleGrouped: CGFloat = 6
    /// 4 pt — subtle tail anchor corner on the last bubble of a sender run
    public static let bubbleTail: CGFloat = 4
    /// 24 pt — sheets
    public static let sheet: CGFloat = 24
}

/// Adaptive width and column metrics for iPad and Mac windows.
public enum HaloLayout {
    public static let timelineMaxWidth: CGFloat = 780
    public static let detailContentMaxWidth: CGFloat = 680
    public static let collectionGridMaxWidth: CGFloat = 820
    public static let sidebarMinWidth: CGFloat = 290
    public static let sidebarIdealWidth: CGFloat = 324
    public static let sidebarMaxWidth: CGFloat = 390
    /// The widest a text bubble gets on iPad and Mac, so long messages keep a readable line length.
    public static let textBubbleMaxWidth: CGFloat = 520
    public static let composerPopoverWidth: CGFloat = 376
    public static let composerPopoverHeight: CGFloat = 420
}
