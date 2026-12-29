import Foundation
import HaloDesignSystem
import SwiftUI
import Testing

@Suite("RoomRow VoiceOver accessibility summary (DESIGN_SYSTEM §9, AC-UX-8)")
struct RoomRowAccessibilityTests {
    @Test("combines name, unread count, preview and timestamp into one natural label")
    func unreadCountRow() {
        let label = RoomRow<EmptyView>.accessibilitySummary(
            name: "Alice",
            preview: "See you at 10:30!",
            timestamp: "10:42",
            isMuted: false,
            isFavourite: false,
            indicator: .count(3)
        )
        #expect(label == "Alice, 3 unread messages, last message See you at 10:30!, 10:42")
    }

    @Test("uses singular for 1 unread message or 1 mention, and includes favourite/muted flags")
    func singularAndFlags() {
        let oneUnread = RoomRow<EmptyView>.accessibilitySummary(
            name: "Bob",
            preview: nil,
            timestamp: "Yesterday",
            isMuted: true,
            isFavourite: true,
            indicator: .count(1)
        )
        #expect(oneUnread == "Bob, Favourite, Muted, 1 unread message, Yesterday")

        let oneMention = RoomRow<EmptyView>.accessibilitySummary(
            name: "Design Ops",
            preview: "Check tokens",
            timestamp: nil,
            isMuted: false,
            isFavourite: false,
            indicator: .mentions(1)
        )
        #expect(oneMention == "Design Ops, 1 mention, last message Check tokens")
    }

    @Test("omits unread phrase when indicator is none and describes approximate/dot")
    func noneAndApproximate() {
        let read = RoomRow<EmptyView>.accessibilitySummary(
            name: "General",
            preview: "Hi",
            timestamp: "Mon",
            isMuted: false,
            isFavourite: false,
            indicator: .none
        )
        #expect(read == "General, last message Hi, Mon")

        let approx = RoomRow<EmptyView>.accessibilitySummary(
            name: "Encrypted",
            preview: nil,
            timestamp: nil,
            isMuted: false,
            isFavourite: false,
            indicator: .approximate
        )
        #expect(approx == "Encrypted, unread messages")

        let quietUnread = RoomRow<EmptyView>.accessibilitySummary(
            name: "Quiet group",
            preview: "Hey",
            timestamp: "Now",
            isMuted: true,
            isFavourite: false,
            indicator: .none,
            hasUnread: true
        )
        #expect(quietUnread == "Quiet group, Muted, unread messages, last message Hey, Now")
    }

    @Test("an unsent status is spoken in place of the last message, on one line")
    func unsentStatus() {
        func label(_ status: RoomRowStatus, _ text: String?) -> String {
            RoomRow<EmptyView>.accessibilitySummary(
                name: "Ann", preview: text, timestamp: "10:42", isMuted: false, isFavourite: false, indicator: .none, status: status)
        }
        #expect(label(.notSent, "See you\nat 5") == "Ann, message not sent: See you at 5, 10:42")
        #expect(label(.draft, "half a") == "Ann, draft: half a, 10:42")
        #expect(label(.waitingToSend, "hi") == "Ann, message waiting to send: hi, 10:42")
        #expect(label(.sending, "hi") == "Ann, sending message: hi, 10:42")
        #expect(label(.notSent, nil) == "Ann, Not sent, 10:42")
    }

    @Test("splits sender prefixes from multi-line and single-line previews while ignoring plain text and URLs")
    func previewPrefixSplit() {
        let own = RoomRow<EmptyView>.splitPreviewPrefix("You: Image")
        #expect(own?.prefix == "You:")
        #expect(own?.body == " Image")

        let multiline = RoomRow<EmptyView>.splitPreviewPrefix("shirdn: port: 7890\nsocks-port: 7891...")
        #expect(multiline?.prefix == "shirdn:")
        #expect(multiline?.body == " port: 7890\nsocks-port: 7891...")

        #expect(RoomRow<EmptyView>.splitPreviewPrefix("Plain message without sender") == nil)
        #expect(RoomRow<EmptyView>.splitPreviewPrefix("https://example.com/a: b") == nil)
        #expect(RoomRow<EmptyView>.splitPreviewPrefix("First line\nSecond: line") == nil)
    }

    @Test("flattens multi-line previews into a single line with collapsed whitespace")
    func singleLinePreviewFlattening() {
        #expect(RoomRow<EmptyView>.singleLinePreview("Hello\nAre we on for 7?") == "Hello Are we on for 7?")
        #expect(RoomRow<EmptyView>.singleLinePreview("  Line 1  \r\n\r\n   Line 2\t\n  ") == "Line 1 Line 2")
        #expect(RoomRow<EmptyView>.singleLinePreview("Plain single line") == "Plain single line")
    }

    @Test("emphasizes sender prefix at medium weight while flattening bodies and rejecting false prefixes after newlines")
    func previewAttributedStringFormatting() {
        let multi = RoomRow<EmptyView>.previewAttributedString("shirdn: port: 7890\nsocks-port: 7891...")
        #expect(String(multi.characters) == "shirdn: port: 7890 socks-port: 7891...")
        let multiRuns = Array(multi.runs)
        #expect(multiRuns.count == 2)
        #expect(String(multi[multiRuns[0].range].characters) == "shirdn:")
        #expect(multiRuns[0].font == HaloTypography.subheadline.weight(.medium))
        #expect(multiRuns[1].font == nil)

        let own = RoomRow<EmptyView>.previewAttributedString("You:   First\n\nSecond")
        #expect(String(own.characters) == "You: First Second")
        #expect(own.runs.first?.font == HaloTypography.subheadline.weight(.medium))

        let trailingOnly = RoomRow<EmptyView>.previewAttributedString("You:   \n ")
        #expect(String(trailingOnly.characters) == "You:")

        let falsePrefix = RoomRow<EmptyView>.previewAttributedString("First line\nSecond: line")
        #expect(String(falsePrefix.characters) == "First line Second: line")
        #expect(falsePrefix.runs.allSatisfy { $0.font == nil })

        let axMulti = RoomRow<EmptyView>.previewAttributedString("shirdn: line 1\nline 2", singleLine: false)
        #expect(String(axMulti.characters) == "shirdn: line 1\nline 2")
        #expect(axMulti.runs.first?.font == HaloTypography.subheadline.weight(.medium))
    }

    #if canImport(UIKit)
    @MainActor
    @Test("clamps long and multi-line previews to one line at standard Dynamic Type and wraps at AX5")
    func rowHeightSingleLineAndAccessibilityWrap() throws {
        func renderHeight(_ preview: String, dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let row = RoomRow(
                name: "Cards fixture chat 9131",
                preview: preview,
                timestamp: "6:56 AM",
                hasUnread: false,
                indicator: .none
            ) {
                AvatarCircle(name: "Cards fixture chat 9131", imageData: nil, size: 48, showsOuterFrame: false)
            }
            .frame(width: 390)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            let renderer = ImageRenderer(content: row)
            renderer.scale = 2
            return try #require(renderer.cgImage).height
        }

        let shortHeight = try renderHeight("You: Hi", dynamicTypeSize: .large)
        let longCardHeight = try renderHeight(
            "You: 🎁 A card for contractpeer: Breakfast in bed — I'll bring you breakfast in bed, just the way you like it.",
            dynamicTypeSize: .large
        )
        let multiLineHeight = try renderHeight("You: First line\nSecond line\nThird line", dynamicTypeSize: .large)
        let ax5Height = try renderHeight(
            "You: 🎁 A card for contractpeer: Breakfast in bed — I'll bring you breakfast in bed, just the way you like it.",
            dynamicTypeSize: .accessibility5
        )

        #expect(longCardHeight == shortHeight)
        #expect(multiLineHeight == shortHeight)
        #expect(ax5Height > longCardHeight)
    }
    #endif

    @Test("the module's own catalog holds the counted strings, in English")
    func stringCatalogIsValid() throws {
        let catalog = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/HaloDesignSystem/Resources/Localizable.xcstrings")
        let data = try Data(contentsOf: catalog)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["sourceLanguage"] as? String == "en")
        #expect(json["version"] as? String == "1.0")
        let strings = try #require(json["strings"] as? [String: Any])
        #expect(strings["%lld unread messages"] != nil)
        #expect(strings["%lld mentions"] != nil)
        #expect(strings["Favourite"] != nil)
    }
}
