#if canImport(UIKit)
import Foundation
@testable import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor @Suite("Message colours")
struct HaloBubbleThemeTests {
    @Test("both sides of every pair hold primary and secondary text at AA, also on a reply's quote card", arguments: HaloBubbleTheme.allCases)
    func textIsReadable(theme: HaloBubbleTheme) throws {
        for dark in [false, true] {
            guard let fills = theme.fills(dark: dark) else { continue }  // Halo's own colours: ColorContrastTests
            let quote = try #require(UIColor(named: "BubbleQuote", in: HaloColor.assetBundle, compatibleWith: nil))
                .resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).cgColor.alpha
            for fill in [fills.sent, fills.received] {
                for ink in ["TextPrimary", "TextSecondary", "AccentInk"] {
                    let ratio = ColorMath.contrast(try ColorMath.token(ink, dark: dark), fill)
                    #expect(ratio >= 4.5, "\(theme) dark=\(dark) \(ink) \(ratio)")
                }
                let card = ColorMath.mix(try ColorMath.token("BubbleQuote", dark: dark), quote, over: fill)
                #expect(ColorMath.contrast(try ColorMath.token("TextPrimary", dark: dark), card) >= 4.5, "\(theme) dark=\(dark) quote")
            }
        }
    }

    @Test("sent and received are told apart by colour, not only by side", arguments: HaloBubbleTheme.allCases)
    func sidesDiffer(theme: HaloBubbleTheme) throws {
        for dark in [false, true] {
            guard let (a, b) = theme.fills(dark: dark) else { continue }
            let distance = ((a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b)).squareRoot()
            #expect(distance >= 0.08, "\(theme) dark=\(dark) \(distance)")
        }
    }

    @Test("a fill follows the chosen pair, the side and Dark Mode")
    func fillResolves() {
        func resolved(_ theme: HaloBubbleTheme, isOwn: Bool, _ scheme: ColorScheme) -> Color {
            var environment = EnvironmentValues()
            environment.haloBubbleTheme = theme
            environment.colorScheme = scheme
            return HaloBubbleFill(isOwn: isOwn).resolve(in: environment)
        }
        #expect(resolved(.halo, isOwn: true, .light) == HaloColor.bubbleOwn)
        #expect(resolved(.halo, isOwn: false, .dark) == HaloColor.bubbleOther)
        let ocean = [resolved(.ocean, isOwn: true, .light), resolved(.ocean, isOwn: false, .light),
                     resolved(.ocean, isOwn: true, .dark), resolved(.ocean, isOwn: false, .dark)]
        #expect(Set(ocean).count == 4)
    }

    @Test("stored names stay valid: a rename would silently reset people's choice")
    func storedNames() {
        #expect(HaloBubbleTheme.allCases.map(\.rawValue)
            == ["halo", "ocean", "mint", "rose", "honey", "slate", "dusk", "garden", "sorbet"])
    }

    /// Every pair on every scene, to be looked at: `HALO_SNAPSHOT_DIR` writes the sheets.
    @Test func contactSheet() throws {
        for scheme in [ColorScheme.light, .dark] {
            let sheet = Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(HaloBubbleTheme.allCases) { theme in
                    GridRow {
                        ChatLookPreview().frame(width: 230)
                        ForEach(RoomBackdropScene.allCases) { ChatLookPreview(backdrop: .scene($0)).frame(width: 230) }
                    }
                    .environment(\.haloBubbleTheme, theme)
                }
            }
            .padding().background(HaloColor.bgSecondary).environment(\.colorScheme, scheme)
            let image = try #require(ImageRenderer(content: sheet).uiImage)
            #expect(image.size.width > 2000)
            if let directory = ProcessInfo.processInfo.environment["HALO_SNAPSHOT_DIR"] {
                try image.pngData()?.write(to: URL(fileURLWithPath: directory).appendingPathComponent("message-colors-\(scheme == .dark ? "dark" : "light").png"))
            }
        }
    }
}
#endif
