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
    /// 12 pt — cards
    public static let medium: CGFloat = 12
    /// 18 pt — message bubbles (continuous corners)
    public static let bubble: CGFloat = 18
    /// 6 pt — inner stacked corners between consecutive bubbles in a sender run
    public static let bubbleGrouped: CGFloat = 6
    /// 4 pt — subtle tail anchor corner on the last bubble of a sender run
    public static let bubbleTail: CGFloat = 4
    /// 24 pt — sheets
    public static let sheet: CGFloat = 24
}
