#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import HaloDesignSystem

@MainActor
@Suite("Wide window layout (iPad and Mac)")
struct WideLayoutTests {
    private func size(_ view: some View, offered width: CGFloat) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
    }

    @Test("a short message stays as narrow as its text in a wide window")
    func shortContentIsNotWidened() {
        let text = Text(verbatim: "Hi")
        let natural = size(text, offered: 900)
        let hugged = size(text.haloHuggingMaxWidth(HaloLayout.textBubbleMaxWidth), offered: 900)
        #expect(abs(hugged.width - natural.width) < 1, "\(hugged.width) instead of \(natural.width)")
    }

    @Test("a long message wraps at the maximum width, and nil sets no limit")
    func longContentIsCapped() {
        let text = Text(verbatim: String(repeating: "word ", count: 80))
        let capped = size(text.haloHuggingMaxWidth(300), offered: 900)
        let free = size(text.haloHuggingMaxWidth(nil), offered: 900)
        #expect(capped.width <= 300)
        #expect(free.width > 300)
        #expect(capped.height > free.height)
        #expect(size(text.haloHuggingMaxWidth(300), offered: 200).width <= 200, "a narrower offer still wins")
    }

    @Test("the readable column is centred on what can be seen beside the sidebar and the inspector")
    func readableColumnCountsTheSidebar() {
        let column = HaloReadableColumn(width: 860, safeAreaLeading: 320, safeAreaTrailing: 0, maxWidth: 680, isRegularWidth: true)
        #expect(column.leading == CGFloat(410))
        #expect(column.trailing == CGFloat(90))
        let inspector = HaloReadableColumn(width: 500, safeAreaLeading: 320, safeAreaTrailing: 300, maxWidth: 680, isRegularWidth: true)
        #expect(inspector.leading == 320 + HaloSpacing.l)
        #expect(inspector.trailing == 300 + HaloSpacing.l)
    }

    @Test("a compact screen keeps the standard margins")
    func readableColumnOnCompactWidth() {
        let column = HaloReadableColumn(width: 393, safeAreaLeading: 0, safeAreaTrailing: 0, maxWidth: 680, isRegularWidth: false)
        #expect(column.leading == HaloSpacing.l && column.trailing == HaloSpacing.l)
    }
}
#endif
