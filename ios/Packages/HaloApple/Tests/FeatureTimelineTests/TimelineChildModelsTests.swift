import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("TimelineViewModel child models (audit F-08)")
struct TimelineChildModelsTests {
    @Test("TimelineComposerModel handles edit stash/restore, mention picking, and restored draft without firing edit callback")
    func composerStandaloneBehaviour() throws {
        let composer = TimelineComposerModel()
        var editedCalls: [(String, Bool)] = []
        composer.onDraftEdited = { editedCalls.append(($0, $1)) }

        composer.applyRestoredDraft("Saved draft")
        #expect(composer.draft == "Saved draft")
        #expect(editedCalls.isEmpty, "restoring a draft must not trigger typing or re-save")

        let row = TimelineRow(
            id: "r1", style: .ownMessage, sender: "Me", text: "Original (edited)",
            eventID: try EventID("$e1:x.org"), isOwn: true,
            source: .init(sender: "@me:x.org", eventID: "$e1:x.org", body: "Original", formattedBody: nil)
        )
        composer.beginEdit(row)
        #expect(composer.editing == row.eventID)
        #expect(composer.draft == "Original")
        #expect(editedCalls.isEmpty, "starting edit must not trigger draft save")

        composer.cancelEdit()
        #expect(composer.editing == nil)
        #expect(composer.draft == "Saved draft")

        let alice = RoomMember(user: try UserID("@alice:x.org"), displayName: "Alice")
        composer.members = [alice]
        composer.draft = "Hi @al"
        #expect(composer.mentionQuery == "al")
        #expect(composer.mentionSuggestions == [alice])
        composer.pickMention(alice)
        #expect(composer.draft == "Hi @Alice ")
        #expect(composer.pendingMentions.map(\.user) == [alice.user])
    }

    @Test("a photo of a person shown in the chat is reported, so notifications can show it too (ADR-0048)")
    func mediaModelReportsAvatars() async {
        let ref = MediaRef(token: "mxc://x.org/alice")
        let port = FakeMediaPort()
        port.add(ref, data: Data([1]))
        let mediaState = TimelineMediaModel(media: MediaLoader(port: port))
        var shown: [MediaRef] = []
        mediaState.onAvatarShown = { shown.append($0) }
        #expect(await mediaState.avatarData(ref) == Data([1]))
        #expect(shown == [ref])
    }

    @Test("TimelineMediaModel gates hidden previews and reveals per MediaRef")
    func mediaModelPreviewGating() {
        let mediaState = TimelineMediaModel()
        let img = TimelineRow.Image(ref: MediaRef(token: "mxc://x.org/img1"), aspectRatio: 1.5)
        let vid = TimelineRow.Video(
            ref: MediaRef(token: "mxc://x.org/vid1"),
            filename: "clip.mp4",
            caption: nil,
            mimeType: "video/mp4",
            size: 1024,
            duration: 5,
            aspectRatio: 16.0 / 9.0,
            thumbnail: nil,
            blurhash: nil,
            isOwn: false
        )
        #expect(mediaState.showsPreview(of: img))
        #expect(mediaState.showsPreview(of: vid))

        mediaState.previewsHidden = true
        #expect(!mediaState.showsPreview(of: img))
        #expect(!mediaState.showsPreview(of: vid))

        mediaState.revealPreview(of: img)
        #expect(mediaState.showsPreview(of: img))
        #expect(!mediaState.showsPreview(of: vid))

        mediaState.revealPreview(of: vid)
        #expect(mediaState.showsPreview(of: vid))
    }

    @Test("composer supports custom emoticon autocomplete, spoiler wrapping, and sending formatted /me, spoiler, and custom emoji")
    func richComposerInterop() async throws {
        let party = CustomEmoticon(shortcode: "party", mxcURL: "mxc://x.org/party1")
        let superParty = CustomEmoticon(shortcode: "super_party", mxcURL: "mxc://x.org/super1")
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), room: room)
        await vm.start()

        vm.composer.availableEmoticons = [superParty, party]
        vm.composer.draft = "hi :pa"
        #expect(vm.composer.customEmoticonSuggestions.map(\.shortcode) == ["party", "super_party"])
        vm.composer.pickCustomEmoticon(party)
        #expect(vm.composer.draft == "hi :party: ")

        vm.composer.insertSpoiler()
        #expect(vm.composer.draft == "||hi :party: ||")
        vm.composer.insertSpoiler()
        #expect(vm.composer.draft == "||hi :party: ||", "does not double-wrap")

        vm.composer.draft = "/me celebrates ||secret|woot :party:||"
        await vm.send()
        let formats = port.sentFormats(in: room)
        let last = try #require(formats.last)
        #expect(last.isEmote)
        #expect(last.plainBody == "celebrates [Spoiler: secret]")
        #expect(last.htmlBody?.contains("data-mx-spoiler=\"secret\"") == true)
        #expect(last.htmlBody?.contains("data-mx-emoticon src=\"mxc://x.org/party1\"") == true)
    }
}
