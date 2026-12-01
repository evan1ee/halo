import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("Link previews: settings, link extraction and the homeserver's answer (M20-17, D148)")
struct LinkPreviewTests {
    @Test("both switches are off by default and nothing is allowed")
    func defaultsOff() {
        let snapshot = PreferencesSnapshot()
        #expect(snapshot.linkPreviews == false)
        #expect(snapshot.linkPreviewsInEncryptedChats == false)
        let settings = snapshot.linkPreviewSettings
        #expect(settings.allows(roomIsEncrypted: false) == false)
        #expect(settings.allows(roomIsEncrypted: true) == false)
        #expect(settings.allows(roomIsEncrypted: nil) == false)
    }

    @Test("the first switch allows unencrypted chats only; the second switch means nothing without it")
    func gating() {
        let on = LinkPreviewSettings(enabled: true, inEncryptedChats: false)
        #expect(on.allows(roomIsEncrypted: false))
        #expect(!on.allows(roomIsEncrypted: true))
        #expect(!on.allows(roomIsEncrypted: nil), "a room whose encryption isn't known yet counts as encrypted")
        let both = LinkPreviewSettings(enabled: true, inEncryptedChats: true)
        #expect(both.allows(roomIsEncrypted: true))
        #expect(both.allows(roomIsEncrypted: nil))
        let onlySecond = LinkPreviewSettings(enabled: false, inEncryptedChats: true)
        #expect(!onlySecond.allows(roomIsEncrypted: false))
        #expect(!onlySecond.allows(roomIsEncrypted: true))
    }

    @Test("the first http or https link is found, with sentence punctuation taken off")
    func firstLink() {
        #expect(LinkPreviewLinks.firstLink(in: "see https://example.org/a?b=1 now")?.absoluteString == "https://example.org/a?b=1")
        #expect(LinkPreviewLinks.firstLink(in: "Look: http://example.org/x.")?.absoluteString == "http://example.org/x")
        #expect(LinkPreviewLinks.firstLink(in: "(https://example.org/path)")?.absoluteString == "https://example.org/path")
        #expect(LinkPreviewLinks.firstLink(in: "https://en.wikipedia.org/wiki/Swift_(language)")?.absoluteString == "https://en.wikipedia.org/wiki/Swift_(language)")
        #expect(LinkPreviewLinks.firstLink(in: "HTTPS://Example.org/Up")?.absoluteString == "HTTPS://Example.org/Up")
        #expect(LinkPreviewLinks.firstLink(in: "first https://a.example/1 second https://b.example/2")?.absoluteString == "https://a.example/1")
        #expect(LinkPreviewLinks.firstLink(in: "<https://example.org/angle>")?.absoluteString == "https://example.org/angle")
    }

    @Test("no link, other schemes, and links that aren't previewed give nothing")
    func skipped() {
        #expect(LinkPreviewLinks.firstLink(in: "no link here") == nil)
        #expect(LinkPreviewLinks.firstLink(in: "mailto:a@example.org and ftp://example.org/x") == nil)
        #expect(LinkPreviewLinks.firstLink(in: "https://") == nil)
        #expect(LinkPreviewLinks.firstLink(in: "https://user:secret@example.org/x") == nil, "an address with a password is never sent anywhere")
        #expect(LinkPreviewLinks.firstLink(in: "https://matrix.to/#/@alice:example.org") == nil, "Halo opens matrix.to links itself (M18-9)")
        #expect(LinkPreviewLinks.firstLink(in: "https://static.klipy.com/ii/x/y/z.gif") == nil, "a KLIPY GIF plays inline (D98)")
    }

    @Test("a skipped link doesn't hide a later one")
    func laterLink() {
        let text = "https://matrix.to/#/@a:b.org then https://example.org/real"
        #expect(LinkPreviewLinks.firstLink(in: text)?.absoluteString == "https://example.org/real")
    }

    private let page = URL(string: "https://example.org/post")!

    @Test("OpenGraph fields become a preview; the picture is its mxc address; text is tidied and cut")
    func parses() throws {
        let json = """
        {"og:title":"  A title \\n with   breaks ","og:description":"Short","og:site_name":"Example","og:image":"mxc://hs.example/abc",
         "og:image:width":1200,"og:image:height":"630","matrix:image:size":123}
        """
        var asked: [String] = []
        let preview = try #require(LinkPreview.parse(json: json, for: page) { mxc in
            asked.append(mxc)
            return MediaRef(token: mxc)
        })
        #expect(asked == ["mxc://hs.example/abc"])
        #expect(preview.title == "A title with breaks")
        #expect(preview.summary == "Short")
        #expect(preview.siteName == "Example")
        #expect(preview.image == MediaRef(token: "mxc://hs.example/abc"))
        #expect(preview.imageWidth == 1200)
        #expect(preview.imageHeight == 630)
        #expect(preview.url == page)

        let long = String(repeating: "x", count: 1000)
        let cut = try #require(LinkPreview.parse(json: "{\"og:title\":\"\(long)\"}", for: page) { _ in nil })
        #expect(cut.title?.count == LinkPreview.maxTitleLength)
        #expect(cut.title?.hasSuffix("…") == true)
    }

    @Test("a page with no title and no description, an image that isn't mxc, or bad JSON gives no card")
    func parsesNothing() {
        #expect(LinkPreview.parse(json: "{}", for: page) { _ in nil } == nil)
        #expect(LinkPreview.parse(json: "{\"og:image\":\"mxc://hs/x\"}", for: page) { MediaRef(token: $0) } == nil)
        #expect(LinkPreview.parse(json: "not json", for: page) { _ in nil } == nil)
        #expect(LinkPreview.parse(json: "[1,2]", for: page) { _ in nil } == nil)
        let web = LinkPreview.parse(json: "{\"og:title\":\"T\",\"og:image\":\"https://elsewhere.example/a.png\"}", for: page) { MediaRef(token: $0) }
        #expect(web?.image == nil, "only the homeserver's own copy of a picture is ever loaded")
    }
}
