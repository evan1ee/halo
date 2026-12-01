import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Timeline link previews: which rows get a card, and no request before opt-in (M20-17, D148)")
struct LinkPreviewTimelineTests {
    private let link = "https://example.org/post"

    private func row(_ text: String, style: TimelineRow.Style = .message, confirmed: Bool = true, card: BotCard? = nil) throws -> TimelineRow {
        TimelineRow(id: "r1", style: style, sender: "Alice", text: text, eventID: confirmed ? try EventID("$e1") : nil, card: card)
    }

    @Test("a confirmed text message gets the first link; the others get none")
    func candidates() throws {
        #expect(try row("read \(link) today").linkPreviewLink?.absoluteString == link)
        #expect(try row("read \(link) today", style: .ownMessage).linkPreviewLink?.absoluteString == link)
        #expect(try row("no link").linkPreviewLink == nil)
        #expect(try row(link, confirmed: false).linkPreviewLink == nil, "an unsent message is never looked up")
        #expect(try row(link, style: .notice).linkPreviewLink == nil, "bots write notices")
        #expect(try row(link, style: .emote).linkPreviewLink == nil)
        #expect(try row("https://static.klipy.com/a/b.gif").linkPreviewLink == nil, "a GIF plays inline")
        #expect(try row("https://matrix.to/#/@a:b.org").linkPreviewLink == nil)
    }

    private struct Fixture {
        let model: TimelineViewModel
        let port: FakeLinkPreviewPort
        let preferences: PreferencesStore
    }

    private func fixture(_ snapshot: PreferencesSnapshot = PreferencesSnapshot(), encrypted: Bool? = false, wired: Bool = true) throws -> Fixture {
        let preferences = PreferencesStore(port: FakePreferencesPort(initial: snapshot))
        let port = FakeLinkPreviewPort()
        port.add(LinkPreview(url: URL(string: link)!, title: "Title", siteName: "Example", summary: "About", image: nil))
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")))
        model.preferences = preferences
        if wired {
            model.linkPreviews = LinkPreviewCoordinator(port: port, settings: { await MainActor.run { preferences.linkPreviewSettings } })
        }
        model.loadRoomEncrypted = { encrypted }
        return Fixture(model: model, port: port, preferences: preferences)
    }

    @Test("by default nothing is shown and nothing is requested, even after the view model asks")
    func nothingBeforeOptIn() async throws {
        let f = try fixture()
        await f.model.refreshLifecycle()
        let message = try row(link)
        #expect(f.model.linkPreviewURL(for: message) == nil)
        #expect(await f.model.linkPreview(for: URL(string: link)!) == nil)
        #expect(f.port.requests.isEmpty)
    }

    @Test("switching the first switch on shows the card in an unencrypted room, and only then asks")
    func optIn() async throws {
        let f = try fixture()
        await f.model.refreshLifecycle()
        let message = try row(link)
        f.preferences.linkPreviews = true
        let url = try #require(f.model.linkPreviewURL(for: message))
        #expect(await f.model.linkPreview(for: url)?.title == "Title")
        #expect(f.port.requests == [url])
        #expect(f.model.cachedLinkPreview(for: url)?.title == "Title")
        f.preferences.linkPreviews = false
        #expect(f.model.linkPreviewURL(for: message) == nil, "switching off takes the card away")
    }

    @Test("an encrypted room needs the second switch; a room whose encryption is unknown counts as encrypted")
    func encrypted() async throws {
        let f = try fixture(PreferencesSnapshot(linkPreviews: true), encrypted: true)
        await f.model.refreshLifecycle()
        let message = try row(link)
        #expect(f.model.linkPreviewURL(for: message) == nil)
        #expect(await f.model.linkPreview(for: URL(string: link)!) == nil)
        #expect(f.port.requests.isEmpty)
        f.preferences.linkPreviewsInEncryptedChats = true
        #expect(f.model.linkPreviewURL(for: message) != nil)
        #expect(await f.model.linkPreview(for: URL(string: link)!)?.title == "Title")

        let unknown = try fixture(PreferencesSnapshot(linkPreviews: true), encrypted: nil)
        #expect(unknown.model.linkPreviewURL(for: message) == nil)
        #expect(await unknown.model.linkPreview(for: URL(string: link)!) == nil)
        #expect(unknown.port.requests.isEmpty)
    }

    @Test("without the coordinator nothing is shown, whatever the switches say")
    func notWired() async throws {
        let f = try fixture(PreferencesSnapshot(linkPreviews: true, linkPreviewsInEncryptedChats: true), wired: false)
        await f.model.refreshLifecycle()
        #expect(f.model.linkPreviewURL(for: try row(link)) == nil)
        #expect(await f.model.linkPreview(for: URL(string: link)!) == nil)
    }

    @Test("the card's label names the title, the site and the description")
    func accessibility() {
        #expect(LinkPreviewCardView.accessibilityLabel(title: "Title", site: "Example", summary: "About") == "Link preview: Title, Example. About")
        #expect(LinkPreviewCardView.accessibilityLabel(title: nil, site: "example.org", summary: nil) == "Link preview: example.org")
    }
}
