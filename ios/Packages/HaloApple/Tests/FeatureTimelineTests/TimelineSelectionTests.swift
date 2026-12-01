import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Multi-select (MESSAGING FR-11, M20-16)")
struct TimelineSelectionTests {
    let room: RoomID
    let port = FakeTimelinePort()

    init() throws { room = try RoomID("!sel:x.org") }

    private func message(_ id: String, _ text: String, own: Bool = false, sender: String = "@alice:x.org", name: String = "Alice", at second: Double = 0) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$\(id)"), sender: try UserID(own ? "@me:x.org" : sender), senderName: own ? "Me" : name,
            timestamp: Date(timeIntervalSince1970: 34_860 + second * 60), isOwn: own, kind: .text(text, isEdited: false))))
    }

    private func other(_ id: String, _ kind: TimelineEventKind, eventID: String? = nil) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try eventID.map { try EventID($0) }, sender: try UserID("@alice:x.org"), senderName: "Alice",
            timestamp: Date(timeIntervalSince1970: 34_860), isOwn: false, kind: kind)))
    }

    /// A started view model over `items`, with forwarding wired to the fake.
    private func model(_ items: [TimelineItem]) async -> TimelineViewModel {
        port.addRoom(room, items: items)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        model.forwarder = ForwardCoordinator(timeline: port, media: FakeMediaPort())
        model.loadForwardTargets = { (sourceIsEncrypted: false, targets: []) }
        await model.start()
        await settle(model) { if case .live = $0.content { true } else { false } }
        return model
    }

    private func settle(_ model: TimelineViewModel, _ done: (TimelineViewModel) -> Bool) async {
        for _ in 0..<500_000 where !done(model) { await Task.yield() }
    }

    private func row(_ model: TimelineViewModel, _ id: String) -> TimelineRow? {
        guard case .live(let rows, _, _, _) = model.content else { return nil }
        return rows.first { $0.eventID?.rawValue == "$\(id)" }
    }

    @Test("only confirmed messages can be selected: not state events, redacted placeholders or messages still sending")
    func selectableRows() async throws {
        let model = await model([
            try message("a", "hello"),
            try other("state", .otherState, eventID: "$state"),
            try other("gone", .redacted, eventID: "$gone"),
            try other("echo", .text("sending", isEdited: false)),  // no event ID yet
        ])
        #expect(row(model, "a")?.isSelectable == true)
        #expect(row(model, "state")?.isSelectable != true)
        #expect(row(model, "gone")?.isSelectable != true)
        guard case .live(let rows, _, _, _) = model.content else { Issue.record("not live"); return }
        #expect(rows.filter(\.isSelectable).map(\.text) == ["hello"])

        for notSelectable in rows.filter({ !$0.isSelectable }) {
            await model.selection.begin(with: notSelectable)
            #expect(!model.selection.isSelecting)
        }
        await model.selection.begin(with: try #require(row(model, "a")))
        #expect(model.selection.isSelecting && model.selection.count == 1)
    }

    @Test("the selection survives new messages arriving, and is read in timeline order whatever order it was made in")
    func survivesNewMessagesAndKeepsOrder() async throws {
        let model = await model([try message("a", "one", at: 0), try message("b", "two", at: 1), try message("c", "three", at: 2)])
        await model.selection.begin(with: try #require(row(model, "c")))
        model.selection.toggle(try #require(row(model, "a")))
        try port.emit(.pushBack(try message("d", "four", at: 3)), in: room)
        await settle(model) { row($0, "d") != nil }
        #expect(model.selection.count == 2)
        #expect(model.selection.selectedRows.map(\.text) == ["one", "three"])

        model.selection.toggle(try #require(row(model, "d")))
        model.selection.toggle(try #require(row(model, "a")))  // unticks
        #expect(model.selection.selectedRows.map(\.text) == ["three", "four"])
        model.selection.cancel()
        #expect(!model.selection.isSelecting && model.selection.count == 0)
    }

    @Test("a selection holds at most 50 messages: the 51st is refused and the person is told")
    func limit() async throws {
        let items = try (0..<55).map { try message("m\($0)", "text \($0)", at: Double($0)) }
        let model = await model(items)
        await model.selection.begin(with: try #require(row(model, "m0")))
        for index in 1..<55 { model.selection.toggle(try #require(row(model, "m\(index)"))) }
        #expect(model.selection.count == 50)
        #expect(model.selection.report == "You can select up to 50 messages.")
        model.selection.toggle(try #require(row(model, "m3")))  // unticking still works at the limit
        #expect(model.selection.count == 49 && model.selection.report == nil)
    }

    @Test("Delete is on only when every selected message may be deleted under the room's power levels")
    func deletabilityFollowsPowerLevels() async throws {
        let model = await model([try message("mine", "mine", own: true), try message("theirs", "theirs", at: 1)])
        await model.selection.begin(with: try #require(row(model, "mine")))
        #expect(model.selection.canDelete && model.selection.deleteBlockedReason == nil)
        model.selection.toggle(try #require(row(model, "theirs")))
        #expect(!model.selection.canDelete)
        #expect(model.selection.deleteBlockedReason == "You can't delete other people's messages in this chat.")

        // A moderator's levels: begin again reads them.
        port.setRedactionPermissions(RedactionPermissions(canRedactOwn: true, canRedactOther: true), in: room)
        model.selection.cancel()
        await model.selection.begin(with: try #require(row(model, "mine")))
        model.selection.toggle(try #require(row(model, "theirs")))
        #expect(model.selection.canDelete && model.selection.deleteBlockedReason == nil)
    }

    @Test("deleting redacts each selected message in timeline order; when all go, selection ends and nothing is reported")
    func deleteAll() async throws {
        let model = await model([try message("a", "one"), try message("b", "two", own: true, at: 1), try message("c", "three", at: 2)])
        port.setRedactionPermissions(RedactionPermissions(canRedactOwn: true, canRedactOther: true), in: room)
        await model.selection.begin(with: try #require(row(model, "c")))
        model.selection.toggle(try #require(row(model, "a")))
        model.selection.toggle(try #require(row(model, "b")))
        await model.selection.requestDelete()
        #expect(model.selection.confirmingDelete)
        await model.selection.deleteSelected()
        #expect(port.deletedEvents(in: room).map(\.rawValue) == ["$a", "$b", "$c"])
        #expect(!model.selection.isSelecting && model.selection.report == nil)
    }

    @Test("a refused deletion is reported once with how many failed; the rest are deleted and the failed one stays selected")
    func partialDeleteFailure() async throws {
        let model = await model([try message("a", "one"), try message("b", "two", at: 1), try message("c", "three", at: 2)])
        port.setRedactionPermissions(RedactionPermissions(canRedactOwn: true, canRedactOther: true), in: room)
        port.failDeletes(of: [try EventID("$b")], with: .forbidden, in: room)
        await model.selection.begin(with: try #require(row(model, "a")))
        model.selection.toggle(try #require(row(model, "b")))
        model.selection.toggle(try #require(row(model, "c")))
        await model.selection.deleteSelected()
        #expect(port.deletedEvents(in: room).map(\.rawValue) == ["$a", "$c"])
        #expect(model.selection.report == "Couldn't delete 1 of 3 messages. The others were deleted.")
        #expect(model.selection.isSelecting)
        #expect(model.selection.selectedRows.map(\.text) == ["two"])
        #expect(!model.selection.isDeleting)
    }

    @Test("when no deletion works the report is the plain error sentence, not a count")
    func allDeletesFail() async throws {
        let model = await model([try message("a", "one", own: true), try message("b", "two", own: true, at: 1)])
        port.failDeletes(of: [try EventID("$a"), try EventID("$b")], with: .network(retryable: true), in: room)
        await model.selection.begin(with: try #require(row(model, "a")))
        model.selection.toggle(try #require(row(model, "b")))
        await model.selection.deleteSelected()
        #expect(model.selection.report == HaloErrorCopy.message(for: .network(retryable: true), during: .deleteMessages))
        #expect(model.selection.count == 2 && port.deletedEvents(in: room).isEmpty)
    }

    @Test("Copy joins one sender's messages by line, and puts the sender and time above each when there is more than one sender")
    func copyText() async throws {
        let model = await model([
            try message("a", "first", at: 0), try message("b", "second", at: 1),
            try message("c", "from bob", sender: "@bob:x.org", name: "Bob", at: 2), try message("d", "mine", own: true, at: 3),
        ])
        await model.selection.begin(with: try #require(row(model, "a")))
        #expect(model.selection.copyText == "first")
        model.selection.toggle(try #require(row(model, "b")))
        #expect(model.selection.copyText == "first\nsecond")

        model.selection.toggle(try #require(row(model, "c")))
        model.selection.toggle(try #require(row(model, "d")))
        let time = { (id: String) in self.row(model, id)?.time ?? "" }
        #expect(model.selection.copyText == "Alice, \(time("a"))\nfirst\n\nAlice, \(time("b"))\nsecond\n\nBob, \(time("c"))\nfrom bob\n\nYou, \(time("d"))\nmine")

        var written: [String] = []
        model.selection.copy { written.append($0) }
        #expect(written.count == 1 && !model.selection.isSelecting)
    }

    @Test("Copy skips what has no text (a photo without a caption) and is off when nothing selected has text")
    func copySkipsMedia() async throws {
        let image = TimelineEventKind.media(MediaAttachment(kind: .image, body: "cat.png", source: MediaRef(token: "t"), width: 10, height: 10))
        let model = await model([try message("a", "words"), try other("p", image, eventID: "$p")])
        await model.selection.begin(with: try #require(row(model, "p")))
        #expect(!model.selection.canCopy)  // "cat.png" is only the file name, not something written
        model.selection.toggle(try #require(row(model, "a")))
        #expect(model.selection.copyText == "words")
    }

    @Test("Forward carries the selected messages in timeline order and is off when one of them can't be forwarded")
    func forwardPayloadsInOrder() async throws {
        let poll = TimelineEventKind.poll(PollDetails(question: "Lunch?", options: [PollOption(id: "1", text: "Yes")]))
        let model = await model([try message("a", "one"), try message("b", "two", at: 1), try other("poll", poll, eventID: "$poll")])
        await model.selection.begin(with: try #require(row(model, "b")))
        model.selection.toggle(try #require(row(model, "a")))
        #expect(model.selection.canForward)
        model.selection.beginForward()
        #expect(model.selection.forwardModel?.payloads == [.text("one"), .text("two")])
        model.selection.endForward()
        #expect(model.selection.forwardModel == nil && model.selection.isSelecting)

        model.selection.toggle(try #require(row(model, "poll")))
        #expect(!model.selection.canForward)
        model.selection.beginForward()
        #expect(model.selection.forwardModel == nil)
    }

    @Test("forwarding a selection to a chat sends every message in order, retries only what failed, and ends selection when done")
    func forwardBatchThroughTheSheetModel() async throws {
        let target = try RoomID("!target:x.org")
        port.addRoom(target)
        let model = await model([try message("a", "one"), try message("b", "two", at: 1), try message("c", "three", at: 2)])
        model.loadForwardTargets = { (sourceIsEncrypted: false, targets: [ForwardTarget(id: target, name: "Target", isEncrypted: false)]) }
        port.failSends(of: "two", with: .network(retryable: true), in: target)
        await model.selection.begin(with: try #require(row(model, "a")))
        model.selection.toggle(try #require(row(model, "b")))
        model.selection.toggle(try #require(row(model, "c")))
        model.selection.beginForward()
        let sheet = try #require(model.selection.forwardModel)
        await sheet.load()
        sheet.toggle(target)
        await sheet.requestForward()
        #expect(port.sentTexts(in: target) == ["one", "three"])
        #expect(!sheet.completed && sheet.selected == [target])
        #expect(sheet.errorMessage == "Couldn't forward 1 of 3 messages to Target. Tap Forward to retry the rest.")

        port.failSends(of: "two", with: .network(retryable: true), in: target)  // still failing: the retry sends only "two"
        await sheet.requestForward()
        #expect(port.sentTexts(in: target) == ["one", "three"])
    }
}
