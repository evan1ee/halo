import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Timeline pictures come from the session's MediaLoader (D136): first-frame paint, a sent photo is never loaded again")
struct TimelineMediaCacheTests {
    private let local = MediaRef(token: "mxc://send-queue.localhost/txn")
    private let remote = MediaRef(token: "mxc://server/abc")

    private func photoRow(id: String, ref: MediaRef) -> TimelineRow {
        TimelineRow(id: id, style: .ownMessage, sender: "Me", text: "a.png", image: .init(ref: ref, aspectRatio: 1.5))
    }

    private func model(media: MediaLoader?) throws -> TimelineViewModel {
        TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")), media: media,
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    }

    @Test("a row whose photo reference changes is reported once; new and unchanged rows are not")
    func changedReferences() {
        var known: [String: MediaRef] = [:]
        #expect(TimelineMediaModel.changedReferences(rows: [photoRow(id: "33", ref: local)], known: &known).isEmpty)
        #expect(TimelineMediaModel.changedReferences(rows: [photoRow(id: "33", ref: local)], known: &known).isEmpty)
        let changes = TimelineMediaModel.changedReferences(rows: [photoRow(id: "33", ref: remote), photoRow(id: "40", ref: remote)], known: &known)
        #expect(changes.count == 1 && changes[0].old == local && changes[0].new == remote)
        #expect(TimelineMediaModel.changedReferences(rows: [photoRow(id: "33", ref: remote)], known: &known).isEmpty)
    }

    @Test("a loaded photo paints on the first frame of a new view model on the same loader; clearing the loader empties it")
    func reopenedRoomPaintsAtOnce() async throws {
        let port = FakeMediaPort()
        port.add(remote, data: Data([5]))
        let loader = MediaLoader(port: port)
        let photo = TimelineRow.Image(ref: remote, aspectRatio: 1.5)
        let first = try model(media: loader)
        #expect(first.mediaState.cachedThumbnail(for: photo) == nil, "nothing loaded yet")
        #expect(await first.mediaState.thumbnail(for: photo) == Data([5]))
        let reopened = try model(media: loader)
        #expect(reopened.mediaState.cachedThumbnail(for: photo) == Data([5]), "the row's first frame has the picture, no placeholder")
        loader.clearCache()  // memory warning or sign-out
        #expect(reopened.mediaState.cachedThumbnail(for: photo) == nil)
    }

    @Test("a view model hands out what it loaded, and carries a photo over to its confirmed reference without loading")
    func viewModelCarriesTheEcho() async throws {
        let port = FakeMediaPort()
        port.add(local, data: Data([7]))
        let loader = MediaLoader(port: port)
        let model = try model(media: loader)
        let echo = TimelineRow.Image(ref: local, aspectRatio: 1.5), confirmed = TimelineRow.Image(ref: remote, aspectRatio: 1.5)
        #expect(await model.mediaState.thumbnail(for: echo) == Data([7]))
        #expect(model.mediaState.cachedThumbnail(for: echo) == Data([7]) && model.mediaState.cachedThumbnail(for: confirmed) == nil)
        model.mediaState.adoptChangedPhotoReferences(rows: [photoRow(id: "1", ref: local)])
        model.mediaState.adoptChangedPhotoReferences(rows: [photoRow(id: "1", ref: remote)])
        #expect(model.mediaState.cachedThumbnail(for: confirmed) == Data([7]))
        #expect(await model.mediaState.thumbnail(for: confirmed) == Data([7]))
        #expect(port.thumbnailCalls == 1, "the confirmed reference was never fetched")
        #expect(await model.mediaState.thumbnail(for: .init(ref: MediaRef(token: "other"), aspectRatio: nil)) == nil)
    }

    @Test("without a media loader nothing is known")
    func noLoader() async throws {
        let model = try model(media: nil)
        let photo = TimelineRow.Image(ref: remote, aspectRatio: nil)
        #expect(model.mediaState.cachedThumbnail(for: photo) == nil)
        #expect(await model.mediaState.thumbnail(for: photo) == nil)
    }
}
