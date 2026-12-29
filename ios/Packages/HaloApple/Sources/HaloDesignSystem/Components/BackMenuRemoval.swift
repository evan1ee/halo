#if canImport(UIKit)
import ObjectiveC
import UIKit

/// Stops the back button from opening iOS's back-history menu when held. Halo's screens draw their own headers and
/// mostly have no navigation title, so that menu was a long blank bubble. SwiftUI has no switch for it, and a
/// per-screen hook would miss the next screen or sheet someone adds, so this covers every navigation item at once.
@MainActor
public enum BackMenuRemoval {
    /// Call once, at launch. Calling it again does nothing.
    public static func install() { _ = installed }

    private static let installed: Void = {
        guard
            let original = class_getInstanceMethod(UINavigationItem.self, #selector(getter: UINavigationItem.backBarButtonItem)),
            let replacement = class_getInstanceMethod(UINavigationItem.self, #selector(getter: UINavigationItem.haloBackBarButtonItem))
        else { return }
        method_exchangeImplementations(original, replacement)
    }()
}

/// UIKit sets a menu on the back item itself, so refusing the value is what keeps it empty.
private final class MenulessBackItem: UIBarButtonItem {
    override var menu: UIMenu? {
        get { nil }
        set {}
    }
}

extension UINavigationItem {
    private static var haloBackItemKey: UInt8 = 0

    @objc fileprivate var haloBackBarButtonItem: UIBarButtonItem? {
        // The implementations are exchanged, so this calls UIKit's own getter.
        if let own = self.haloBackBarButtonItem { return own }
        if let made = objc_getAssociatedObject(self, &Self.haloBackItemKey) as? UIBarButtonItem { return made }
        let made = MenulessBackItem(title: nil, style: .plain, target: nil, action: nil)
        objc_setAssociatedObject(self, &Self.haloBackItemKey, made, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return made
    }
}
#endif
