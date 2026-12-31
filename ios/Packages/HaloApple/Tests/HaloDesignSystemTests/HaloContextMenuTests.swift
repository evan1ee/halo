#if canImport(UIKit)
@testable import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

/// A long press on a message lifts and offers a menu for that message alone, never its whole row.
@MainActor
struct HaloContextMenuTests {
    private static let bubble = CGRect(x: 700, y: 10, width: 80, height: 40)

    /// A 900-point-wide row with one message at its trailing end, as an own message sits on iPad.
    private func row(entries: [[HaloMenuEntry]] = [[HaloMenuEntry(title: "Reply")]]) -> (window: UIWindow, cell: UICollectionViewCell, anchor: HaloMenuAnchorView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        let cell = UICollectionViewCell(frame: CGRect(x: 0, y: 100, width: 900, height: 60))
        let anchor = HaloMenuAnchorView(frame: Self.bubble)
        anchor.sections = { entries }
        window.addSubview(cell)
        cell.contentView.addSubview(anchor)
        return (window, cell, anchor)
    }

    private func interaction(of cell: UICollectionViewCell) throws -> UIContextMenuInteraction {
        try #require(cell.interactions.compactMap { $0 as? UIContextMenuInteraction }.first)
    }

    @Test func onlyTheMessageIsLifted() throws {
        let (window, cell, anchor) = row()
        defer { withExtendedLifetime(window) {} }
        let preview = try #require(anchor.preview(in: cell))
        #expect(preview.parameters.visiblePath?.bounds == Self.bubble)
        anchor.outset = 8
        #expect(anchor.preview(in: cell)?.parameters.visiblePath?.bounds == Self.bubble.insetBy(dx: -8, dy: -8))
    }

    @Test func theMenuOpensOnTheMessageAndNotBesideIt() throws {
        let (window, cell, anchor) = row()
        defer { withExtendedLifetime(window) {} }
        let interaction = try interaction(of: cell)
        #expect(anchor.contextMenuInteraction(interaction, configurationForMenuAtLocation: CGPoint(x: 740, y: 30)) != nil)
        #expect(anchor.contextMenuInteraction(interaction, configurationForMenuAtLocation: CGPoint(x: 100, y: 30)) == nil)
    }

    @Test func aMessageWithNothingToOfferHasNoMenu() throws {
        let (window, cell, anchor) = row(entries: [])
        defer { withExtendedLifetime(window) {} }
        #expect(anchor.contextMenuInteraction(try interaction(of: cell), configurationForMenuAtLocation: CGPoint(x: 740, y: 30)) == nil)
    }

    /// The list reuses its cells: a menu left on one would open for a message that is gone.
    @Test func leavingTheRowTakesTheMenuAway() {
        let (window, cell, anchor) = row()
        defer { withExtendedLifetime(window) {} }
        anchor.removeFromSuperview()
        #expect(!cell.interactions.contains { $0 is UIContextMenuInteraction })
    }

    /// Holding the space beside a message lifted the whole row, and a dragged message took the row's white band along.
    @Test func onlyTheMessageIsDragged() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        let cell = UICollectionViewCell(frame: CGRect(x: 0, y: 100, width: 900, height: 60))
        let anchor = HaloDragAnchorView(frame: Self.bubble)
        anchor.provider = { HaloDragAnchorView.provider(for: "See you there") }
        window.addSubview(cell)
        cell.contentView.addSubview(anchor)
        #expect(cell.interactions.contains { $0 is UIDragInteraction })
        #expect(anchor.items(at: CGPoint(x: 100, y: 30), in: cell).isEmpty)
        let item = try #require(anchor.items(at: CGPoint(x: 740, y: 30), in: cell).first)
        #expect(item.itemProvider.canLoadObject(ofClass: NSString.self))
        #expect(anchor.liftPreview(in: cell)?.parameters.visiblePath?.bounds == Self.bubble)
        anchor.removeFromSuperview()
        #expect(!cell.interactions.contains { $0 is UIDragInteraction })
    }

    @Test func entriesKeepTheirOrderSectionsAndWarnings() throws {
        let elements = HaloMenuAnchorView.elements([
            [HaloMenuEntry(title: "Reply"), HaloMenuEntry(title: "React", children: [[HaloMenuEntry(title: "👍")]])],
            [HaloMenuEntry(title: "Delete", isDestructive: true)],
        ])
        let sections = elements.compactMap { $0 as? UIMenu }
        #expect(sections.map { $0.children.map(\.title) } == [["Reply", "React"], ["Delete"]])
        #expect(sections.allSatisfy { $0.options.contains(.displayInline) })
        let delete = try #require(sections.last?.children.first as? UIAction)
        #expect(delete.attributes.contains(.destructive))
        #expect(sections.first?.children.last is UIMenu)
    }
}
#endif
