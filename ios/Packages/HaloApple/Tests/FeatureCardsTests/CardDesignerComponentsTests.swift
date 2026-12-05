#if canImport(SwiftUI) && canImport(UIKit)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI
import Testing
@testable import FeatureCards

@MainActor
@Suite("Card Designer components render cleanly")
struct CardDesignerComponentsTests {
    @Test("studio stage, template tiles, artwork swatches, and banners render in light and dark mode")
    func renderComponents() throws {
        let preview = CardFaceModel(
            title: "Breakfast in bed",
            description: "I'll bring you breakfast in bed, just the way you like it.",
            emoji: "🥐",
            category: .service,
            artwork: .sunrise,
            issuer: "You",
            recipient: "Bob",
            expiresAt: Date(timeIntervalSince1970: 1_000_000),
            status: .issued
        )

        let breakfast = try #require(CardTemplate.template(id: "breakfast_in_bed"))

        for scheme in [ColorScheme.light, .dark] {
            let view = VStack(alignment: .leading, spacing: HaloSpacing.m) {
                CardDesignerPreviewStage(preview: preview, isPinned: true)
                HStack(spacing: HaloSpacing.s) {
                    CardTemplateTile(template: .custom, selected: false)
                    CardTemplateTile(template: breakfast, selected: true)
                }
                HStack(spacing: HaloSpacing.xs) {
                    CardArtworkSwatch(artwork: .sunrise, selected: true)
                    CardArtworkSwatch(artwork: .paper, selected: true)
                    CardArtworkSwatch(artwork: .midnight, selected: false)
                }
                CardDesignerNoticeBanner(
                    systemImage: "lock.open.fill",
                    tone: .amber,
                    message: "This chat isn't encrypted."
                )
                CardDesignerSectionCard(title: "Details", trailingLabel: "16/80") {
                    Text(verbatim: "Row")
                        .padding(HaloSpacing.m)
                }
            }
            .frame(width: 390)
            .background(HaloColor.bgSecondary)
            .environment(\.colorScheme, scheme)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width >= 390)
            #expect(image.size.height > 200)
        }
    }

    @Test("every card category maps to a semantic tone and every expiry preset has a non-empty label")
    func styleMappings() {
        for category in CardModule.Category.allCases {
            let tone = CardDesignerStyle.tone(for: category)
            #expect(FeatureIconTone.allCases.contains(tone))
        }
        for preset in CardDesignerViewModel.ExpiryPreset.allCases {
            #expect(!CardDesignerStyle.label(for: preset).isEmpty)
        }
    }
}
#endif
