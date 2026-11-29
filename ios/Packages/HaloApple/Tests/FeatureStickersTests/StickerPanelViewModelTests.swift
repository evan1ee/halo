import Foundation
#if canImport(ImageIO) && canImport(CoreGraphics)
import CoreGraphics
import ImageIO
#endif
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureStickers

@MainActor
@Suite("StickerPanelViewModel")
struct StickerPanelViewModelTests {
    private let room = try! RoomID("!r:x.org")
    private var ref: PackRef { PackRef(room: try! RoomID("!pack:x.org"), stateKey: "cats") }
    private func sticker(_ code: String, image: MediaRef? = nil) -> Sticker {
        Sticker(pack: ref, shortcode: code, body: nil, url: "mxc://x.org/\(code)", info: nil, image: image)
    }

    private func make(
        send: @escaping @MainActor (Sticker) async throws(HaloError) -> Void = { _ in }, log: HaloLog? = nil
    ) -> (StickerPanelViewModel, FakeStickerPrefs) {
        let pack = StickerPack(ref: ref, displayName: "Cats", avatarURL: nil, usage: [.sticker], attribution: nil, stickers: ["cat_wave", "dog"].map { sticker($0) }, source: .userEnabled)
        let prefs = FakeStickerPrefs()
        let library = StickerLibrary(packs: FakeStickerPacks(StickerPackLoad(packs: [pack])), prefs: prefs)
        return (StickerPanelViewModel(library: library, room: room, send: send, log: log), prefs)
    }

    private func settle(_ condition: () -> Bool) async {
        for _ in 0..<200_000 where !condition() { await Task.yield() }
    }

    @Test("the panel loads, shows the packs, and says when there is nothing")
    func loads() async {
        let (model, _) = make()
        #expect(model.isLoading && model.emptyMessage == "Loading stickers…")
        await model.start()
        await settle { !model.snapshot.packs.isEmpty }
        #expect(!model.isLoading && model.snapshot.packs.map(\.displayName) == ["Cats"] && model.emptyMessage == nil)
        await model.stop()
        let empty = StickerPanelViewModel(library: StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs()), room: nil, send: { _ in })
        await empty.start()
        await settle { empty.snapshot.phase == .ready }
        #expect(!empty.isLoading && empty.emptyMessage == "No sticker packs yet.")
    }

    @Test("packs the user added that can't be read are announced, with the right count")
    func unavailable() async throws {
        let gone = [PackRef(room: try RoomID("!a:x.org"), stateKey: "a"), PackRef(room: try RoomID("!b:x.org"), stateKey: "b")]
        let library = StickerLibrary(packs: FakeStickerPacks(StickerPackLoad(packs: [], unavailable: gone)), prefs: FakeStickerPrefs())
        let model = StickerPanelViewModel(library: library, room: nil, send: { _ in })
        #expect(model.unavailableNotice == nil)
        await model.start()
        await settle { model.snapshot.phase == .ready }
        #expect(model.unavailableNotice == "2 packs you added are unavailable.")
        await model.stop()
    }

    @Test("a tap sends the sticker once and records it as recent; the recents come back on the next open")
    func tapping() async {
        var sent: [String] = []
        let (model, prefs) = make(send: { sent.append($0.shortcode) })
        await model.start()
        await settle { !model.snapshot.packs.isEmpty }
        await model.tap(sticker("cat_wave"))
        #expect(sent == ["cat_wave"] && model.sendError == nil)
        await settle { model.snapshot.recents.count == 1 }
        #expect(model.snapshot.recents.map(\.shortcode) == ["cat_wave"])
        await model.stop()
        #expect(prefs.saves.last?.recents.count == 1)
    }

    @Test("a failed send keeps the sticker out of the recents and shows an honest error")
    func failing() async {
        let (model, prefs) = make(send: { (_: Sticker) async throws(HaloError) in throw HaloError.network(retryable: true) })
        await model.start()
        await settle { !model.snapshot.packs.isEmpty }
        await model.tap(sticker("dog"))
        #expect(model.sendError == "Can't reach the server. The sticker wasn't sent.")
        model.dismissSendError()
        #expect(model.sendError == nil)
        await model.stop()
        #expect(prefs.saves.isEmpty && model.snapshot.recents.isEmpty)
    }

    @Test("an unexpected send failure shows no code; the log keeps it (DESIGN_SYSTEM §12)")
    func failureCodeGoesToTheLog() async {
        let sink = RingLogSink()
        let (model, _) = make(
            send: { (_: Sticker) async throws(HaloError) in throw HaloError.internal(code: "SDK_GENERIC") },
            log: HaloLog(category: .ui, sink: sink, minimum: .debug, salt: 1))
        await model.start()
        await settle { !model.snapshot.packs.isEmpty }
        await model.tap(sticker("dog"))
        #expect(model.sendError == "The sticker couldn't be sent.")
        #expect(sink.snapshot().contains { $0.contains("INTERNAL_SDK_GENERIC") })
        await model.stop()
    }

    @Test("search shows matches and hides the sections; favourites toggle")
    func searchAndFavourite() async {
        let (model, _) = make()
        await model.start()
        await settle { !model.snapshot.packs.isEmpty }
        model.query = "cat"
        await settle { !model.results.isEmpty }
        #expect(model.isSearching && model.results.map(\.shortcode) == ["cat_wave"])
        model.query = "zzz"
        await settle { model.results.isEmpty }
        #expect(model.emptyMessage == "No stickers match “zzz”.")
        model.query = ""
        #expect(!model.isSearching)
        await model.toggleFavourite(sticker("dog"))
        await settle { model.isFavourite(sticker("dog")) }
        #expect(model.isFavourite(sticker("dog")) && model.snapshot.favourites.map(\.shortcode) == ["dog"])
        await model.stop()
    }

    private struct Preparer: ImagePreparing {
        func prepare(data: Data, filename: String) throws(HaloError) -> OutgoingImage {
            OutgoingImage(data: data, filename: filename, mimeType: "image/png", width: 512, height: 512)
        }
    }

    @Test("a new pack: shortcodes come from file names, problems are shown, create needs a name and valid unique shortcodes, and the panel reloads after")
    func newPack() async {
        let port = FakeStickerPackCreation()
        var reloaded = 0
        let model = NewPackViewModel(creator: StickerPackCreator(port: port, preparer: Preparer())) { reloaded += 1 }
        #expect(!model.canCreate)
        model.add(data: Data([1]), filename: "Happy Cat.png")
        model.add(data: Data([2]), filename: "Happy Cat.png")
        #expect(model.items.map(\.shortcode) == ["Happy_Cat", "Happy_Cat-2"])
        #expect(!model.canCreate)  // no name
        model.name = "Cats"
        #expect(model.canCreate)
        model.setShortcode("Happy_Cat", for: model.items[1])
        #expect(model.problem(with: model.items[1]) == "Another sticker has this name." && !model.canCreate)
        model.setShortcode("bad name", for: model.items[1])
        #expect(model.problem(with: model.items[1]) == "Use letters, digits, - and _ (up to 100)." && !model.canCreate)
        model.remove(model.items[1])
        #expect(model.canCreate)

        port.fail(with: .network(retryable: true))
        await model.create()
        #expect(model.phase == .failed("Can't reach the server. Nothing was created; try again.") && reloaded == 0)
        #expect(model.canCreate)  // retryable right away without dismissing the error first
        model.dismissError()
        #expect(model.phase == .editing && model.items.count == 1 && model.name == "Cats")  // nothing was lost

        port.fail(with: .network(retryable: true))
        await model.create()
        #expect(model.canCreate)
        port.fail(with: nil)
        await model.create()
        #expect(model.phase == .done && reloaded == 1)
        #expect(port.created.map(\.name) == ["Cats"] && port.created[0].images.map(\.shortcode) == ["Happy_Cat"])
    }

    @Test("the panel offers pack creation only when it was given the means")
    func panelCreation() async {
        let library = StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs())
        let without = StickerPanelViewModel(library: library, room: nil, send: { _ in })
        #expect(!without.canCreatePack && without.beginNewPack() == nil)
        let creator = StickerPackCreator(port: FakeStickerPackCreation(), preparer: Preparer())
        let with = StickerPanelViewModel(library: library, room: nil, newPack: { done in NewPackViewModel(creator: creator, onCreated: done) }, send: { _ in })
        #expect(with.canCreatePack && with.beginNewPack() != nil)
    }

    @Test("the first sticker into an encrypted room waits for the one-time notice; after confirming it is sent and the notice stays acknowledged")
    func encryptionNotice() async {
        var sent: [String] = []
        var seen = false
        let pack = StickerPack(ref: ref, displayName: "Cats", avatarURL: nil, usage: [.sticker], attribution: nil, stickers: [sticker("cat_wave")], source: .userEnabled)
        let library = StickerLibrary(packs: FakeStickerPacks(StickerPackLoad(packs: [pack])), prefs: FakeStickerPrefs())
        let model = StickerPanelViewModel(
            library: library, room: room,
            notice: .init(roomIsEncrypted: { true }, isAcknowledged: { seen }, acknowledge: { seen = true }),
            send: { sent.append($0.shortcode) })
        await model.tap(sticker("cat_wave"))
        #expect(sent.isEmpty && model.pendingNotice?.shortcode == "cat_wave")
        model.cancelNotice()
        #expect(model.pendingNotice == nil && sent.isEmpty && !seen)
        await model.tap(sticker("cat_wave"))
        await model.confirmNotice()
        #expect(sent == ["cat_wave"] && seen && model.pendingNotice == nil)
        await model.tap(sticker("cat_wave"))
        #expect(sent == ["cat_wave", "cat_wave"] && model.pendingNotice == nil)
    }

    @Test("an unencrypted room never shows the notice")
    func plainRoom() async {
        var sent = 0
        let model = StickerPanelViewModel(
            library: StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs()), room: room,
            notice: .init(roomIsEncrypted: { false }, isAcknowledged: { false }, acknowledge: {}), send: { _ in sent += 1 })
        await model.tap(sticker("x"))
        #expect(sent == 1 && model.pendingNotice == nil)
    }

    @Test("a failed send after confirming doesn't record the acknowledgement; the notice returns, and a later success records it once")
    func failedSendKeepsConsent() async {
        let fail = Flag(true)
        var acknowledged = 0
        var seen = false
        let model = StickerPanelViewModel(
            library: StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs()), room: room,
            notice: .init(roomIsEncrypted: { true }, isAcknowledged: { seen }, acknowledge: { seen = true; acknowledged += 1 }),
            send: { (_: Sticker) async throws(HaloError) in if fail.value { throw HaloError.network(retryable: true) } })
        await model.tap(sticker("a"))
        await model.confirmNotice()
        #expect(!seen && acknowledged == 0 && model.sendError != nil && model.pendingNotice == nil)
        await model.tap(sticker("a"))  // the notice is shown again
        #expect(model.pendingNotice != nil)
        fail.value = false
        await model.confirmNotice()
        #expect(seen && acknowledged == 1 && model.sendError == nil)
    }

    @Test("cancelling discards the pending sticker without sending or recording the acknowledgement")
    func cancelDiscards() async {
        var sent = 0
        var seen = false
        let model = StickerPanelViewModel(
            library: StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs()), room: room,
            notice: .init(roomIsEncrypted: { true }, isAcknowledged: { seen }, acknowledge: { seen = true }), send: { _ in sent += 1 })
        await model.tap(sticker("a"))
        model.cancelNotice()
        await model.confirmNotice()  // nothing is pending any more
        #expect(sent == 0 && !seen && model.pendingNotice == nil)
    }

    @Test("the acknowledgement is per device: once given, other encrypted rooms don't ask again")
    func acknowledgementIsNotPerRoom() async {
        var seen = false
        var sent = 0
        let other = try! RoomID("!other:x.org")
        for target in [room, other] {
            let model = StickerPanelViewModel(
                library: StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs()), room: target,
                notice: .init(roomIsEncrypted: { true }, isAcknowledged: { seen }, acknowledge: { seen = true }), send: { _ in sent += 1 })
            await model.tap(sticker("a"))
            if target == room { await model.confirmNotice() }
        }
        #expect(sent == 2 && seen)
    }

    #if canImport(ImageIO) && canImport(CoreGraphics)
    @Test("at most 12 grid stickers animate at once; static stickers don't use a slot; disappearing cells free their slot (STICKERS §5)")
    func animationCap() async throws {
        let animatedGIF = try Self.makeGIF(frames: 2)
        let staticGIF = try Self.makeGIF(frames: 1)
        let port = FakeMediaPort()
        let staticSticker = sticker("still", image: MediaRef(token: "still"))
        port.add(try #require(staticSticker.image), data: staticGIF)
        let animatedStickers = (0..<16).map { sticker("anim_\($0)", image: MediaRef(token: "anim_\($0)")) }
        for item in animatedStickers { port.add(try #require(item.image), data: animatedGIF) }

        let library = StickerLibrary(packs: FakeStickerPacks(), prefs: FakeStickerPrefs())
        let model = StickerPanelViewModel(library: library, media: MediaLoader(port: port), room: room, send: { _ in })

        // Static stickers never consume an animation slot.
        let staticResult = await model.animatedContent(for: staticSticker, cell: UUID())
        #expect(staticResult == nil && model.activeAnimationCount == 0)

        // 15 concurrent animated cells: at most 12 win slots.
        let cells = (0..<15).map { _ in UUID() }
        let tasks = (0..<15).map { i in
            let item = animatedStickers[i]
            let cell = cells[i]
            return Task { (cell, await model.animatedContent(for: item, cell: cell) != nil) }
        }
        var granted: [UUID] = []
        for task in tasks {
            let (cell, ok) = await task.value
            if ok { granted.append(cell) }
        }
        #expect(granted.count == StickerPanelViewModel.maxSimultaneousAnimations)
        #expect(model.activeAnimationCount == StickerPanelViewModel.maxSimultaneousAnimations)

        // While at cap, a 16th cell is rejected before fetching full media bytes.
        let callsBefore = port.contentCalls
        let rejected = await model.animatedContent(for: animatedStickers[15], cell: UUID())
        #expect(rejected == nil && port.contentCalls == callsBefore)

        // Releasing one cell frees a slot for the 16th cell.
        let released = try #require(granted.first)
        model.releaseAnimation(for: released)
        #expect(model.activeAnimationCount == StickerPanelViewModel.maxSimultaneousAnimations - 1)
        let nextCell = UUID()
        let admitted = await model.animatedContent(for: animatedStickers[15], cell: nextCell)
        #expect(admitted != nil && model.activeAnimationCount == StickerPanelViewModel.maxSimultaneousAnimations)

        // Closing the panel frees all slots.
        await model.stop()
        #expect(model.activeAnimationCount == 0)
    }

    private static func makeGIF(frames: Int) throws -> Data {
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, frames, nil))
        let space = CGColorSpaceCreateDeviceRGB()
        var pixel: [UInt8] = [255, 0, 0, 255]
        let ctx = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let frame = try #require(ctx.makeImage())
        for _ in 0..<frames {
            CGImageDestinationAddImage(dest, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }
    #endif
}

@MainActor private final class Flag {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}
