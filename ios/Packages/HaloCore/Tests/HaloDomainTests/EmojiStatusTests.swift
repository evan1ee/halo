import Foundation
import Testing
@testable import HaloDomain

@Suite("EmojiStatus")
struct EmojiStatusTests {
    @Test("version 1 of the catalog is six categories of eight different emoji")
    func catalog() {
        let all = StatusEmojiCatalog.Category.allCases.flatMap(\.emoji)
        #expect(StatusEmojiCatalog.version == 1)
        #expect(StatusEmojiCatalog.Category.allCases.map(\.emoji.count) == Array(repeating: 8, count: 6))
        #expect(Set(all).count == 48 && all.allSatisfy { $0.count == 1 && StatusEmojiCatalog.canonical($0) == $0 })
    }

    @Test("a listed emoji without its presentation selector is the same one")
    func selector() {
        #expect(StatusEmojiCatalog.canonical("\u{2708}") == "✈️")
        #expect(StatusEmojiCatalog.canonical("\u{2764}") == "❤️")
    }

    @Test("anything else isn't allowed", arguments: ["", "a", "😂", "👋🏽", "😊😊", "busy 😴"])
    func unlisted(raw: String) {
        #expect(StatusEmojiCatalog.canonical(raw) == nil)
    }

    @Test("an emoji outside the catalog is read from the server but never drawn")
    func unsupported() {
        let status = EmojiStatus(emoji: "😂", statusText: "")
        #expect(status?.emoji == "😂" && status?.shownEmoji(at: .distantPast) == nil)
        #expect(EmojiStatus(emoji: nil, statusText: "") == nil)
    }

    @Test("the end travels in the status text, to the next whole minute")
    func statusText() {
        let status = EmojiStatus(emoji: "😴", expiresAt: Date(timeIntervalSince1970: 61))
        #expect(status.statusText == "Until 1970-01-01 00:02 UTC")
        #expect(EmojiStatus(emoji: "😴", statusText: status.statusText) == status)
        #expect(status.shownEmoji(at: Date(timeIntervalSince1970: 119)) == "😴")
        #expect(status.shownEmoji(at: Date(timeIntervalSince1970: 120)) == nil)
    }

    @Test("no text or another client's text means no end", arguments: ["", "busy", "Until Friday", "Until 2026-13-40 99:99 UTC"])
    func foreignText(text: String) {
        #expect(EmojiStatus(emoji: "😴", statusText: text) == EmojiStatus(emoji: "😴"))
    }
}
