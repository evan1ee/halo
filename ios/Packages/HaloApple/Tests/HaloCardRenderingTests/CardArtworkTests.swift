import HaloDomain
import HaloFoundation
import Testing
@testable import HaloCardRendering

@Suite("Card artworks and templates (ADR-0030)")
struct CardArtworkTests {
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
}
