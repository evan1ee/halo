import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloTestSupport
import SwiftUI
import Testing
@testable import FeatureSettings

@Suite("Settings hub & profile hero (SETTINGS §5)")
struct SettingsHubTests {
    @Test("SettingsProfileSummary resolves display name, handle, and fallbacks cleanly")
    func profileSummaryResolution() {
        let named = SettingsProfileSummary(displayName: "  Alex Lin ", userID: "@alex:halo.mbm.one")
        #expect(named.primaryName == "Alex Lin")
        #expect(named.secondaryHandle == "@alex:halo.mbm.one")

        let handleOnly = SettingsProfileSummary(displayName: "   ", userID: "@alex:halo.mbm.one")
        #expect(handleOnly.primaryName == "@alex:halo.mbm.one")
        #expect(handleOnly.secondaryHandle == nil)

        let sameAsHandle = SettingsProfileSummary(displayName: "@alex:halo.mbm.one", userID: "@alex:halo.mbm.one")
        #expect(sameAsHandle.primaryName == "@alex:halo.mbm.one")
        #expect(sameAsHandle.secondaryHandle == nil)

        let empty = SettingsProfileSummary()
        #expect(empty.primaryName == nil)
        #expect(empty.secondaryHandle == nil)
    }

    #if canImport(UIKit)
    @MainActor
    @Test("Settings profile hero, verify banner, and hub rows render cleanly in Light, Dark, and AX5")
    func settingsHubComponentsLightDarkAX5Render() {
        let summary = SettingsProfileSummary(displayName: "Alex Lin", userID: "@alex:halo.mbm.one")

        let variants: [(ColorScheme, DynamicTypeSize, SettingsVerificationPillState)] = [
            (.light, .large, .verified),
            (.dark, .large, .unverified),
            (.light, .accessibility5, .unverified),
        ]
        for (scheme, size, pill) in variants {
            let preview = VStack(alignment: .leading, spacing: HaloSpacing.m) {
                SettingsProfileHeroCard(summary: summary, verification: pill)
                SettingsVerifyDeviceBanner(onVerify: {})
                SettingsHubRow(
                    systemImage: "bell.badge.fill",
                    tone: .rose,
                    title: "Notifications",
                    value: "On"
                )
                SettingsHubRow(
                    systemImage: "lock.shield.fill",
                    tone: .green,
                    title: "Security & App Lock",
                    value: "App Lock on",
                    showsWarningDot: true
                )
                SettingsHubRow(
                    systemImage: "stethoscope",
                    tone: .blue,
                    title: "Diagnostics",
                    attentionBadge: "2 unexplained"
                )
            }
            .padding(HaloSpacing.m)
            .frame(width: 393, alignment: .topLeading)
            .background(HaloColor.bgPrimary)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, size)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            #expect(renderer.uiImage != nil)
        }
    }
    #endif
}
