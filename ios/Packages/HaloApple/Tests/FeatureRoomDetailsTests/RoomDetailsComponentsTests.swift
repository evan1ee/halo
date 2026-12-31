import Foundation
import HaloDesignSystem
import HaloDomain
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif
@testable import FeatureRoomDetails

@Suite("Room Info Proposal A components (ROOM_MANAGEMENT §5)")
struct RoomDetailsComponentsTests {
    #if canImport(UIKit)
    @MainActor
    @Test("Hero, upgraded banner, rows, and role badges render in Light, Dark, and AX5")
    func heroBannerRowsRenderLightDarkAX5() {
        let variants: [(ColorScheme, DynamicTypeSize, Bool)] = [
            (.light, .large, true),
            (.dark, .large, false),
            (.light, .accessibility5, true),
        ]

        for (scheme, size, encrypted) in variants {
            let preview = VStack(alignment: .leading, spacing: HaloSpacing.m) {
                RoomDetailsHeroHeader(
                    title: "Weekend Kyoto Trip",
                    topic: "Trains, ramen spots, and hotel check-in details.",
                    isEncrypted: encrypted,
                    memberCountText: "5 members",
                    canEditDetails: true,
                    hasAvatar: false,
                    showingPhotoPicker: .constant(false),
                    onRemovePhoto: {}
                ) {
                    AvatarCircle(name: "Weekend Kyoto Trip", imageData: nil, size: 88)
                }

                RoomUpgradedBanner(reason: "Upgraded to room v12.", onOpenSuccessor: {})

                RoomDetailsRow(
                    systemImage: "photo.on.rectangle.angled",
                    tone: .blue,
                    title: "Photos, videos & files"
                )

                HStack(spacing: HaloSpacing.s) {
                    RoomMemberRoleBadge(label: "Creator", powerLevel: .infinite)
                    RoomMemberRoleBadge(label: "Admin", powerLevel: .level(100))
                    RoomMemberRoleBadge(label: "Moderator", powerLevel: .level(50))
                }
            }
            .padding(HaloSpacing.m)
            .frame(width: 393, alignment: .topLeading)
            .background(HaloColor.bgPrimary)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, size)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            #expect(renderer.uiImage != nil)
        }
    }

    @MainActor
    @Test("Liquid Glass quick-action strip renders in Light, Dark, and AX5")
    func quickActionStripRendersLightDarkAX5() {
        let variants: [(ColorScheme, DynamicTypeSize, RoomNotificationChoice)] = [
            (.light, .large, .allMessages),
            (.dark, .large, .mute),
            (.light, .accessibility5, .mentionsAndKeywords),
        ]

        for (scheme, size, mode) in variants {
            let preview = RoomDetailsQuickActionStrip(
                isMuted: mode == .mute,
                canInvite: true,
                canEditDetails: true,
                onSearch: {},
                onToggleMute: {},
                onInvite: {},
                onEdit: {}
            )
            .padding(HaloSpacing.m)
            .frame(width: 393, alignment: .topLeading)
            .background(HaloColor.bgPrimary)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, size)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            #expect(renderer.uiImage != nil)
        }
    }

    @MainActor
    @Test("a value that doesn't fit beside its title goes under it instead of squeezing the title")
    func narrowRowStacksItsValue() {
        func height(_ value: String?, width: CGFloat) -> CGFloat {
            let row = RoomDetailsRow(systemImage: "bell", tone: .blue, title: "Notifications", value: value)
                .environment(\.dynamicTypeSize, .large)
            return UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
        }
        let long = RoomNotificationChoice.mentionsAndKeywords.rowTitle
        #expect(height(long, width: 500) == height(nil, width: 500), "one line where there is room")
        #expect(height(long, width: 240) > height(nil, width: 240), "two lines in the narrow info panel")
        #expect(height(nil, width: 240) == height(nil, width: 500), "the title itself never wraps there")
    }

    @Test("every notification choice has its own title in the row")
    func notificationChoiceTitles() {
        let titles = [RoomNotificationChoice.allMessages, .mentionsAndKeywords, .mute].map(\.rowTitle)
        #expect(Set(titles).count == 3 && titles.allSatisfy { !$0.isEmpty })
    }
    #endif
}
