#if canImport(SwiftUI) && canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import SwiftUI
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Text-free floating EffectCardView (Proposal A, EFFECTS_ENGINE §5)")
struct EffectCardRenderTests {
    @Test("standalone, send-back, and captioned effect emblems render in Light, Dark, and High Contrast")
    func renderEmblems() throws {
        let variants: [(ColorScheme, ColorSchemeContrast)] = [
            (.light, .standard),
            (.dark, .standard),
            (.light, .increased),
        ]

        for (scheme, contrast) in variants {
            let preview = VStack(alignment: .trailing, spacing: HaloSpacing.m) {
                EffectCardView(root: EffectModule.Root(effect: .firecrackerBurst), isOwn: true, replay: {})
                EffectCardView(root: EffectModule.Root(effect: .surpriseParty), isOwn: false, sendBack: {}, replay: {})
                EffectCardView(root: EffectModule.Root(effect: .celebrationBurst, text: "We shipped it!"), isOwn: true, replay: {})
            }
            .padding(HaloSpacing.m)
            .frame(width: 340, alignment: .trailing)
            .background(HaloColor.bgPrimary)
            .environment(\.colorScheme, scheme)
            .environment(\.haloColorSchemeContrastOverride, contrast)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width >= 340)
            #expect(image.size.height > 200)
        }
    }

    @Test("every catalog effect resolves to a valid semantic halo tone")
    func tonesCoverCatalog() {
        for descriptor in EffectCatalog.all {
            #expect(FeatureIconTone.allCases.contains(EffectText.tone(descriptor.id)))
        }
    }

    @Test("EffectPicker caps composer messages at 30 characters within the wire limit")
    func pickerMessageLimit() {
        #expect(EffectPicker.maximumMessageLength == 30)
        #expect(EffectPicker.maximumMessageLength <= EffectModule.maximumTextLength)
    }
}
#endif
