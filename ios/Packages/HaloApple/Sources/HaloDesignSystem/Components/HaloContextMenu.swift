import CoreTransferable
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// One item of a context menu: an action, or a submenu when it has `children`.
public struct HaloMenuEntry {
    public let title: String
    public let subtitle: String?
    public let symbol: String?
    public let isDestructive: Bool
    public let identifier: String?
    public let children: [[HaloMenuEntry]]
    public let action: @MainActor () -> Void

    public init(
        title: String, subtitle: String? = nil, symbol: String? = nil, isDestructive: Bool = false, identifier: String? = nil,
        children: [[HaloMenuEntry]] = [], action: @escaping @MainActor () -> Void = {}
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.isDestructive = isDestructive
        self.identifier = identifier
        self.children = children
        self.action = action
    }
}

public extension View {
    /// Gives this view alone a context menu, also where it is one part of a list's row.
    ///
    /// SwiftUI's `contextMenu` inside a `List` belongs to the whole row: a long press on a message lifted the full width, which on
    /// iPad and Mac runs on beneath the sidebar, and opened the menu over the chat list. `contentShape(.contextMenuPreview)`
    /// doesn't change that (tried 2026-12-31), so the menu is UIKit's, on the list's cell, and lifts only this view's frame.
    /// `outset` adds room around it. `sections` is asked each time the menu opens, so it offers what holds then.
    @ViewBuilder
    func haloContextMenu(cornerRadius: CGFloat, outset: CGFloat = 0, sections: @escaping () -> [[HaloMenuEntry]]) -> some View {
        #if canImport(UIKit)
        background { HaloContextMenuAnchor(cornerRadius: cornerRadius, outset: outset, sections: sections) }
        #else
        self
        #endif
    }

    /// Lets this view alone be dragged out, on iPad and Mac, also where it is one part of a list's row.
    ///
    /// SwiftUI's `draggable` inside a `List` makes the whole row draggable: holding the empty space beside a message lifted the full
    /// width, and a dragged message took that white band along. On iPhone a hold opens the message's actions, so nothing is draggable.
    /// `item` is asked when a drag starts.
    @ViewBuilder
    func haloDraggable<Item: Transferable & Sendable>(cornerRadius: CGFloat, item: @escaping () -> Item) -> some View {
        #if canImport(UIKit)
        if UIDevice.current.userInterfaceIdiom == .pad {
            background { HaloDragAnchor(cornerRadius: cornerRadius, provider: { HaloDragAnchorView.provider(for: item()) }) }
        } else {
            self
        }
        #else
        draggable(item())
        #endif
    }
}

#if canImport(UIKit)
private struct HaloDragAnchor: UIViewRepresentable {
    let cornerRadius: CGFloat
    let provider: () -> NSItemProvider

    func makeUIView(context: Context) -> HaloDragAnchorView { HaloDragAnchorView() }

    func updateUIView(_ view: HaloDragAnchorView, context: Context) {
        view.cornerRadius = cornerRadius
        view.provider = provider
        view.attach()
    }

    static func dismantleUIView(_ view: HaloDragAnchorView, coordinator: ()) { view.detach() }
}

private struct HaloContextMenuAnchor: UIViewRepresentable {
    let cornerRadius: CGFloat
    let outset: CGFloat
    let sections: () -> [[HaloMenuEntry]]

    func makeUIView(context: Context) -> HaloMenuAnchorView { HaloMenuAnchorView() }

    func updateUIView(_ view: HaloMenuAnchorView, context: Context) {
        view.cornerRadius = cornerRadius
        view.outset = outset
        view.sections = sections
        view.attach()
    }

    static func dismantleUIView(_ view: HaloMenuAnchorView, coordinator: ()) { view.detach() }
}

/// Marks where the view with the menu or the drag is. Touches pass through it to that view, so the interaction sits on a view
/// around both.
class HaloInteractionAnchorView: UIView {
    var cornerRadius: CGFloat = 0
    var outset: CGFloat = 0
    /// Made once by the subclass.
    fileprivate var interaction: (any UIInteraction)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { detach() } else { attach() }
    }

    func attach() {
        guard window != nil, let interaction, let host = Self.host(of: self), interaction.view !== host else { return }
        detach()
        host.addInteraction(interaction)
    }

    func detach() {
        guard let interaction else { return }
        interaction.view?.removeInteraction(interaction)
    }

    /// The list's cell, or outside a list the outermost view of the page.
    private static func host(of view: UIView) -> UIView? {
        var outermost: UIView?
        var next = view.superview
        while let current = next, !(current is UIWindow) {
            if current is UICollectionViewCell { return current }
            outermost = current
            next = current.superview
        }
        return outermost
    }

    /// Whether a touch at `location` in the view with the interaction is on the marked view.
    fileprivate func isTouched(at location: CGPoint, in host: UIView?) -> Bool {
        guard let host else { return false }
        return bounds.contains(convert(location, from: host))
    }

    /// The marked view's outline in `host`: only what is inside it is lifted, and the system places a menu beside that.
    func liftedPath(in host: UIView) -> UIBezierPath? {
        guard host.window != nil, isDescendant(of: host) else { return nil }
        return UIBezierPath(roundedRect: convert(bounds.insetBy(dx: -outset, dy: -outset), to: host), cornerRadius: cornerRadius)
    }
}

final class HaloDragAnchorView: HaloInteractionAnchorView, UIDragInteractionDelegate {
    var provider: () -> NSItemProvider? = { nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        let drag = UIDragInteraction(delegate: self)
        drag.isEnabled = true
        interaction = drag
    }

    static func provider(for item: some Transferable & Sendable) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.register(item)
        return provider
    }

    func items(at location: CGPoint, in host: UIView?) -> [UIDragItem] {
        guard isTouched(at: location, in: host), let provider = provider() else { return [] }
        return [UIDragItem(itemProvider: provider)]
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        guard let host = interaction.view else { return [] }
        return items(at: session.location(in: host), in: host)
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession) -> UITargetedDragPreview? {
        liftPreview(in: interaction.view)
    }

    func dragInteraction(
        _ interaction: UIDragInteraction, previewForCancelling item: UIDragItem, withDefault defaultPreview: UITargetedDragPreview
    ) -> UITargetedDragPreview? { liftPreview(in: interaction.view) }

    func liftPreview(in host: UIView?) -> UITargetedDragPreview? {
        guard let host, let path = liftedPath(in: host) else { return nil }
        let parameters = UIDragPreviewParameters()
        parameters.visiblePath = path
        return UITargetedDragPreview(view: host, parameters: parameters)
    }
}

final class HaloMenuAnchorView: HaloInteractionAnchorView, UIContextMenuInteractionDelegate {
    var sections: () -> [[HaloMenuEntry]] = { [] }

    override init(frame: CGRect) {
        super.init(frame: frame)
        interaction = UIContextMenuInteraction(delegate: self)
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard isTouched(at: location, in: interaction.view) else { return nil }
        let sections = sections()
        guard !sections.isEmpty else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in UIMenu(children: Self.elements(sections)) }
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier identifier: any NSCopying
    ) -> UITargetedPreview? { preview(in: interaction.view) }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier identifier: any NSCopying
    ) -> UITargetedPreview? { preview(in: interaction.view) }

    func preview(in host: UIView?) -> UITargetedPreview? {
        guard let host, let path = liftedPath(in: host) else { return nil }
        let parameters = UIPreviewParameters()
        parameters.visiblePath = path
        return UITargetedPreview(view: host, parameters: parameters)
    }

    static func elements(_ sections: [[HaloMenuEntry]]) -> [UIMenuElement] {
        sections.map { UIMenu(options: .displayInline, children: $0.map(element)) }
    }

    private static func element(_ entry: HaloMenuEntry) -> UIMenuElement {
        let image = entry.symbol.flatMap { UIImage(systemName: $0) }
        if !entry.children.isEmpty { return UIMenu(title: entry.title, image: image, children: elements(entry.children)) }
        let action = UIAction(title: entry.title, subtitle: entry.subtitle, image: image, attributes: entry.isDestructive ? .destructive : []) { _ in entry.action() }
        action.accessibilityIdentifier = entry.identifier
        return action
    }
}
#endif
