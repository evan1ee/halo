#if canImport(UIKit)
import Foundation
@testable import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor @Suite("Paper look of iPad and Mac")
struct HaloPaperTests {
    @Test("own text is solid blue and received text has no bubble; over a picture received text gets one")
    func bubbleStyles() {
        #expect(HaloTextBubbleStyle.style(isOwn: true, paper: true, theme: .halo, hasBackdrop: false) == .solid)
        #expect(HaloTextBubbleStyle.style(isOwn: false, paper: true, theme: .halo, hasBackdrop: false) == .bare)
        #expect(HaloTextBubbleStyle.style(isOwn: true, paper: true, theme: .halo, hasBackdrop: true) == .solid)
        #expect(HaloTextBubbleStyle.style(isOwn: false, paper: true, theme: .halo, hasBackdrop: true) == .filled)
    }

    @Test("a phone, and message colours the person chose, stay as they are", arguments: [true, false])
    func unchangedElsewhere(isOwn: Bool) {
        #expect(HaloTextBubbleStyle.style(isOwn: isOwn, paper: false, theme: .halo, hasBackdrop: false) == .filled)
        for theme in HaloBubbleTheme.allCases where theme != .halo {
            #expect(HaloTextBubbleStyle.style(isOwn: isOwn, paper: true, theme: theme, hasBackdrop: false) == .filled)
        }
    }

    @Test("the greys turn to paper only in the Paper look")
    func fills() {
        var phone = EnvironmentValues()
        phone.colorScheme = .light
        var paper = phone
        paper.haloPaper = true
        #expect(HaloSurfaceFill().resolve(in: phone) == HaloColor.bgSecondary)
        #expect(HaloSurfaceFill().resolve(in: paper) == HaloColor.paperCard)
        #expect(HaloPageFill().resolve(in: phone) == HaloColor.bgSecondary)
        #expect(HaloPageFill().resolve(in: paper) == HaloColor.bgPrimary)
        #expect(HaloBubbleFill(isOwn: true).resolve(in: phone) == HaloColor.bubbleOwn)
        #expect(HaloBubbleFill(isOwn: true).resolve(in: paper) == HaloColor.paperOwnCard)
        #expect(HaloBubbleFill(isOwn: false).resolve(in: paper) == HaloColor.paperCard)
    }

    @Test("text, time and marks on the solid blue bubble meet AA in light and dark")
    func solidBubbleContrast() throws {
        for dark in [false, true] {
            let blue = try ColorMath.token("PaperOwn", dark: dark)
            let white = ColorMath.RGB(r: 1, g: 1, b: 1)
            #expect(ColorMath.contrast(white, blue) >= 4.5, "dark=\(dark) text")
            #expect(ColorMath.contrast(ColorMath.mix(white, HaloBubbleSecondaryInk.solidOpacity, over: blue), blue) >= 4.5, "dark=\(dark) time")
        }
    }

    @Test("text on the pale cards meets AA in light and dark", arguments: ["PaperOwnCard", "PaperCard"])
    func cardContrast(card: String) throws {
        for dark in [false, true] {
            let fill = try ColorMath.token(card, dark: dark)
            for ink in ["TextPrimary", "TextSecondary"] {
                #expect(ColorMath.contrast(try ColorMath.token(ink, dark: dark), fill) >= 4.5, "dark=\(dark) \(ink) on \(card)")
            }
        }
    }

    @Test("own text is white in both appearances, also where the accent's own text turns dark", arguments: [ColorScheme.light, .dark])
    func solidInks(scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        environment.haloOnSolidBubble = true
        #expect(HaloBubbleAccentInk().resolve(in: environment) == HaloColor.onPaperOwn)
        #expect(HaloColor.onPaperOwn == .white)
    }

    @Test("a link on the blue bubble is underlined, the rest is not")
    func linksAreUnderlined() throws {
        var text = AttributedString("see ")
        var link = AttributedString("example.org")
        link.link = URL(string: "https://example.org")
        text += link
        let runs = Array(text.underliningLinks().runs)
        #expect(runs.count == 2)
        #expect(runs.first?.underlineStyle == nil)
        #expect(runs.last?.underlineStyle == .single)
    }

    @Test("messages step aside for the info card only while enough of the page is left for them")
    func messageInset() {
        let card = InfoCardLayout.width + InfoCardLayout.margin
        let enough = InfoCardLayout.minimumMessageWidth + card
        #expect(InfoCardLayout.messageInset(page: enough, card: card) == card)
        #expect(InfoCardLayout.messageInset(page: enough - 1, card: card) == 0)
        #expect(InfoCardLayout.messageInset(page: enough, card: 0) == 0)
    }
}
#endif
