import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("OutgoingRichText")
struct OutgoingRichTextTests {
    @Test("/me emotes strip prefix only when followed by non-blank action text")
    func emotes() throws {
        let waves = OutgoingRichText.format("/me waves")
        #expect(waves == OutgoingMessageFormat(isEmote: true, plainBody: "waves", htmlBody: nil, mentionedUsers: []))

        let bare = OutgoingRichText.format("/me")
        #expect(!bare.isEmote && bare.plainBody == "/me" && bare.htmlBody == nil)

        let spaces = OutgoingRichText.format("/me   ")
        #expect(!spaces.isEmote && spaces.plainBody == "/me   " && spaces.htmlBody == nil)

        let other = OutgoingRichText.format("/mention foo")
        #expect(!other.isEmote && other.plainBody == "/mention foo")

        let alice = try UserID("@alice:x.org")
        let emoteMention = OutgoingRichText.format("/me waves at @Alice", mentions: [Mention(user: alice, name: "Alice")])
        #expect(emoteMention.isEmote)
        #expect(emoteMention.plainBody == "waves at @Alice")
        #expect(emoteMention.mentionedUsers == [alice])
        #expect(emoteMention.htmlBody == "waves at <a href=\"https://matrix.to/#/@alice:x.org\">@Alice</a>")
    }

    @Test("spoilers encode standard Matrix HTML with clean plain fallbacks and ignore unclosed markers")
    func spoilers() {
        let simple = OutgoingRichText.format("hello ||secret|| world")
        #expect(simple.plainBody == "hello [Spoiler] world")
        #expect(simple.htmlBody == "hello <span data-mx-spoiler>secret</span> world")

        let reasoned = OutgoingRichText.format("||Ending|Darth is dad||")
        #expect(reasoned.plainBody == "[Spoiler: Ending]")
        #expect(reasoned.htmlBody == "<span data-mx-spoiler=\"Ending\">Darth is dad</span>")

        let unclosed = OutgoingRichText.format("||not closed")
        #expect(unclosed.plainBody == "||not closed" && unclosed.htmlBody == nil)
    }

    @Test("code spans keep spoiler and shortcode syntax literal")
    func codeSpansUntouched() {
        let emoticon = CustomEmoticon(shortcode: "party", mxcURL: "mxc://hs.example/party1")
        let result = OutgoingRichText.format("`||code||` and `:party:`", emoticons: [emoticon])
        #expect(result.plainBody == "`||code||` and `:party:`")
        #expect(result.htmlBody == nil)
    }

    @Test("custom inline emoji emits data-mx-emoticon only for valid mxc:// URIs")
    func customEmoticons() {
        let valid = CustomEmoticon(shortcode: "party", mxcURL: "mxc://hs.example/1")
        let evil = CustomEmoticon(shortcode: "evil", mxcURL: "https://evil.example/pixel.png")
        let result = OutgoingRichText.format("hi :party: :evil:", emoticons: [valid, evil])
        #expect(result.plainBody == "hi :party: :evil:")
        #expect(result.htmlBody == "hi <img data-mx-emoticon src=\"mxc://hs.example/1\" alt=\":party:\" title=\":party:\" height=\"32\"> :evil:")
    }

    @Test("HTML escapes hostile input in text, spoiler reason, and mention display names")
    func htmlEscaping() throws {
        let mallory = try UserID("@mallory:x.org")
        let result = OutgoingRichText.format(
            "<script> ||\"bad\"|<img src=x>|| @<b>M</b>",
            mentions: [Mention(user: mallory, name: "<b>M</b>")]
        )
        let html = try #require(result.htmlBody)
        #expect(!html.contains("<script>"))
        #expect(html.contains("&lt;script&gt;"))
        #expect(html.contains("data-mx-spoiler=\"&quot;bad&quot;\""))
        #expect(html.contains("&lt;img src=x&gt;"))
        #expect(html.contains("@&lt;b&gt;M&lt;/b&gt;"))
    }

    @Test("combines /me, spoiler, mention, and custom emoticon in one message")
    func combined() throws {
        let bob = try UserID("@bob:x.org")
        let hype = CustomEmoticon(shortcode: "hype", mxcURL: "mxc://hs.example/hype")
        let result = OutgoingRichText.format(
            "/me tells @Bob ||plot|big news :hype:||",
            mentions: [Mention(user: bob, name: "Bob")],
            emoticons: [hype]
        )
        #expect(result.isEmote)
        #expect(result.plainBody == "tells @Bob [Spoiler: plot]")
        #expect(result.mentionedUsers == [bob])
        #expect(result.htmlBody == "tells <a href=\"https://matrix.to/#/@bob:x.org\">@Bob</a> <span data-mx-spoiler=\"plot\">big news <img data-mx-emoticon src=\"mxc://hs.example/hype\" alt=\":hype:\" title=\":hype:\" height=\"32\"></span>")
    }
}
