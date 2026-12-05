import Foundation
import HaloDesignSystem
import SwiftUI
import Testing
@testable import FeatureProfile

@Suite("UserProfileView floating hero & quick actions (USER_PROFILES)")
struct UserProfileHeroTests {
    #if canImport(UIKit)
    @MainActor
    @Test("UserProfileHeroHeader and UserProfileQuickActionStrip render cleanly in Light, Dark, and AX5")
    func profileHeroAndQuickActionsRenderLightDarkAX5() {
        let variants: [(ColorScheme, DynamicTypeSize, Bool)] = [
            (.light, .large, false),
            (.dark, .large, true),
            (.light, .accessibility5, false),
        ]
        for (scheme, size, copied) in variants {
            let preview = VStack(spacing: HaloSpacing.m) {
                UserProfileHeroHeader(
                    name: "Maya Chen",
                    userID: "@maya:halo.mbm.one",
                    initialSeed: "Maya Chen",
                    avatarData: nil,
                    copied: copied,
                    onCopyID: {}
                )
                UserProfileQuickActionStrip(
                    showsMessage: true,
                    copied: copied,
                    shareURL: URL(string: "https://matrix.to/#/@maya:halo.mbm.one"),
                    onMessage: {},
                    onCopy: {}
                )
            }
            .padding(HaloSpacing.m)
            .frame(width: 393, alignment: .top)
            .background(HaloColor.bgPrimary)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, size)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            #expect(renderer.uiImage != nil)
        }
    }
    #endif
}
