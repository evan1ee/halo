#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

/// AC-UX-9 (M21-5): the composer's round buttons and the panel tabs have a fixed place, so like the system's bars they stop
/// growing before their symbols and titles overlap or truncate (the large content viewer shows them big instead).
@Suite("Composer controls at the largest text sizes")
@MainActor
struct ComposerLargeTextTests {
    @Test("a composer symbol doesn't outgrow its 44 pt place", arguments: ["paperclip", "face.smiling", "keyboard"])
    func glyph(symbol: String) throws {
        let glyph = ComposerGlyph(symbol, font: HaloTypography.title)
        #expect(try pixels(glyph, typeSize: .accessibility5) == pixels(glyph, typeSize: .xxLarge))
        #expect(try pixels(glyph, typeSize: .xxLarge) != pixels(glyph, typeSize: .xSmall), "The render shows the symbol")
    }

    @Test("three panel tabs fit a narrow iPhone with their whole titles at the largest size")
    func panelTabs() {
        let tabs = PanelTabPill(
            items: Tab.allCases.map { PanelTabPill.Item(tab: $0, title: $0.rawValue, identifier: $0.rawValue) },
            selection: .constant(Tab.stickers))
        #expect(idealWidth(tabs, typeSize: .accessibility5) <= 375)
        #expect(idealWidth(tabs, typeSize: .accessibility5) == idealWidth(tabs, typeSize: .xxxLarge))
        #expect(idealWidth(tabs, typeSize: .xxxLarge) > idealWidth(tabs, typeSize: .large), "The titles are measured")
    }

    private enum Tab: String, CaseIterable, Identifiable {
        case emoji = "Emoji", gifs = "GIFs", stickers = "Stickers"
        var id: String { rawValue }
    }

    private func idealWidth(_ view: some View, typeSize: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.fixedSize().environment(\.dynamicTypeSize, typeSize))
        return host.sizeThatFits(in: CGSize(width: 10_000, height: 10_000)).width
    }

    private func pixels(_ view: some View, typeSize: DynamicTypeSize) throws -> Data {
        let renderer = ImageRenderer(content: view.frame(width: 140, height: 140).environment(\.dynamicTypeSize, typeSize))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }
}
#endif
