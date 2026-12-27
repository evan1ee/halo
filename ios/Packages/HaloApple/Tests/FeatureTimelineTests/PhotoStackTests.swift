import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Photo stacks: photos sent in a row show as folding slices")
struct PhotoStackTests {
    private func photo(
        _ id: String, text: String? = nil, own: Bool = false, continues: Bool = true, reply: TimelineRow.Reply? = nil, isSticker: Bool = false,
        delivery: TimelineRow.Delivery? = nil
    ) throws -> TimelineRow {
        var row = TimelineRow(
            id: id, style: own ? .ownMessage : .message, sender: own ? nil : "Mia", text: text ?? "\(id).jpg",
            image: .init(ref: MediaRef(token: id), aspectRatio: 1), eventID: try EventID("$\(id)"), isOwn: own, reply: reply, isSticker: isSticker)
        row.continuesRun = continues
        row.endsRun = false
        row.delivery = delivery
        return row
    }

    private func text(_ id: String, continues: Bool = false) -> TimelineRow {
        var row = TimelineRow(id: id, style: .message, sender: "Mia", text: "hello")
        row.continuesRun = continues
        return row
    }

    private func ids(_ rows: [TimelineRow]) -> [[String]] { TimelineEntry.entries(for: rows).map { $0.rows.map(\.id) } }

    // MARK: Which photos stack

    @Test("photos of one run are one item, named after its first photo; everything else keeps its own")
    func groups() throws {
        let rows = [text("t"), try photo("a"), try photo("b"), try photo("c"), text("u", continues: true), try photo("d")]
        #expect(ids(rows) == [["t"], ["a", "b", "c"], ["u"], ["d"]])
        #expect(TimelineEntry.entries(for: rows)[1].id == "a")
        #expect(TimelineEntry.entries(for: []).isEmpty)
    }

    @Test("a new run starts a new stack")
    func newRun() throws {
        #expect(ids([try photo("a", continues: false), try photo("b"), try photo("c", continues: false), try photo("d")]) == [["a", "b"], ["c", "d"]])
    }

    @Test("a caption, a quoted message or a sticker is never folded away")
    func staysAlone() throws {
        let quote = TimelineRow.Reply(eventID: nil, sender: "Evan", snippet: "Which one?")
        #expect(ids([try photo("a"), try photo("b", text: "The lake at noon"), try photo("c")]) == [["a"], ["b"], ["c"]])
        #expect(ids([try photo("a"), try photo("b", reply: quote), try photo("c")]) == [["a"], ["b"], ["c"]])
        #expect(ids([try photo("a"), try photo("b", isSticker: true), try photo("c")]) == [["a"], ["b"], ["c"]])
    }

    @Test("photos stack only with others of the same thread, and one that started a thread stays alone")
    func threads() throws {
        let root = try EventID("$root")
        var b = try photo("b"), c = try photo("c"), e = try photo("e")
        b.threadRoot = root
        b.startsThreadStretch = true
        c.threadRoot = root
        e.threadReplies = 2
        #expect(ids([try photo("a"), b, c, try photo("d"), e]) == [["a"], ["b", "c"], ["d"], ["e"]])
        #expect(c.shown(in: [b, c]).startsThreadStretch, "the open photo carries the stack's thread link")
    }

    // MARK: Which photo is open

    @Test("the first photo is open until another is chosen; the choice survives the stack growing at both ends")
    @MainActor func openPhoto() throws {
        let model = PhotoStackModel()
        let a = try photo("a"), b = try photo("b"), c = try photo("c")
        #expect(model.openRow(in: [a, b]).id == "a")
        model.open("b", in: [a, b])
        #expect(model.openRow(in: [a, b]).id == "b")
        #expect(model.openRow(in: [try photo("older"), a, b, c]).id == "b")
        model.open("a", in: [a, b, c])
        #expect(model.openRow(in: [a, b, c]).id == "a")
        #expect(model.openRow(in: [b, c]).id == "b", "the open photo was deleted: the one opened before it")
    }

    @Test("a photo that couldn't be sent opens by itself, until it was looked at")
    @MainActor func failedPhotoFirst() throws {
        let model = PhotoStackModel()
        let a = try photo("a", own: true, delivery: .sent), sending = try photo("b", own: true, delivery: .sending)
        let c = try photo("c", own: true, delivery: .sent), failed = try photo("b", own: true, delivery: .failed(recoverable: false))
        model.open("c", in: [a, sending, c])
        #expect(model.openRow(in: [a, sending, c]).id == "c")
        #expect(model.openRow(in: [a, failed, c]).id == "b")
        model.open("a", in: [a, failed, c])
        #expect(model.openRow(in: [a, failed, c]).id == "a", "a tap on another photo must not bounce back to the failed one")
    }

    @Test("a question about one photo closes when another becomes the open one")
    func presentationsBelongToOnePhoto() {
        var presented = RowPresentations()
        presented.show(.delete, for: "b")
        #expect(presented.shows(.delete, for: "b"))
        #expect(!presented.shows(.delete, for: "a") && !presented.shows(.info, for: "b"))
        presented.hide(.delete)
        #expect(presented == RowPresentations())
    }

    // MARK: What the open photo shows for the stack

    @Test("the open photo takes the stack's shape and read status, and keeps its own identity and reactions")
    func shownForStack() throws {
        var a = try photo("a", own: true, continues: false, delivery: .sent)
        a.showsReadStatus = false
        var b = try photo("b", own: true, delivery: .read)
        b.endsRun = true
        b.seenBy = 2
        let shown = a.shown(in: [a, b])
        #expect(shown.id == "a" && shown.eventID == a.eventID)
        #expect(!shown.continuesRun && shown.endsRun)
        #expect(shown.delivery == .read && shown.showsReadStatus && shown.seenBy == 2)
        #expect(b.shown(in: [a, b]).continuesRun == false)
        #expect(a.shown(in: []) == a)
    }

    @Test("a stack never looks sent while one of its photos isn't")
    func honestDelivery() throws {
        var sent = try photo("a", own: true, delivery: .sent)
        sent.showsReadStatus = false
        let sending = try photo("b", own: true, delivery: .sending), failed = try photo("c", own: true, delivery: .failed(recoverable: true))
        #expect(sent.shown(in: [sent, sending]).shownDelivery == .sending)
        #expect(failed.shown(in: [sent, sending, failed]).shownDelivery == .failed(recoverable: true))
        #expect(sent.shown(in: [sent, failed]).shownDelivery == nil)
    }

    // MARK: Layout

    @Test("up to six slices; the open one always has a neighbour on each side that has more photos")
    func window() {
        #expect(PhotoSliceLayout.window(count: 5, open: 4) == 0..<5)
        #expect(PhotoSliceLayout.window(count: 6, open: 5) == 0..<6)
        for open in 0..<12 {
            let window = PhotoSliceLayout.window(count: 12, open: open)
            #expect(window.count == 6 && window.contains(open))
            #expect(open == 0 || window.contains(open - 1))
            #expect(open == 11 || window.contains(open + 1))
            #expect(PhotoSliceLayout.hiddenCount(at: open, in: window, count: 12) == nil, "never over the open photo")
        }
    }

    @Test("an edge slice counts the photos that aren't in full view, itself included")
    func hiddenCounts() {
        #expect(PhotoSliceLayout.hiddenCount(at: 5, in: 0..<6, count: 12) == 7)
        #expect(PhotoSliceLayout.hiddenCount(at: 3, in: 3..<9, count: 12) == 4)
        #expect(PhotoSliceLayout.hiddenCount(at: 4, in: 0..<6, count: 12) == nil)
        #expect(PhotoSliceLayout.hiddenCount(at: 5, in: 0..<6, count: 6) == nil)
    }

    @Test("slices fill the width exactly and stay wide enough to tap", arguments: [2, 3, 4, 5, 6], [240.0, 279, 340])
    func widths(slices: Int, total: Double) {
        let widths = PhotoSliceLayout.widths(total: total, slices: slices)
        #expect(abs(widths.open + widths.closed * Double(slices - 1) + PhotoSliceLayout.gap * Double(slices - 1) - total) < 0.001)
        #expect(widths.closed >= 24 && widths.open > widths.closed * 2)
    }
}

@Suite("Photo stacks in an open chat")
@MainActor
struct PhotoStackTimelineTests {
    private let room = try! RoomID("!r:x.org")

    private func item(_ id: String, ts: TimeInterval, kind: TimelineEventKind? = nil) throws -> TimelineItem {
        let photo = TimelineEventKind.media(MediaAttachment(kind: .image, body: "\(id).jpg", source: MediaRef(token: id), width: 100, height: 100))
        return TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$\(id)"), sender: try UserID("@mia:x.org"), senderName: "Mia", timestamp: Date(timeIntervalSince1970: ts),
            isOwn: false, kind: kind ?? photo)))
    }

    private func opened(_ items: [TimelineItem], port: FakeTimelinePort = FakeTimelinePort(), receipts: FakeReadMarkerPort? = nil) async -> TimelineViewModel {
        port.addRoom(room, items: items)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), receipts: receipts.map { ReadReceiptCoordinator(port: $0, sleep: { _ in }) },
            room: room, dwell: .zero, sleep: { _ in })
        await model.start()
        for _ in 0..<200_000 where model.lastRowID == nil { await Task.yield() }
        return model
    }

    @Test("messages stay single rows; only the list groups them, and every row leads to its list item")
    func entriesFollowRows() async throws {
        let model = await opened([
            try item("t", ts: 1, kind: .text("look", isEdited: false)), try item("a", ts: 2), try item("b", ts: 3), try item("c", ts: 4),
        ])
        guard case .live(let rows, _, _, _) = model.content else { Issue.record("not live"); return }
        #expect(rows.map(\.id) == ["t", "a", "b", "c"])
        #expect(model.entryIDs == ["t", "a"])
        #expect(model.entryID(ofRow: "c") == "a" && model.entryID(ofRow: "t") == "t" && model.entryID(ofRow: "gone") == "gone")
        #expect(model.viewerPhotos.map(\.id) == ["a", "b", "c"])
    }

    @Test("a jump to a photo opens it in its stack")
    func jumpOpens() async throws {
        let model = await opened([try item("a", ts: 1), try item("b", ts: 2), try item("c", ts: 3)])
        #expect(await model.navigation.jump(toEvent: try EventID("$c")))
        #expect(model.photoStacks.openRow(in: model.entries[0].rows).id == "c")
    }

    @Test("a stack on screen reads up to its newest photo, whichever is open, also one that joins later")
    func readsWholeStack() async throws {
        let model = await opened([try item("a", ts: 1), try item("b", ts: 2)], receipts: FakeReadMarkerPort())
        model.entryVisibility(model.entries[0], isVisible: true)
        #expect(model.readTracker.candidate(isActive: true)?.event.rawValue == "$b")

        let grown = TimelineEntry(rows: model.entries[0].rows + [model.row(try item("c", ts: 3))])
        model.readTracker.update(items: [try item("a", ts: 1), try item("b", ts: 2), try item("c", ts: 3)])
        model.entryVisibility(grown, isVisible: true)
        #expect(model.readTracker.candidate(isActive: true)?.event.rawValue == "$c")
        model.entryVisibility(grown, isVisible: false)
        #expect(model.readTracker.candidate(isActive: true) == nil)
    }

    @Test("a stack that became a new list item stays seen when the old item reports leaving after it")
    func replacedItem() async throws {
        let model = await opened([try item("a", ts: 1), try item("b", ts: 2), try item("c", ts: 3)])
        let old = model.entries[0], new = TimelineEntry(rows: Array(old.rows.dropFirst()))
        model.entryVisibility(old, isVisible: true)
        model.entryVisibility(new, isVisible: true)
        model.entryVisibility(old, isVisible: false)
        #expect(model.readTracker.candidate(isActive: true)?.event.rawValue == "$c")
    }
}
