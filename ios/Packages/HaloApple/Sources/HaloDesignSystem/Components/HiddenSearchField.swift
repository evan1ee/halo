#if os(iOS)
import SwiftUI
import UIKit

public extension View {
    /// Starts a list with the search field above it out of sight; pulling the list down shows it. iOS hides a
    /// `navigationBarDrawer` field only once the list is scrolled, and SwiftUI has no way to ask for more.
    /// Put it on the list, or on the screen around it.
    func haloSearchHiddenUntilPulled(_ isHidden: Bool = true) -> some View {
        background {
            if isHidden { SearchFieldTuck().accessibilityHidden(true) }
        }
    }
}

private struct SearchFieldTuck: UIViewRepresentable {
    func makeUIView(context: Context) -> SearchFieldTuckView { SearchFieldTuckView() }
    func updateUIView(_ view: SearchFieldTuckView, context: Context) {}
}

private final class SearchFieldTuckView: UIView {
    /// Once: after that the field is where the person left it.
    private var isDone = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // SwiftUI gives the bar its search field after the list is in the window.
        if window != nil, !isDone { attempt(20) }
    }

    private func attempt(_ left: Int) {
        guard !isDone, window != nil, left > 0 else { return }
        if tuck() { return }
        DispatchQueue.main.async { [weak self] in self?.attempt(left - 1) }
    }

    /// Scrolls the list by the field's height, which is how a person's own scroll hides it. False while there is no field yet.
    private func tuck() -> Bool {
        guard let search = searchController(), let list = nearestScrollView() else { return false }
        list.window?.layoutIfNeeded()
        let height = search.searchBar.frame.height, top = -list.adjustedContentInset.top
        guard height > 0, list.bounds.height > 0 else { return false }
        isDone = true
        // Already scrolled, in use or opened by a shortcut: leave it.
        guard !search.isActive, !list.isTracking, abs(list.contentOffset.y - top) < 1 else { return true }
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: top + height), animated: false)
        return true
    }

    private func searchController() -> UISearchController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController, let search = controller.navigationItem.searchController { return search }
            if let bar = current as? UINavigationController { return bar.topViewController?.navigationItem.searchController }
            responder = current.next
        }
        return nil
    }

    private func nearestScrollView() -> UIScrollView? {
        func find(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            for child in view.subviews { if let scroll = find(in: child) { return scroll } }
            return nil
        }
        var ancestor = superview
        while let view = ancestor {
            if let scroll = find(in: view) { return scroll }
            if view.next is UIViewController { return nil }
            ancestor = view.superview
        }
        return nil
    }
}
#endif
