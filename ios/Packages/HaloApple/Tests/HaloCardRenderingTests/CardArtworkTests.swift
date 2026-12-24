import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloCardRendering

@Suite("Card artworks and templates (ADR-0030)")
struct CardArtworkTests {
    private static func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        func lum(_ c: (Double, Double, Double)) -> Double {
            func lin(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
        }
        let x = lum(a), y = lum(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    private static func mix(_ top: (Double, Double, Double), _ alpha: Double, over bg: (Double, Double, Double)) -> (Double, Double, Double) {
        (top.0 * alpha + bg.0 * (1 - alpha), top.1 * alpha + bg.1 * (1 - alpha), top.2 * alpha + bg.2 * (1 - alpha))
    }
    @Test("every category has a default artwork, and an unknown id falls back to it")
    func defaults() {
        for category in CardModule.Category.allCases {
            let fallback = CardArtwork.defaultArtwork(for: category)
            #expect(CardArtwork.allCases.contains(fallback))
            #expect(CardArtwork.resolve("from-the-future", category: category) == fallback)
            #expect(CardArtwork.resolve("", category: category) == fallback)
        }
    }

    @Test("a known id resolves to itself, whatever the category")
    func known() {
        for artwork in CardArtwork.allCases {
            #expect(CardArtwork.resolve(artwork.rawValue, category: .gift) == artwork)
        }
    }

    @Test("there are 8 to 10 artworks, each with nine mesh colours and a name")
    func catalogue() {
        #expect((8...10).contains(CardArtwork.allCases.count))
        for artwork in CardArtwork.allCases {
            #expect(artwork.colors.count == 9)
            #expect(!artwork.displayName.isEmpty)
        }
    }

    @Test("templates: about a dozen across all eight categories, unique ids, valid as card titles and descriptions")
    func templates() {
        let presets = CardTemplate.presets
        #expect(presets.count >= 12)
        #expect(Set(presets.map(\.id)).count == presets.count)
        #expect(Set(presets.map(\.category)) == Set(CardModule.Category.allCases))
        for template in presets {
            #expect(CardModule.isValidText(template.title, limit: CardModule.maximumTitleLength), "\(template.id)")
            #expect(CardModule.isValidText(template.description, limit: CardModule.maximumDescriptionLength), "\(template.id)")
            #expect(template.emoji.count == 1, "\(template.id)")
            #expect(!template.localizedTitle.isEmpty && !template.localizedDescription.isEmpty)
        }
        #expect(CardTemplate.all.first?.isCustom == true)
    }

    @Test("a template builds a valid root")
    func rootFromTemplate() throws {
        for template in CardTemplate.presets {
            let root = CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: template.id, category: template.category,
                                       title: template.title, description: template.description,
                                       art: .init(template: template.artwork.rawValue, emoji: template.emoji),
                                       recipient: try UserID("@bob:x.org"), expiresAt: nil)
            _ = try CardModule.outgoingRoot(root, recipientName: "Bob")
        }
    }

    @Test("every card artwork keeps foreground text at WCAG AA across all 9 mesh stops with its hue-matched scrim")
    func artworksMeetContrastAA() {
        for artwork in CardArtwork.allCases {
            let scrim = Self.rgb(artwork.scrimSpec.hex)
            let ink: (Double, Double, Double) = artwork.usesDarkText ? (0.14, 0.14, 0.14) : (1, 1, 1)
            for stopHex in artwork.colorHexStops {
                let stop = Self.rgb(stopHex)
                let top = Self.mix(scrim, artwork.scrimSpec.top, over: stop)
                let bottom = Self.mix(scrim, artwork.scrimSpec.bottom, over: stop)
                #expect(Self.contrast(ink, top) >= 4.5, "\(artwork) top stop \(String(stopHex, radix: 16))")
                #expect(Self.contrast(ink, bottom) >= 4.5, "\(artwork) bottom stop \(String(stopHex, radix: 16))")
            }
        }
    }
}
