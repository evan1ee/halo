import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("TimelineViewModel")
struct TimelineViewModelTests {
    private func model() throws -> TimelineViewModel {
        TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    }

    private func event(_ kind: TimelineEventKind, own: Bool = false, name: String? = "Alice") -> TimelineItem {
        TimelineItem(
            id: TimelineItemID("id"),
            content: .event(TimelineEvent(
                eventID: nil, sender: try? UserID("@alice:x.org"), senderName: name, timestamp: Date(timeIntervalSince1970: 0),
                isOwn: own, kind: kind)))
    }

    @Test("text, notice, emote and media rows carry the sender and a readable label")
    func messages() throws {
        let model = try model()
        let source = TimelineRow.Source(sender: "@alice:x.org", eventID: nil, body: "hi", formattedBody: nil)
        var expected = TimelineRow(id: "id", style: .message, sender: "Alice", text: "hi", forwardPayload: .text("hi"), source: source)
        expected.senderID = "@alice:x.org"
        expected.timestamp = Date(timeIntervalSince1970: 0)
        expected.time = model.row(event(.text("hi", isEdited: false))).time
        #expect(model.row(event(.text("hi", isEdited: false))) == expected && expected.time?.hasPrefix("12:00") == true)
        let edited = model.row(event(.text("hi", isEdited: true), own: true))
        #expect(edited.text == "hi" && edited.isEdited)
        let editedEmoji = model.row(event(.text("🎉", isEdited: true), own: true))
        #expect(editedEmoji.text == "🎉" && editedEmoji.isEdited && editedEmoji.isJumboEmoji)
        #expect(model.row(event(.text("hi", isEdited: false), own: true)).style == .ownMessage)
        #expect(model.row(event(.emote("waves", isEdited: false))).text == "Alice waves")
        #expect(model.row(event(.media(MediaAttachment(kind: .file, body: "a.pdf", source: nil)))).text == "[File] a.pdf")
        let image = model.row(event(.media(MediaAttachment(kind: .image, body: "cat.png", source: MediaRef(token: "t"), width: 200, height: 100))))
        #expect(image.text == "cat.png" && image.image == .init(ref: MediaRef(token: "t"), aspectRatio: 2))
        #expect(model.row(event(.media(MediaAttachment(kind: .image, body: "x.png", source: nil)))).text == "[Image] x.png")
        #expect(model.row(event(.notice("fyi", isEdited: false))).style == .notice)
        #expect(model.row(event(.sticker(body: "", source: nil))).text == "Sticker (can't be shown)")
        #expect(model.row(event(.sticker(body: "Cat", source: nil))).text == "[Sticker] Cat")
        #expect(model.row(event(.emote("waves", isEdited: false))).source?.body == "waves")
        #expect(image.source?.body == "cat.png")
        #expect(model.row(event(.media(MediaAttachment(kind: .file, body: "a.pdf", source: MediaRef(token: "f"))))).source?.body == "a.pdf")
    }

    @Test("undecryptable, deleted and unsupported events are shown honestly, never hidden")
    func placeholders() throws {
        let model = try model()
        #expect(model.row(event(.undecryptable(.unknown))).text.hasPrefix("Waiting for this message"))
        #expect(model.row(event(.redacted)).text == "Message deleted")
        #expect(model.row(event(.unsupported)).text == "Unsupported event")
        // The icon follows what the row is, not its wording, which changes with the language (M21-6).
        let symbols = [event(.redacted), event(.unsupported), event(.undecryptable(.unknown))]
            .map { RowView.placeholderSymbol(model.row($0).placeholder) }
        #expect(symbols == ["trash", "questionmark.square.dashed", "lock"])
    }

    @Test("a sender without a display name falls back to the user ID, not an empty label")
    func senderFallback() throws {
        #expect(try model().row(event(.text("x", isEdited: false), name: nil)).sender == "@alice:x.org")
    }

    @Test("membership and date rows")
    func stateAndDates() throws {
        let model = try model()
        #expect(model.row(event(.membership(user: nil, displayName: "Bob", change: .joined))).text == "Bob joined")
        let divider = TimelineItem(id: TimelineItemID("d"), content: .virtual(.dateDivider(Date(timeIntervalSince1970: 0))))
        #expect(model.row(divider).text == "Jan 1, 1970")
    }

    @Test("day dividers read Today, Yesterday, a weekday, then the date")
    func dayTitles() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateStyle = .medium
        let now = Date(timeIntervalSince1970: 1_795_255_200) // Saturday 21 Nov 2026, 10:00 UTC
        func title(daysAgo: Double) -> String { TimelineViewModel.dayTitle(now.addingTimeInterval(-daysAgo * 86_400), now: now, formatter: formatter) }
        #expect(title(daysAgo: 0) == "Today")
        #expect(title(daysAgo: 1) == "Yesterday")
        #expect(title(daysAgo: 3) == "Wednesday")
        #expect(title(daysAgo: 10) == "Wed, Nov 11")
        #expect(title(daysAgo: 400) == "Oct 17, 2025")
    }

    @Test("statuses map to opening, live and failed content")
    func statuses() throws {
        let model = try model()
        model.apply(.opening)
        #expect(model.content == .opening)
        model.apply(.failed(.notFound))
        #expect(model.content == .failed("This room isn't available."))
        model.apply(.live(.init(items: [event(.redacted)], isPaginating: false, reachedStart: true, paginationError: nil)))
        guard case .live(let rows, _, let canLoadEarlier, _) = model.content else { Issue.record("not live"); return }
        #expect(rows.count == 1 && !canLoadEarlier)
    }

    @Test("consecutive room-setting rows collapse into one; other rows are kept")
    func collapses() throws {
        let model = try model()
        let items = [event(.otherState), event(.otherState), event(.text("hi", isEdited: false)), event(.otherState)]
        let rows = TimelineRowOracle.collapsingStateRuns(items.map(model.row), items: items)
        #expect(rows.map(\.text) == ["The room was updated", "hi", "The room was updated"])
        let joined = event(.membership(user: nil, displayName: "Ann", change: .joined))
        let setup = [event(.otherState), joined, event(.otherState), joined, event(.text("hi", isEdited: false)), event(.otherState)]
        let setupRows = TimelineRowOracle.collapsingStateRuns(setup.map(model.row), items: setup)
        #expect(setupRows.map(\.text).filter { $0 == "The room was updated" }.count == 2)
        #expect(setupRows.count == 5)
    }

    @Test("a refused send says why in plain words, and offers Send anyway only where the SDK can")
    func refusedSendsSayWhy() throws {
        let model = try model()
        let bob = try UserID("@bob:x.org")
        func own(_ failure: SendFailure?) -> TimelineItem {
            TimelineItem(id: TimelineItemID("o"), content: .event(TimelineEvent(
                eventID: nil, sender: nil, senderName: "Me", timestamp: Date(timeIntervalSince1970: 0), isOwn: true,
                kind: .text("hi", isEdited: false), sendState: .failed(recoverable: false), localID: "txn", sendFailure: failure)))
        }
        model.senderNames = [bob: "Bob"]
        #expect(model.row(own(.unverifiedDevices(users: [bob]))).status == "Not sent: Bob has a device you haven't verified.")
        #expect(model.row(own(.unverifiedDevices(users: [bob]))).canSendAnyway)
        #expect(model.row(own(.identityChanged(users: [bob]))).status == "Not sent: Bob was verified, and now has a different identity.")
        #expect(model.row(own(.identityChanged(users: [bob]))).canSendAnyway)
        for failure in [SendFailure.needsVerification, .sessionExpired, .mediaGone] {
            let row = model.row(own(failure))
            #expect(row.status?.hasPrefix("Not sent: ") == true && !row.canSendAnyway, "\(failure)")
        }
        #expect(model.row(own(.other)).status == "Not sent" && !model.row(own(.other)).canSendAnyway)
        #expect(TimelineViewModel.status(of: .failed(recoverable: false), failure: .unverifiedDevices(users: []), names: [:]) == "Not sent: Someone in this chat has a device you haven't verified.")
    }

    @Test("unconfirmed own messages say so; sent ones carry no status")
    func sendStatus() throws {
        let model = try model()
        func own(_ state: SendState) -> TimelineItem {
            TimelineItem(id: TimelineItemID("o"), content: .event(TimelineEvent(
                eventID: nil, sender: nil, senderName: "Me", timestamp: Date(timeIntervalSince1970: 0), isOwn: true,
                kind: .text("hi", isEdited: false), sendState: state)))
        }
        #expect(model.row(own(.sent)).status == nil)
        #expect(model.row(own(.sending)).status == "Sending…")
        #expect(model.row(own(.failed(recoverable: true))).status?.contains("retry") == true)
        #expect(model.row(own(.failed(recoverable: false))).status == "Not sent")
    }

    @Test("a successful send clears the draft; a failed send keeps it and explains")
    func composer() async throws {
        let port = FakeTimelinePort()
        let room = try RoomID("!r:x.org")
        port.addRoom(room, items: [event(.text("one", isEdited: false))])
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        for _ in 0..<500_000 { if case .live = model.content { break }; await Task.yield() }

        model.composer.draft = "  "
        #expect(!model.composer.canSend)
        model.composer.draft = "hello"
        #expect(model.composer.canSend)
        await model.send()
        #expect(model.composer.draft.isEmpty && model.composer.sendError == nil)
        #expect(port.sentTexts(in: room) == ["hello"])

        await model.stop()  // closed timeline: the send is refused, the text must survive
        model.composer.draft = "kept"
        await model.send()
        #expect(model.composer.draft == "kept" && model.composer.sendError != nil)
    }

    @Test("reactions, edit and delete drive the timeline through the coordinator; edit mode round-trips the text")
    func interactions() async throws {
        let port = FakeTimelinePort()
        let room = try RoomID("!r:x.org")
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        func rows() -> [TimelineRow] { if case .live(let rows, _, _, _) = model.content { rows } else { [] } }
        for _ in 0..<500_000 { if case .live = model.content { break }; await Task.yield() }

        model.composer.draft = "my message"
        await model.send()
        for _ in 0..<500_000 where rows().first?.eventID == nil { await Task.yield() }
        let sent = try #require(rows().first)
        #expect(sent.isOwn && sent.eventID != nil)

        await model.toggleReaction(on: sent, key: "👍")
        for _ in 0..<500_000 where rows().first?.reactions.isEmpty != false { await Task.yield() }
        #expect(rows().first?.reactions == [.init(key: "👍", count: 1, reactedByMe: true)])

        model.composer.beginEdit(rows()[0])
        #expect(model.composer.editing != nil && model.composer.draft == "my message")
        model.composer.draft = "changed"
        await model.send()
        #expect(model.composer.editing == nil && model.composer.draft.isEmpty)
        for _ in 0..<500_000 where rows().first?.isEdited != true { await Task.yield() }
        #expect(rows().first?.text == "changed" && rows().first?.isEdited == true)

        await model.delete(rows()[0])
        for _ in 0..<500_000 where rows().first?.text != "Message deleted" { await Task.yield() }
        #expect(rows().first?.text == "Message deleted")
    }

    @Test("a reply quotes the original, and cancelling or editing drops the reply target")
    func replies() async throws {
        let port = FakeTimelinePort()
        let room = try RoomID("!r:x.org")
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        func rows() -> [TimelineRow] { if case .live(let rows, _, _, _) = model.content { rows } else { [] } }
        for _ in 0..<500_000 { if case .live = model.content { break }; await Task.yield() }

        model.composer.draft = "original"
        await model.send()
        for _ in 0..<500_000 where rows().first?.eventID == nil { await Task.yield() }
        let original = try #require(rows().first)

        model.composer.beginReply(original)
        model.composer.cancelReply()
        #expect(model.composer.replyingTo == nil)
        model.composer.beginReply(original)
        model.composer.draft = "answer"
        await model.send()
        #expect(model.composer.replyingTo == nil && model.composer.draft.isEmpty)
        for _ in 0..<500_000 where rows().count < 2 || rows()[1].eventID == nil { await Task.yield() }
        #expect(rows()[1].text == "answer" && rows()[1].reply?.snippet == "original")

        let replyTarget = try #require(rows().first)
        model.composer.draft = "unsent draft"
        model.composer.beginEdit(replyTarget)
        #expect(model.composer.editing != nil)
        model.composer.beginReply(replyTarget)
        #expect(model.composer.editing == nil && model.composer.draft == "unsent draft" && model.composer.replyingTo?.id == replyTarget.id)
        model.composer.cancelReply()
        model.composer.draft = ""

        // An unconfirmed row can't be replied to.
        model.composer.beginReply(TimelineRow(id: "x", style: .ownMessage, sender: nil, text: "pending"))
        #expect(model.composer.replyingTo == nil)
    }

    @Test("a text message with an HTML body gets styled text; a plain one doesn't; edits mark isEdited without appending text")
    func styledText() throws {
        let model = try model()
        func message(html: String?, edited: Bool) -> TimelineItem {
            TimelineItem(id: TimelineItemID("id"), content: .event(TimelineEvent(
                eventID: nil, sender: nil, senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0), isOwn: false,
                kind: .text("**b**", isEdited: edited), formattedBody: html)))
        }
        #expect(model.row(message(html: nil, edited: false)).styled == nil)
        let row = model.row(message(html: "<strong>b</strong>", edited: true))
        #expect(row.styled.map { String($0.characters) } == "b")
        #expect(row.isEdited)
    }

    @Test("the emoji picker reacts to its target, closes, and is unavailable for unconfirmed rows")
    func picker() async throws {
        let port = FakeTimelinePort()
        let room = try RoomID("!r:x.org")
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        func rows() -> [TimelineRow] { if case .live(let rows, _, _, _) = model.content { rows } else { [] } }
        for _ in 0..<500_000 { if case .live = model.content { break }; await Task.yield() }
        model.composer.draft = "pick"
        await model.send()
        for _ in 0..<500_000 where rows().first?.eventID == nil { await Task.yield() }

        model.composer.beginReactionPicker(TimelineRow(id: "x", style: .message, sender: nil, text: "pending"))
        #expect(model.composer.reactionTarget == nil)
        model.composer.beginReactionPicker(try #require(rows().first))
        #expect(model.composer.reactionTarget != nil)
        await model.pickReaction("🎉")
        #expect(model.composer.reactionTarget == nil)
        for _ in 0..<500_000 where rows().first?.reactions.isEmpty != false { await Task.yield() }
        #expect(rows().first?.reactions == [.init(key: "🎉", count: 1, reactedByMe: true)])
        #expect(Set(TimelineViewModel.pickerEmoji).count == TimelineViewModel.pickerEmoji.count)
        #expect(TimelineViewModel.quickReactions.allSatisfy(TimelineViewModel.pickerEmoji.contains))
    }


    @Test("Identity notices name the contact and say what to do; a verified contact is serious (M18-1)")
    func identityNotices() throws {
        let bob = try UserID("@bob:x.org")
        let carol = try UserID("@carol:x.org")
        #expect(TimelineViewModel.identityNotices([], items: []).isEmpty)
        let notices = TimelineViewModel.identityNotices(
            [IdentityAlert(user: bob, kind: .changed), IdentityAlert(user: carol, kind: .verifiedBefore)], items: [])
        #expect(notices.count == 2)
        #expect(notices[0].text.hasPrefix("@bob:x.org's security identity changed"))
        #expect(!notices[0].isSerious && notices[0].actionTitle == "Accept")
        #expect(notices[1].text.hasPrefix("@carol:x.org was verified"))
        #expect(notices[1].isSerious)
    }

    @Test("typing text uses known names, falls back to the user ID, and collapses for many people")
    func typingText() throws {
        let alice = try UserID("@alice:x.org")
        let bob = try UserID("@bob:x.org")
        let carol = try UserID("@carol:x.org")
        let items = [event(.text("hi", isEdited: false))]  // sender @alice:x.org named "Alice"
        #expect(TimelineViewModel.typingText([], items: items) == nil)
        #expect(TimelineViewModel.typingText([alice], items: items) == "Alice is typing…")
        #expect(TimelineViewModel.typingText([alice, bob], items: items) == "Alice and @bob:x.org are typing…")
        #expect(TimelineViewModel.typingText([alice, bob, carol], items: items) == "Several people are typing…")
    }

    @Test("someone else's message can't be edited or deleted from the UI")
    func foreign() throws {
        let model = try model()
        let row = model.row(event(.text("theirs", isEdited: false)))
        model.composer.beginEdit(row)
        #expect(model.composer.editing == nil)
    }

    @Test("the newest visible confirmed event is reported as read once the app is active; nothing while inactive")
    func readReceipts() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeReadMarkerPort()
        let receipts = ReadReceiptCoordinator(port: port)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), receipts: receipts, room: room,
            dwell: .zero, sleep: { _ in }, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        func item(_ n: Int) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID("i\(n)"), content: .event(TimelineEvent(
                eventID: try EventID("$e\(n)"), sender: nil, senderName: "Bob", timestamp: Date(timeIntervalSince1970: Double(n)),
                isOwn: false, kind: .text("m\(n)", isEdited: false))))
        }
        let items = [try item(1), try item(2), try item(3)]
        model.apply(.live(.init(items: items, isPaginating: false, reachedStart: true, paginationError: nil)))
        let rows = items.map(model.row)

        model.setActive(false)
        model.rowVisibility(rows[0], isVisible: true)
        model.rowVisibility(rows[1], isVisible: true)
        for _ in 0..<2000 { await Task.yield() }
        #expect(port.receipts.isEmpty)

        model.setActive(true)
        for _ in 0..<200_000 where port.receipts.isEmpty { await Task.yield() }
        #expect(port.receipts.map(\.event.rawValue) == ["$e2"])

        // A row that scrolls out is not reported; a not-yet-confirmed row (no event id) never is.
        model.rowVisibility(rows[1], isVisible: false)
        model.rowVisibility(TimelineRow(id: "echo", style: .ownMessage, sender: nil, text: "x"), isVisible: true)
        for _ in 0..<2000 { await Task.yield() }
        #expect(port.receipts.count == 1)
    }

    @Test("opening the room clears m.marked_unread once the screen is visible, not while inactive")
    func clearsMarkedUnreadOnOpen() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeReadMarkerPort()
        let receipts = ReadReceiptCoordinator(port: port)
        try await receipts.markRoomUnread(room)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), receipts: receipts, room: room,
            dwell: .zero, sleep: { _ in }, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        model.setActive(false)
        await model.start()
        for _ in 0..<2000 { await Task.yield() }
        #expect(port.unreadFlags[room] == true)
        model.setActive(true)
        for _ in 0..<200_000 where port.unreadFlags[room] == true { await Task.yield() }
        #expect(port.unreadFlags[room] == false)
        await model.stop()
    }

    @Test("a confirmed own message becomes the read position; someone else's, or one still sending, doesn't (FR-6)")
    func ownMessageIsRead() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeReadMarkerPort()
        let receipts = ReadReceiptCoordinator(port: port)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), receipts: receipts, room: room,
            dwell: .zero, sleep: { _ in }, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        func item(_ n: Int, own: Bool, id: Bool = true) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID("i\(n)"), content: .event(TimelineEvent(
                eventID: id ? try EventID("$e\(n)") : nil, sender: nil, senderName: "x", timestamp: Date(timeIntervalSince1970: Double(n)),
                isOwn: own, kind: .text("m\(n)", isEdited: false))))
        }
        func live(_ items: [TimelineItem]) { model.apply(.live(.init(items: items, isPaginating: false, reachedStart: true, paginationError: nil))) }
        live([try item(1, own: false), try item(2, own: true, id: false)])
        for _ in 0..<2000 { await Task.yield() }
        #expect(port.receipts.isEmpty)
        live([try item(1, own: false), try item(2, own: true)])
        for _ in 0..<200_000 where port.receipts.isEmpty { await Task.yield() }
        #expect(port.receipts.map(\.event.rawValue) == ["$e2"])
    }

    @Test("only a failed own echo can be retried or deleted from its row")
    func failedRows() async throws {
        let room = try RoomID("!r:x.org")
        func event(_ state: SendState, id: Bool = false, local: String? = "txn") throws -> TimelineEvent {
            TimelineEvent(
                eventID: id ? try EventID("$e") : nil, sender: nil, senderName: nil, timestamp: Date(timeIntervalSince1970: 1), isOwn: true,
                kind: .text("hi", isEdited: false), sendState: state, localID: local)
        }
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        func row(_ e: TimelineEvent) -> TimelineRow { model.row(TimelineItem(id: TimelineItemID("i"), content: .event(e))) }
        #expect(row(try event(.failed(recoverable: false))).failedLocalID == "txn")
        #expect(row(try event(.failed(recoverable: true))).failedLocalID == "txn")
        #expect(row(try event(.sending)).failedLocalID == nil)
        #expect(row(try event(.sent, id: true, local: nil)).failedLocalID == nil)
    }

    @Test("the unsent text is kept per room, restored on return, and survives an edit")
    func drafts() async throws {
        let room = try RoomID("!r:x.org")
        let store = FakeDrafts()
        let drafts = DraftCoordinator(store: store)
        func make() -> TimelineViewModel {
            let port = FakeTimelinePort()
            port.addRoom(room)
            return TimelineViewModel(
                coordinator: TimelineCoordinator(port: port, room: room), room: room, drafts: drafts, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        }
        let first = make()
        first.composer.draft = "not sent yet"
        for _ in 0..<200_000 where store.stored[room] == nil { await Task.yield() }
        #expect(store.stored[room] == "not sent yet")

        let second = make()  // the screen is opened again
        await second.start()
        #expect(second.composer.draft == "not sent yet")
        await second.stop()

        let target = TimelineRow(id: "x", style: .ownMessage, sender: nil, text: "old text", eventID: try EventID("$e"), isOwn: true)
        second.composer.beginEdit(target)
        #expect(second.composer.draft == "old text")
        second.composer.cancelEdit()
        #expect(second.composer.draft == "not sent yet")
        for _ in 0..<2000 { await Task.yield() }
        #expect(store.stored[room] == "not sent yet")  // the edit text never replaced the draft
    }

    @Test("typing @ offers matching members; picking one inserts the name and the send carries the mention")
    func mentions() async throws {
        let room = try RoomID("!r:x.org")
        let alice = RoomMember(user: try UserID("@alice:x.org"), displayName: "Alice")
        let bob = RoomMember(user: try UserID("@bob:x.org"), displayName: nil)
        let port = FakeTimelinePort()
        port.addRoom(room)
        port.setMembers([alice, bob], in: room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        await model.start()
        for _ in 0..<200_000 { if case .live = model.content { break }; await Task.yield() }

        model.composer.draft = "hello a@b"  // not at a word start
        #expect(model.composer.mentionQuery == nil)
        model.composer.draft = "hello @al"
        #expect(model.composer.mentionQuery == "al")
        for _ in 0..<200_000 where model.composer.members.isEmpty { await Task.yield() }
        #expect(model.composer.mentionSuggestions == [alice])
        model.composer.draft = "hello @"
        #expect(model.composer.mentionSuggestions == [alice, bob])

        model.composer.draft = "hello @al"
        model.composer.pickMention(alice)
        #expect(model.composer.draft == "hello @Alice ")
        #expect(model.composer.mentionQuery == nil)
        model.composer.draft += "welcome"
        await model.send()
        #expect(port.sentMentions(in: room) == [[alice.user]])
        #expect(model.composer.draft.isEmpty)
        await model.stop()
    }

    @Test("a picked mention whose text was deleted before sending isn't sent")
    func deletedMention() async throws {
        let room = try RoomID("!r:x.org")
        let alice = RoomMember(user: try UserID("@alice:x.org"), displayName: "Alice")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        await model.start()
        for _ in 0..<200_000 { if case .live = model.content { break }; await Task.yield() }
        model.composer.draft = "@"
        model.composer.pickMention(alice)
        model.composer.draft = "never mind"
        await model.send()
        #expect(port.sentMentions(in: room) == [[]])
        await model.stop()
    }

    @Test("an incoming sticker is an image row without a bubble; one without an image stays a labelled placeholder")
    func stickerRows() throws {
        let room = try RoomID("!r:x.org")
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        func row(_ source: MediaRef?) -> TimelineRow {
            model.row(TimelineItem(id: TimelineItemID("s"), content: .event(TimelineEvent(
                eventID: nil, sender: nil, senderName: "Bob", timestamp: Date(timeIntervalSince1970: 1), isOwn: false, kind: .sticker(body: "wave", source: source)))))
        }
        let withImage = row(MediaRef(token: "t"))
        #expect(withImage.isSticker && withImage.image?.ref == MediaRef(token: "t") && withImage.text == "wave")
        let without = row(nil)
        #expect(!without.isSticker && without.text == "[Sticker] wave")
    }

    @Test("a picked photo is prepared and sent; failures say what went wrong; without a preparer there is no photo button")
    func photos() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), images: StubPreparer(), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        #expect(model.canSendImages)
        await model.start()
        for _ in 0..<200_000 { if case .live = model.content { break }; await Task.yield() }

        await model.sendImage(data: Data("png".utf8), filename: "a.png")
        #expect(port.sentImages(in: room).map(\.filename) == ["a.png"] && model.composer.sendError == nil && !model.composer.isSendingImage)
        await model.sendImage(data: Data("text".utf8), filename: "a.txt")
        #expect(model.composer.sendError == "That file isn't a picture." && port.sentImages(in: room).count == 1)
        port.failNextImage(with: .network(retryable: true), in: room)
        await model.sendImage(data: Data("png".utf8), filename: "b.png")
        #expect(model.composer.sendError == "Can't reach the server. The picture wasn't sent.")
        await model.stop()

        let plain = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        #expect(!plain.canSendImages)
    }

    @Test("a picked photo waits in the composer; the typed text becomes its caption; removing or a failure keeps the right things")
    func photoCaption() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), images: StubPreparer(), locale: Locale(identifier: "en_US"), timeZone: .gmt)
        await model.start()
        for _ in 0..<200_000 { if case .live = model.content { break }; await Task.yield() }

        #expect(!model.composer.canSend)
        await model.attachPhoto(data: Data("png".utf8), filename: "a.png")
        #expect(model.composer.pendingPhoto?.filename == "a.png" && model.composer.canSend)  // a photo alone can be sent
        #expect(port.sentImages(in: room).isEmpty)  // nothing is sent by picking
        model.composer.removePendingPhoto()
        #expect(model.composer.pendingPhoto == nil && !model.composer.canSend)

        await model.attachPhoto(data: Data("png".utf8), filename: "b.png")
        model.composer.draft = "  Sunset at the pier  "
        port.failNextImage(with: .network(retryable: true), in: room)
        await model.send()
        #expect(model.composer.sendError == "Can't reach the server. The picture wasn't sent.")
        #expect(model.composer.pendingPhoto != nil && model.composer.draft == "  Sunset at the pier  ")  // nothing typed or picked is lost
        await model.send()
        #expect(port.sentImages(in: room).map(\.caption) == ["Sunset at the pier"] && model.composer.pendingPhoto == nil && model.composer.draft.isEmpty)

        await model.attachPhoto(data: Data("png".utf8), filename: "c.png")
        await model.send()  // no text: no caption
        #expect(port.sentImages(in: room).last?.caption == nil)
        await model.attachPhoto(data: Data("text".utf8), filename: "a.txt")
        #expect(model.composer.sendError == "That file isn't a picture." && model.composer.pendingPhoto == nil)
        await model.stop()
    }

    private func timed(_ id: String, _ seconds: Double, own: Bool = false, kind: TimelineEventKind = .text("m", isEdited: false)) -> TimelineItem {
        TimelineItem(
            id: TimelineItemID(id),
            content: .event(TimelineEvent(
                eventID: nil, sender: try? UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: seconds),
                isOwn: own, kind: kind)))
    }

    @Test("landing: the first message from someone else after the read position; none when everything is read or the position is unknown")
    func firstUnread() {
        let items = [timed("a", 10), timed("b", 20, own: true), timed("c", 30), timed("d", 40)]
        let read = Date(timeIntervalSince1970: 20)
        #expect(TimelineNavigationModel.firstUnreadItemID(items, readThrough: read) == "c")
        #expect(TimelineNavigationModel.firstUnreadItemID(items, readThrough: Date(timeIntervalSince1970: 40)) == nil)
        #expect(TimelineNavigationModel.firstUnreadItemID(items, readThrough: nil) == nil)
        // Own messages and state events never count as the unread landing point.
        #expect(TimelineNavigationModel.firstUnreadItemID([timed("x", 50, own: true)], readThrough: read) == nil)
        #expect(TimelineNavigationModel.firstUnreadItemID([timed("y", 50, kind: .redacted)], readThrough: read) == nil)
        // Everything loaded is unread: land on the oldest message loaded.
        #expect(TimelineNavigationModel.firstUnreadItemID(items, readThrough: Date(timeIntervalSince1970: 0)) == "a")
    }

    @Test("with everything read, or no known position, the timeline lands on the newest row at the bottom")
    func landsAtBottom() {
        for readThrough in [Date(timeIntervalSince1970: 100), nil] {
            let vm = TimelineViewModel(
                coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try! RoomID("!r:x.org")),
                locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            vm.navigation.readThroughAtOpen = readThrough
            vm.apply(.live(TimelineCoordinator.Snapshot(items: [timed("a", 10), timed("c", 30)], isPaginating: false, reachedStart: true, paginationError: nil)))
            #expect(vm.navigation.landingRow == "c")
        }
    }

    @Test("the timeline lands once, on the newest row even with unread messages, and not again on later updates")
    func landsOnce() throws {
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        vm.navigation.readThroughAtOpen = Date(timeIntervalSince1970: 20)
        func snapshot(_ items: [TimelineItem]) -> TimelineCoordinator.Status {
            .live(TimelineCoordinator.Snapshot(items: items, isPaginating: false, reachedStart: true, paginationError: nil))
        }
        vm.apply(snapshot([]))
        #expect(vm.navigation.landingRow == nil)  // nothing loaded yet: wait for the first items
        vm.apply(snapshot([timed("a", 10), timed("c", 30)]))
        #expect(vm.navigation.landingRow == "c")
        #expect(vm.navigation.unreadMarkerID == "c")
        vm.navigation.landingShown()
        vm.apply(snapshot([timed("a", 10), timed("c", 30), timed("d", 40)]))
        #expect(vm.navigation.landingRow == nil)
    }

    @Test("the \"New messages\" line shows in a chat opened normally, not in one a notification opened at its message")
    func newMessagesLine() async throws {
        let marker = TimelineItem(id: TimelineItemID("marker"), content: .virtual(.readMarker))
        for fromNotification in [false, true] {
            let vm = TimelineViewModel(
                coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
                locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            if fromNotification { await vm.navigation.goTo(try EventID("$c"), isNew: true) }
            vm.apply(.live(TimelineCoordinator.Snapshot(
                items: [timed("a", 10), marker, timed("c", 30)], isPaginating: false, reachedStart: true, paginationError: nil)))
            guard case .live(let rows, _, _, _) = vm.content else { Issue.record("not live"); return }
            #expect(rows.contains { $0.style == .marker } == !fromNotification)
        }
    }

    @Test("a message arriving while the newest one is in view brings no \"New messages\" line; scrolled up, it does")
    func newMessagesLineInOpenChat() throws {
        let marker = TimelineItem(id: TimelineItemID("marker"), content: .virtual(.readMarker))
        for atBottom in [true, false] {
            let vm = TimelineViewModel(
                coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
                locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            func showsLine(_ items: [TimelineItem]) -> Bool {
                vm.apply(.live(TimelineCoordinator.Snapshot(items: items, isPaginating: false, reachedStart: true, paginationError: nil)))
                guard case .live(let rows, _, _, _) = vm.content else { return false }
                return rows.contains { $0.style == .marker }
            }
            #expect(!showsLine([timed("a", 10)]))
            vm.navigation.landingShown()
            vm.navigation.setAtBottom(atBottom)
            #expect(showsLine([timed("a", 10), marker, timed("c", 30)]) == !atBottom)
        }
    }

    @Test("the first unread message stays marked for the whole visit, and nothing is marked when all is read or the position is unknown (FR-4)")
    func unreadMarker() throws {
        func make(_ readThrough: Date?) throws -> TimelineViewModel {
            let vm = TimelineViewModel(
                coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
                locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            vm.navigation.readThroughAtOpen = readThrough
            return vm
        }
        func snapshot(_ items: [TimelineItem]) -> TimelineCoordinator.Status {
            .live(TimelineCoordinator.Snapshot(items: items, isPaginating: false, reachedStart: true, paginationError: nil))
        }
        let vm = try make(Date(timeIntervalSince1970: 20))
        #expect(vm.navigation.unreadMarkerID == nil)
        vm.apply(snapshot([timed("a", 10), timed("c", 30), timed("d", 40)]))
        #expect(vm.navigation.unreadMarkerID == "c")
        vm.navigation.landingShown()
        vm.apply(snapshot([timed("a", 10), timed("c", 30), timed("d", 40), timed("e", 50)]))
        #expect(vm.navigation.unreadMarkerID == "c")  // later messages don't move it
        for readThrough in [Date(timeIntervalSince1970: 100), nil] {
            let other = try make(readThrough)
            other.apply(snapshot([timed("a", 10), timed("c", 30)]))
            #expect(other.navigation.unreadMarkerID == nil)
        }
    }

    @Test("file, audio and video attachments become tiles with what is known about them; a sender's file name can't leave the temp folder")
    func fileTiles() async throws {
        let vm = try model()
        let pdf = vm.row(event(.media(MediaAttachment(kind: .file, body: "plan.pdf", source: MediaRef(token: "f"), mimeType: "application/pdf", size: 1_200_000))))
        #expect(pdf.file?.name == "plan.pdf" && pdf.file?.detail.hasPrefix("PDF · ") == true && pdf.file?.detail.contains("MB") == true)
        #expect(!pdf.showsText && pdf.text == "[File] plan.pdf")
        let voice = vm.row(event(.media(MediaAttachment(
            kind: .audio, body: "Voice message", source: MediaRef(token: "a"), mimeType: "audio/ogg",
            duration: 42.4, isVoice: true, waveform: [0.1, 0.8, 0.3]))))
        #expect(voice.file == nil)
        #expect(voice.audio?.duration == 42.4)
        #expect(voice.audio?.isVoice == true)
        #expect(voice.audio?.waveform == [0.1, 0.8, 0.3])
        #expect(!voice.showsText && !voice.canEdit && voice.text == "[Voice message]")
        let video = vm.row(event(.media(MediaAttachment(kind: .video, body: "clip.mp4", source: MediaRef(token: "v"), size: 3_000_000, duration: 75))))
        #expect(video.file == nil && video.video?.duration == 75 && video.video?.caption == nil && !video.showsText)
        let noSource = vm.row(event(.media(MediaAttachment(kind: .file, body: "gone.bin", source: nil))))
        #expect(noSource.file == nil && noSource.text == "[File] gone.bin" && noSource.showsText)
        #expect(vm.row(event(.media(MediaAttachment(kind: .file, body: "README", source: MediaRef(token: "r"), mimeType: "text/plain")))).file?.detail == "PLAIN")
        // A video's own still picture rides along with its portrait/landscape aspect ratio; files ignore one.
        let still = vm.row(event(.media(MediaAttachment(kind: .video, body: "clip.mp4", source: MediaRef(token: "v"), width: 320, height: 240, thumbnail: MediaRef(token: "t"), caption: "Sunny day"))))
        #expect(still.video?.thumbnail?.ref == MediaRef(token: "t") && still.video?.aspectRatio == 320.0 / 240.0 && still.video?.caption == "Sunny day")
        #expect(video.video?.thumbnail == nil)
        #expect(vm.row(event(.media(MediaAttachment(kind: .file, body: "a.bin", source: MediaRef(token: "x"), thumbnail: MediaRef(token: "t"))))).file?.thumbnail == nil)
    }

    @Test("consecutive messages from one person within five minutes form a group; another sender, a gap or own messages break it")
    func groupedRuns() throws {
        let model = try model()
        func item(_ id: String, _ who: String, at seconds: Double, own: Bool = false) throws -> TimelineItem {
            TimelineItem(
                id: TimelineItemID(id),
                content: .event(TimelineEvent(
                    eventID: nil, sender: try UserID(who), senderName: nil, timestamp: Date(timeIntervalSince1970: seconds),
                    isOwn: own, kind: .text(id, isEdited: false))))
        }
        let items = [
            try item("a1", "@a:x.org", at: 0), try item("a2", "@a:x.org", at: 60), try item("b1", "@b:x.org", at: 90),
            try item("b2", "@b:x.org", at: 90 + 600), try item("b3", "@b:x.org", at: 700), try item("me", "@me:x.org", at: 710, own: true),
            try item("me2", "@me:x.org", at: 720, own: true),
        ]
        let rows = TimelineRowOracle.groupingRuns(items.map(model.row), items: items)
        #expect(rows.map(\.continuesRun) == [false, true, false, false, true, false, true])
        #expect(rows.map(\.endsRun) == [false, true, true, false, true, false, true])
        #expect(rows.first?.time?.hasPrefix("12:00") == true)  // "12:00 AM" with the locale's narrow space
    }

    @Test("an Interactive Message update has no row, and messages around it still form one group (ADR-0028)")
    func interactiveUpdatesAreHidden() throws {
        let model = try model()
        let update = InteractiveEnvelope(role: .update, kind: .list, version: 1, op: "item.check", opID: "o1",
                                         data: Data(#"{"item":"k3f9q2","checked":true}"#.utf8), relatesTo: try EventID("$root"))
        func item(_ id: String, at seconds: Double, interactive: InteractiveEnvelope? = nil) throws -> TimelineItem {
            TimelineItem(
                id: TimelineItemID(id),
                content: .event(TimelineEvent(
                    eventID: try EventID("$" + id), sender: try UserID("@a:x.org"), senderName: nil,
                    timestamp: Date(timeIntervalSince1970: seconds), isOwn: false,
                    kind: interactive == nil ? .text(id, isEdited: false) : .unsupported, interactive: interactive)))
        }
        let rows = model.buildRows([try item("a1", at: 0), try item("tick", at: 10, interactive: update), try item("a2", at: 20)])
        #expect(rows.map(\.id) == ["a1", "a2"])
        #expect(rows.count == 2 && rows[1].continuesRun && !rows[0].endsRun)
        #expect(TimelineNavigationModel.firstUnreadItemID([try item("tick", at: 10, interactive: update)], readThrough: .distantPast) == nil)
    }

    @Test("an own update still sending has only its event type, and already has no row")
    func pendingInteractiveUpdateIsHidden() throws {
        let model = try model()
        let echo = TimelineItem(id: TimelineItemID("tick"), content: .event(TimelineEvent(
            eventID: nil, sender: try UserID("@a:x.org"), senderName: nil, timestamp: Date(timeIntervalSince1970: 0), isOwn: true,
            kind: .unsupported, sendState: .sending, localID: "txn", eventType: InteractiveCodec.updateEventType)))
        #expect(model.buildRows([echo]).isEmpty)
    }

    @Test("Coin's ledger events have no row; the transfer notice is what the chat shows (D190, amended)")
    func coinProtocolEventsAreHidden() throws {
        let model = try model()
        func item(_ id: String, type: String?) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$" + id), sender: try UserID("@a:x.org"), senderName: nil, timestamp: Date(timeIntervalSince1970: 0),
                isOwn: false, kind: type == "m.room.message" ? .text(id, isEdited: false) : .unsupported, eventType: type)))
        }
        let rows = model.buildRows([
            try item("intent", type: CoinEventType.intent.rawValue), try item("settlement", type: CoinEventType.settlement.rawValue),
            try item("marker", type: CoinDiscoveryMarker.eventType), try item("notice", type: "m.room.message"),
            try item("custom", type: "one.mbm.halo.coins.other"), try item("unknown", type: nil),
        ])
        #expect(rows.map(\.id) == ["notice", "custom", "unknown"])
    }

    @Test("a root's row carries its object with the loaded updates applied; unknown kinds and newer versions fall back (FR-IM-6/7)")
    func interactiveRootsCarryTheirState() throws {
        let model = try model()
        let alice = try UserID("@a:x.org")
        func envelope(_ role: InteractiveRole, kind: String, version: Int = 1, op: String? = nil, data: String, root: String? = nil) throws -> InteractiveEnvelope {
            InteractiveEnvelope(role: role, kind: InteractiveKind(rawValue: kind), version: version, op: op, opID: op.map { "o-\($0)" },
                                data: Data(data.utf8), relatesTo: try root.map(EventID.init))
        }
        func item(_ id: String, at seconds: Double, _ interactive: InteractiveEnvelope? = nil) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$" + id), sender: alice, senderName: nil, timestamp: Date(timeIntervalSince1970: seconds), isOwn: false,
                kind: interactive?.role == .update ? .unsupported : .text(id, isEdited: false), interactive: interactive)))
        }
        let list = #"{"title":"Groceries","mode":"checklist","items":[{"id":"k3f9q2","text":"Milk"}]}"#
        let rows = model.buildRows([
            try item("plain", at: 0),
            try item("list", at: 1, try envelope(.root, kind: "organize.list", data: list)),
            try item("tick", at: 2, try envelope(.update, kind: "organize.list", op: "item.check", data: #"{"item":"k3f9q2","checked":true}"#, root: "$list")),
            try item("future", at: 3, try envelope(.root, kind: "play.dice", version: 2, data: "{}")),
            try item("alien", at: 4, try envelope(.root, kind: "com.example.unknown", data: "{}")),
        ])
        #expect(rows.map(\.id) == ["plain", "list", "future", "alien"])
        #expect(rows[0].interactive == nil)
        guard case .list(let state) = rows[1].interactive else { Issue.record("no list state: \(String(describing: rows[1].interactive))"); return }
        #expect(state.title == "Groceries" && state.items.map(\.isChecked) == [true], "the hidden update is applied to its root's row")
        #expect(rows[2].interactive == .fallback(.newerVersion))
        #expect(rows[3].interactive == .fallback(.unknownKind))
        #expect(TimelineViewModel.interactiveState([try item("plain", at: 0)]) == nil, "rooms without interactive messages skip the state")
    }

    @Test("a sticker's full file is loaded for playing; a file over the autoplay limit or a missing one is not")
    func stickerContent() async throws {
        let port = FakeMediaPort()
        let small = MediaRef(token: "small"), big = MediaRef(token: "big")
        port.add(small, data: Data([1, 2, 3]))
        port.add(big, data: Data(count: TimelineMediaModel.stickerAutoplayLimit + 1))
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")), media: MediaLoader(port: port),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        #expect(await vm.mediaState.stickerContent(for: .init(ref: small, aspectRatio: 1)) == Data([1, 2, 3]))
        #expect(await vm.mediaState.stickerContent(for: .init(ref: big, aspectRatio: 1)) == nil)
        #expect(await vm.mediaState.stickerContent(for: .init(ref: MediaRef(token: "gone"), aspectRatio: 1)) == nil)
    }

    @Test("someone else's message carries the sender's picture, your own does not, and the bytes load small")
    func senderAvatars() async throws {
        let port = FakeMediaPort()
        let ref = MediaRef(token: "alice-avatar")
        port.add(ref, data: Data([9, 8]))
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")), media: MediaLoader(port: port),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        func item(own: Bool) throws -> TimelineItem {
            TimelineItem(
                id: TimelineItemID("id"),
                content: .event(TimelineEvent(
                    eventID: nil, sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0),
                    isOwn: own, kind: .text("hi", isEdited: false), senderAvatar: ref)))
        }
        #expect(vm.row(try item(own: false)).avatar == ref)
        #expect(vm.row(try item(own: true)).avatar == nil)
        #expect(await vm.mediaState.avatarData(ref) == Data([9, 8]))
        #expect(await vm.mediaState.avatarData(MediaRef(token: "missing")) == nil)
    }

    @Test("confirmed own and others' messages show Seen / Seen by N from other people's receipts; unsent messages do not (M20-9)")
    func seenLabels() throws {
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        func item(own: Bool, state: SendState = .sent, readers: Int) throws -> TimelineItem {
            let users = try (0..<readers).map { try UserID("@u\($0):x.org") }
            return TimelineItem(
                id: TimelineItemID("id"),
                content: .event(TimelineEvent(
                    eventID: nil, sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0),
                    isOwn: own, kind: .text("hi", isEdited: false), sendState: state, readBy: users)))
        }
        #expect(vm.row(try item(own: true, readers: 0)).seenLabel == nil)
        #expect(vm.row(try item(own: true, readers: 1)).seenLabel == "Seen")
        #expect(vm.row(try item(own: true, readers: 3)).seenLabel == "Seen by 3")
        #expect(vm.row(try item(own: false, readers: 2)).seenLabel == "Seen by 2")
        #expect(vm.row(try item(own: false, readers: 0)).seenLabel == nil)
        #expect(vm.row(try item(own: true, state: .sending, readers: 2)).seenLabel == nil)
    }

    @Test("receipt avatars: up to three readers with the name and picture they showed in this timeline, else their ID's name part; the count covers all")
    func receiptReaders() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org"), bob = try UserID("@bob:x.org"), cy = try UserID("@cy:x.org"), di = try UserID("@di:x.org"), me = try UserID("@me:x.org")
        let avatar = MediaRef(token: "ann-avatar")
        func ev(_ id: String, sender: UserID, name: String?, own: Bool, ts: TimeInterval, readBy: [UserID] = [], pic: MediaRef? = nil) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: sender, senderName: name, timestamp: Date(timeIntervalSince1970: ts), isOwn: own,
                kind: .text(id, isEdited: false), senderAvatar: pic, readBy: readBy)))
        }
        let port = FakeTimelinePort()
        port.addRoom(room, items: [
            try ev("a1", sender: ann, name: "Ann", own: false, ts: 10, pic: avatar),
            try ev("m1", sender: me, name: "Me", own: true, ts: 20, readBy: [ann, bob, cy, di]),
        ])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "m1" { await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content, let mine = rows.first(where: { $0.id == "m1" }) else { Issue.record("no row"); return }
        #expect(mine.seenBy == 4 && mine.seenLabel == "Seen by 4")
        #expect(mine.readers.map(\.name) == ["Ann", "bob", "cy"] && mine.readers.first?.avatar == avatar)
        #expect(mine.allReaders.map(\.name) == ["Ann", "bob", "cy", "di"])
    }

    @Test("edit history lists every version newest first with the current one marked; unedited rows offer none; failures are explained (FR-9)")
    func editHistory() async throws {
        let room = try RoomID("!r:x.org")
        let me = try UserID("@me:x.org")
        let event = try EventID("$m1")
        let item = TimelineItem(id: TimelineItemID("m1"), content: .event(TimelineEvent(
            eventID: event, sender: me, senderName: "Me", timestamp: Date(timeIntervalSince1970: 10), isOwn: true, kind: .text("third", isEdited: true))))
        let plain = TimelineItem(id: TimelineItemID("m2"), content: .event(TimelineEvent(
            eventID: try EventID("$m2"), sender: me, senderName: "Me", timestamp: Date(timeIntervalSince1970: 20), isOwn: true, kind: .text("x", isEdited: false))))
        let port = FakeTimelinePort()
        port.addRoom(room, items: [item, plain])
        port.setEditHistory([
            EditRevision(text: "first", timestamp: Date(timeIntervalSince1970: 100)),
            EditRevision(text: "second", timestamp: Date(timeIntervalSince1970: 200)),
            EditRevision(text: "third", timestamp: nil),
        ], for: event, in: room)
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "m2" { await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content else { Issue.record("not live"); return }
        #expect(rows[0].isEdited && !rows[1].isEdited)
        await vm.showEditHistory(rows[1])
        #expect(vm.editHistory == nil)  // not edited: nothing opens
        await vm.showEditHistory(rows[0])
        guard case .loaded(let versions)? = vm.editHistory else { Issue.record("not loaded: \(String(describing: vm.editHistory))"); return }
        #expect(versions.map(\.text) == ["third", "second", "first"] && versions.map(\.isCurrent) == [true, false, false])
        #expect(versions[0].time == nil && versions[2].time?.contains("1970") == true)
        vm.closeEditHistory()
        #expect(vm.editHistory == nil)
        // An event the port knows no history for.
        await vm.showEditHistory(TimelineRow(id: "z", style: .ownMessage, sender: nil, text: "t (edited)", eventID: try EventID("$unknown"), isOwn: true).editedForTest())
        guard case .failed? = vm.editHistory else { Issue.record("expected failure"); return }
    }

    @Test("a shared location shows its description with a Maps link; bad geo URIs give no link and never crash")
    func locations() throws {
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        func item(_ body: String, _ geo: String) throws -> TimelineItem {
            TimelineItem(
                id: TimelineItemID("id"),
                content: .event(TimelineEvent(
                    eventID: nil, sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0),
                    isOwn: false, kind: .location(body: body, geoURI: geo))))
        }
        let row = vm.row(try item("Cafe", "geo:52.5,13.4;u=10"))
        #expect(row.text == "📍 Cafe" && row.styled?.runs.first?.link?.host == "maps.apple.com")
        #expect(vm.row(try item("", "geo:1,2")).text == "📍 Shared location")
        for bad in ["geo:", "geo:;", "geo:abc", "geo:91,0", "http://x", ""] {
            #expect(TimelineViewModel.mapsURL(geoURI: bad) == nil)
        }
    }

    @Test("a poll is mapped to interactive PollDetails with summary text and ended state")
    func polls() throws {
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        func row(ended: Bool) throws -> TimelineRow {
            vm.row(TimelineItem(
                id: TimelineItemID("id"),
                content: .event(TimelineEvent(
                    eventID: try EventID("$p1"), sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0), isOwn: false,
                    kind: .poll(PollDetails(
                        question: "Lunch?",
                        options: [
                            PollOption(id: "a", text: "Pizza", votes: 2, selectedByMe: true),
                            PollOption(id: "b", text: "Soup", votes: 1, selectedByMe: false)
                        ],
                        visibility: .disclosed,
                        maxSelections: 1,
                        totalVoters: 3,
                        ended: ended))))))
        }
        let openRow = try row(ended: false)
        #expect(openRow.poll?.question == "Lunch?")
        #expect(openRow.poll?.options.count == 2)
        #expect(openRow.poll?.ended == false)
        #expect(openRow.text == "📊 Lunch?\n• Pizza — 2 votes\n• Soup — 1 vote")
        #expect(!openRow.showsText)
        #expect(!openRow.canEdit)
        let endedRow = try row(ended: true)
        #expect(endedRow.poll?.ended == true)
        #expect(endedRow.text.hasSuffix("Poll ended"))
    }

    @Test("a call event is a quiet state line saying Halo can't join (D43)")
    func callEvents() throws {
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        let row = vm.row(TimelineItem(
            id: TimelineItemID("id"),
            content: .event(TimelineEvent(
                eventID: nil, sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0), isOwn: false, kind: .call))))
        #expect(row.style == .state && row.text == "Alice started a call — Halo can't join calls")
    }

    @Test("tapping a reply's quote scrolls to the original when it is loaded, and does nothing when it is not (FR-8)")
    func replyJump() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org")
        func msg(_ id: String, replyTo: String? = nil, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: ann, senderName: "Ann", timestamp: Date(timeIntervalSince1970: ts), isOwn: false,
                kind: .text(id, isEdited: false),
                replyTo: try replyTo.map { ReplyPreview(eventID: try EventID($0), senderName: "Ann", snippet: "x") })))
        }
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try msg("m1", ts: 10), try msg("m2", replyTo: "$m1", ts: 20), try msg("m3", replyTo: "$gone", ts: 30)])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "m3" { await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content else { Issue.record("not live"); return }
        #expect(await vm.navigation.jumpToReplyOriginal(from: rows[1]) && vm.navigation.jumpRequest == "m1" && vm.navigation.highlightedRowID == "m1")
        vm.navigation.clearHighlight()
        #expect(vm.navigation.highlightedRowID == nil)
        vm.navigation.jumpHandled()
        #expect(vm.navigation.jumpRequest == nil)
        #expect(await !vm.navigation.jumpToReplyOriginal(from: rows[2]) && vm.navigation.jumpRequest == nil)
        #expect(await !vm.navigation.jumpToReplyOriginal(from: rows[0]))
    }

    @Test("opening at a specific event jumps to it once the landing is shown, loading history if needed, and only once")
    func initialEventJump() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org")
        func msg(_ id: String, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: ann, senderName: "Ann", timestamp: Date(timeIntervalSince1970: ts), isOwn: false, kind: .text(id, isEdited: false))))
        }
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try msg("new", ts: 100)], older: [[try msg("old", ts: 10)]])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), room: room)
        vm.navigation.initialEvent = try EventID("$old")
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "new" { await Task.yield() }
        #expect(vm.navigation.jumpRequest == nil && vm.navigation.initialEvent != nil)  // not before the landing is shown
        vm.navigation.landingShown()
        for _ in 0..<500_000 where vm.navigation.jumpRequest == nil { await Task.yield() }
        #expect(vm.navigation.jumpRequest == "old" && vm.navigation.initialEvent == nil)
        vm.navigation.jumpHandled()
        vm.navigation.landingShown()
        await Task.yield()
        #expect(vm.navigation.jumpRequest == nil)
    }

    @Test("a reply to a message older than the loaded page loads older pages until it is found, then jumps (FR-8)")
    func replyJumpLoadsHistory() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org")
        func msg(_ id: String, replyTo: String? = nil, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: ann, senderName: "Ann", timestamp: Date(timeIntervalSince1970: ts), isOwn: false,
                kind: .text(id, isEdited: false),
                replyTo: try replyTo.map { ReplyPreview(eventID: try EventID($0), senderName: "Ann", snippet: "x") })))
        }
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try msg("new", replyTo: "$old", ts: 100)], older: [[try msg("mid", ts: 50)], [try msg("old", ts: 10)]])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "new" { await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content else { Issue.record("not live"); return }
        #expect(await vm.navigation.jumpToReplyOriginal(from: rows[0]))
        #expect(vm.navigation.jumpRequest == "old")
    }

    @Test("a message far back opens the timeline around it: newer ones load, nothing is marked read, sending and the end lead back to the newest (M20-1)", .timeLimit(.minutes(1)))
    func focusedJump() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org")
        func msg(_ id: String, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: ann, senderName: "Ann", timestamp: Date(timeIntervalSince1970: ts), isOwn: false, kind: .text(id, isEdited: false))))
        }
        func shown(_ vm: TimelineViewModel) -> [String] { if case .live(let rows, _, _, _) = vm.content { rows.compactMap(\.eventID?.rawValue) } else { [] } }
        let port = FakeTimelinePort(), receipts = FakeReadMarkerPort()
        port.addRoom(room, items: [try msg("new", ts: 100)], older: [[try msg("mid", ts: 50)]])
        port.addFocus(try EventID("$old"), in: room, items: [try msg("older", ts: 9), try msg("old", ts: 10)], newer: [[try msg("next", ts: 11)]])
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), receipts: ReadReceiptCoordinator(port: receipts), room: room, dwell: .zero, sleep: { _ in })
        vm.navigation.initialEvent = try EventID("$old")
        await vm.start()
        while vm.lastRowID != "new" { await Task.yield() }
        guard case .live(let first, _, _, _) = vm.content else { return }
        vm.rowVisibility(first[0], isVisible: true)  // on screen only until the jump
        vm.navigation.landingShown()
        while vm.navigation.jumpRequest == nil { await Task.yield() }
        #expect(vm.navigation.jumpRequest == "old" && vm.navigation.isFocused && shown(vm) == ["$older", "$old"])
        #expect(port.paginateCalls(in: room) == 0)
        guard case .live(let rows, _, _, _) = vm.content else { return }
        vm.rowVisibility(rows[1], isVisible: true)
        // Newer messages load at the end; at the very end the live timeline comes back by itself.
        vm.navigation.setAtBottom(true)
        for _ in 0..<1_000 { await Task.yield() }
        #expect(shown(vm).count == 2, "not while the list is being placed")
        vm.navigation.jumpHandled()
        vm.navigation.clearHighlight()
        vm.navigation.setAtBottom(true)
        while shown(vm).count < 3 { await Task.yield() }
        #expect(vm.navigation.offersNewest(bottomVisible: true), "the end of an excerpt is not the newest message")
        for _ in 0..<1_000 { await Task.yield() }
        #expect(receipts.receipts.isEmpty)
        vm.navigation.setAtBottom(true)
        while vm.navigation.isFocused { await Task.yield() }
        while shown(vm) != ["$new"] { await Task.yield() }
        #expect(port.openSessions(in: room) == 1, "the focused timeline is closed, the live one is the same")
        // Sending from an older place goes to the newest messages.
        #expect(await vm.navigation.jump(toEvent: try EventID("$old")))
        vm.composer.draft = "hello"
        await vm.send()
        while vm.navigation.isFocused { await Task.yield() }
        // A message that is gone is said, and what is shown stays.
        port.setFocusError(.notFound, in: room)
        #expect(await !vm.navigation.jump(toEvent: try EventID("$gone")))
        #expect(vm.navigation.jumpError != nil && !vm.navigation.isFocused)
        vm.navigation.dismissJumpError()
        // Without the server: what the device holds is searched.
        port.setFocusError(.network(retryable: true), in: room)
        #expect(await vm.navigation.jump(toEvent: try EventID("$mid")))
        #expect(vm.navigation.jumpRequest == "mid" && vm.navigation.jumpError == nil)
        #expect(await !vm.navigation.jump(toEvent: try EventID("$gone")) && vm.navigation.jumpError != nil)
    }

    @Test("a notification's message that hadn't synced yet is the newest: the live timeline comes back once the highlight fades, and it counts as read", .timeLimit(.minutes(1)))
    func focusedJumpToNewestReturnsToLive() async throws {
        let room = try RoomID("!r:x.org")
        let ann = try UserID("@ann:x.org")
        func msg(_ id: String, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: ann, senderName: "Ann", timestamp: Date(timeIntervalSince1970: ts), isOwn: false, kind: .text(id, isEdited: false))))
        }
        let port = FakeTimelinePort(), receipts = FakeReadMarkerPort()
        port.addRoom(room, items: [try msg("cached", ts: 50)])
        port.addFocus(try EventID("$pushed"), in: room, items: [try msg("cached", ts: 50), try msg("pushed", ts: 100)])
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), receipts: ReadReceiptCoordinator(port: receipts), room: room, dwell: .zero, sleep: { _ in })
        vm.navigation.initialEvent = try EventID("$pushed")
        await vm.start()
        while vm.lastRowID != "cached" { await Task.yield() }
        vm.navigation.landingShown()
        while vm.navigation.jumpRequest == nil { await Task.yield() }
        #expect(vm.navigation.isFocused && vm.lastRowID == "pushed")
        #expect(!vm.navigation.offersNewest(bottomVisible: false), "not while the list is being placed")
        try port.emit(.append([try msg("pushed", ts: 100)]), in: room)  // sync catches up
        // The list reports its end only once, while the message is still highlighted.
        vm.navigation.jumpHandled()
        vm.navigation.setAtBottom(true)
        #expect(!vm.navigation.offersNewest(bottomVisible: true), "already at the newest message")
        vm.navigation.clearHighlight()
        #expect(vm.navigation.isFocused && !vm.navigation.offersNewest(bottomVisible: true), "nor before the live timeline is back")
        #expect(vm.navigation.offersNewest(bottomVisible: false), "scrolled up")
        while vm.navigation.isFocused { await Task.yield() }
        while vm.lastRowID != "pushed" { await Task.yield() }
        #expect(vm.navigation.isAtBottom && vm.navigation.newSinceDetached == 0)
        guard case .live(let rows, _, _, _) = vm.content, let last = rows.last else { Issue.record("not live"); return }
        vm.rowVisibility(last, isVisible: true)
        while receipts.receipts.isEmpty { await Task.yield() }
        #expect(port.openSessions(in: room) == 1)
    }

    @Test("opening a file downloads it into a temporary folder, shows it, and deleting it again on close; big files are refused")
    func openingFiles() async throws {
        let port = FakeMediaPort()
        let ref = MediaRef(token: "doc")
        port.add(ref, data: Data("hello".utf8))
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")), media: MediaLoader(port: port),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        func row(_ name: String, size: Int? = nil) -> TimelineRow {
            vm.row(event(.media(MediaAttachment(kind: .file, body: name, source: ref, size: size))))
        }
        await vm.mediaState.openFile(row("../../evil.txt"))
        let url = try #require(vm.mediaState.openedFile?.url)
        #expect(url.lastPathComponent == "evil.txt" && url.path.contains("halo-open-"))
        #expect(try Data(contentsOf: url) == Data("hello".utf8))
        vm.mediaState.closeFile()
        #expect(vm.mediaState.openedFile == nil && !FileManager.default.fileExists(atPath: url.path))
        await vm.mediaState.openFile(row("big.bin", size: TimelineMediaModel.openSizeLimit + 1))
        #expect(vm.mediaState.openedFile == nil && vm.mediaState.openFileError?.contains("too large") == true)
    }

    @Test("a picked file is sent as it is; too large or empty files and a failing send give honest messages")
    func sendingFiles() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), room: room,
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        await vm.start()
        for _ in 0..<200_000 { if case .live = vm.content { break }; await Task.yield() }
        await vm.sendFile(data: Data("hello".utf8), filename: "plan.pdf", mimeType: "application/pdf")
        #expect(port.sentFiles(in: room) == [OutgoingFile(data: Data("hello".utf8), filename: "plan.pdf", mimeType: "application/pdf")])
        #expect(vm.composer.sendError == nil && !vm.composer.isSendingFile)
        await vm.sendFile(data: Data(), filename: "empty.txt", mimeType: "text/plain")
        #expect(vm.composer.sendError == "That file is empty.")
        await vm.sendFile(data: Data("x".utf8), filename: "a/b.txt", mimeType: "text/plain")
        #expect(vm.composer.sendError == "That file can't be sent.")
        port.failNextFile(in: room, with: .network(retryable: true))
        await vm.sendFile(data: Data("x".utf8), filename: "n.txt", mimeType: "text/plain")
        #expect(vm.composer.sendError == "Can't reach the server. The file wasn't sent.")
        #expect(port.sentFiles(in: room).count == 1)
        #expect(OutgoingFile(data: Data(), filename: "a", mimeType: "audio/mp4").kind == .audio)
        #expect(OutgoingFile(data: Data(), filename: "a", mimeType: "video/mp4").kind == .video)
        #expect(OutgoingFile(data: Data(), filename: "a", mimeType: "application/zip").kind == .file)
    }
}

private struct StubPreparer: ImagePreparing {
    func prepare(data: Data, filename: String) throws(HaloError) -> OutgoingImage {
        guard data == Data("png".utf8) else { throw .invalidInput("NOT_AN_IMAGE") }
        return OutgoingImage(data: data, filename: filename, mimeType: "image/png", width: 2, height: 1)
    }

    @Test("an image whose body is only its file name shows no text bubble; a caption, a sticker and plain text behave as before")
    func captionVisibility() {
        let image = TimelineRow.Image(ref: MediaRef(token: "t"), aspectRatio: 1)
        func row(_ text: String, image: TimelineRow.Image? = image, sticker: Bool = false) -> TimelineRow {
            TimelineRow(id: "x", style: .ownMessage, sender: nil, text: text, image: image, isSticker: sticker)
        }
        #expect(!row("photo.jpg").showsText && !row("IMG_0042.HEIC").showsText && !row("blue.png").showsText)
        #expect(row("Look at these flowers").showsText && row("see you at 5.30 pm").showsText && row("v1.2").showsText)
        #expect(!row("Waving", sticker: true).showsText)
        #expect(row("photo.jpg", image: nil).showsText)  // plain text that merely looks like a file name stays
    }
}

@MainActor
@Suite("Media preview policy")
struct MediaPreviewPolicyTests {
    private func make(allowed: Bool?) throws -> TimelineViewModel {
        TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            previewsAllowed: allowed.map { value in { @Sendable in value } },
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    }
    private let image = TimelineRow.Image(ref: MediaRef(token: "m1"), aspectRatio: nil)

    @Test("photos are shown unless the setting hides them; a tap shows one photo and only that one (FR-7)")
    func hidesUntilTapped() async throws {
        let off = try make(allowed: false)
        await off.start()
        #expect(off.mediaState.previewsHidden && !off.mediaState.showsPreview(of: image))
        off.mediaState.revealPreview(of: image)
        #expect(off.mediaState.showsPreview(of: image))
        #expect(!off.mediaState.showsPreview(of: .init(ref: MediaRef(token: "m2"), aspectRatio: nil)))
        for allowed in [true, nil] as [Bool?] {
            let on = try make(allowed: allowed)
            await on.start()
            #expect(!on.mediaState.previewsHidden && on.mediaState.showsPreview(of: image))
        }
    }

    @Test("notice and emote rows keep event ID, reactions, ownership; files and stickers can't be edited")
    func noticeEmoteAndEditGuard() throws {
        let room = try RoomID("!r:x.org")
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let reaction = ReactionSummary(key: "👍", count: 1, reactedByMe: true)

        let n1 = try EventID("$n1"), e1 = try EventID("$e1"), f1 = try EventID("$f1"), t1 = try EventID("$t1")
        let noticeEvent = TimelineItem(id: TimelineItemID("n1"), content: .event(TimelineEvent(
            eventID: n1, sender: try UserID("@bot:x.org"), senderName: "Bot",
            timestamp: Date(timeIntervalSince1970: 10), isOwn: false,
            kind: .notice("Added Task #4", isEdited: false), reactions: [reaction],
            formattedBody: "Added Task <b>#4</b> for Ann: <i>\"Buy tea\"</i>")))
        let notice = vm.row(noticeEvent)
        #expect(notice.style == .notice)
        #expect(notice.eventID == n1)
        #expect(notice.reactions == [.init(key: "👍", count: 1, reactedByMe: true)])
        #expect(notice.styled != nil && !notice.canEdit)

        let emoteEvent = TimelineItem(id: TimelineItemID("e1"), content: .event(TimelineEvent(
            eventID: e1, sender: try UserID("@me:x.org"), senderName: "Me",
            timestamp: Date(timeIntervalSince1970: 20), isOwn: true,
            kind: .emote("waves", isEdited: true), reactions: [reaction])))
        let emote = vm.row(emoteEvent)
        #expect(emote.style == .emote && emote.isOwn && emote.eventID == e1)
        #expect(emote.text == "Me waves" && emote.isEdited && emote.reactions.count == 1 && !emote.canEdit)

        let ownFile = vm.row(TimelineItem(id: TimelineItemID("f1"), content: .event(TimelineEvent(
            eventID: f1, sender: try UserID("@me:x.org"), senderName: "Me",
            timestamp: Date(timeIntervalSince1970: 30), isOwn: true,
            kind: .media(MediaAttachment(kind: .file, body: "notes.pdf", source: MediaRef(token: "m1")))))))
        #expect(!ownFile.canEdit)
        vm.composer.beginEdit(ownFile)
        #expect(vm.composer.editing == nil)

        let ownText = vm.row(TimelineItem(id: TimelineItemID("t1"), content: .event(TimelineEvent(
            eventID: t1, sender: try UserID("@me:x.org"), senderName: "Me",
            timestamp: Date(timeIntervalSince1970: 40), isOwn: true,
            kind: .text("literal (edited) inside", isEdited: true)))))
        #expect(ownText.canEdit)
        vm.composer.beginEdit(ownText)
        #expect(vm.composer.editing == t1 && vm.composer.draft == "literal (edited) inside")

        vm.composer.reportFileTooLarge()
        #expect(vm.composer.sendError != nil)
        vm.composer.dismissSendError()
        #expect(vm.composer.sendError == nil)
    }

    @Test("disabling typing notices suppresses outgoing typing events while still clearing an active one (SETTINGS §3)")
    func typingNoticesSetting() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        vm.sendsTypingNotices = { false }
        await vm.start()
        for _ in 0..<200_000 { if case .live = vm.content { break }; await Task.yield() }

        vm.composer.draft = "hello"
        for _ in 0..<100 { await Task.yield() }
        #expect(port.typingCalls(in: room).isEmpty)

        vm.sendsTypingNotices = { true }
        vm.composer.draft = "hello!"
        for _ in 0..<200_000 where port.typingCalls(in: room) != [true] { await Task.yield() }
        #expect(port.typingCalls(in: room) == [true])

        // Disabling mid-draft still sends `false` when the draft clears so others aren't left seeing "typing…".
        vm.sendsTypingNotices = { false }
        vm.composer.draft = ""
        for _ in 0..<200_000 where port.typingCalls(in: room) != [true, false] { await Task.yield() }
        #expect(port.typingCalls(in: room) == [true, false])

        await vm.stop()
    }

    @Test("retry recovers a failed timeline open and Source.formattedText formats all present fields")
    func retryOpenAndSourceFormat() async throws {
        let room = try RoomID("!missing:x.org")
        let port = FakeTimelinePort()
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 { if case .failed = vm.content { break }; await Task.yield() }
        if case .failed = vm.content {} else { Issue.record("expected failed open") }

        port.addRoom(room)
        await vm.retry()
        for _ in 0..<200_000 { if case .live = vm.content { break }; await Task.yield() }
        if case .live = vm.content {} else { Issue.record("expected live after retry") }
        await vm.stop()

        let full = TimelineRow.Source(sender: "@bot:x.org", eventID: "$e1", body: "hi", formattedBody: "<b>hi</b>")
        #expect(full.formattedText == "Sender: @bot:x.org\n\nEvent: $e1\n\nBody:\nhi\n\nFormatted body (HTML):\n<b>hi</b>")
        let plain = TimelineRow.Source(sender: nil, eventID: nil, body: "just text", formattedBody: nil)
        #expect(plain.formattedText == "Body:\njust text")
    }

    @Test("detached state counts new incoming messages appended at the tail, ignores back-pagination/edits/own sends, and clears at bottom (TIMELINE §6)")
    func detachedNewMessageCount() async throws {
        let room = try RoomID("!r:x.org")
        let other = try UserID("@ann:x.org"), me = try UserID("@me:x.org")
        func msg(_ id: String, isOwn: Bool = false, ts: TimeInterval) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: isOwn ? me : other, senderName: isOwn ? "Me" : "Ann",
                timestamp: Date(timeIntervalSince1970: ts), isOwn: isOwn, kind: .text(id, isEdited: false))))
        }
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try msg("m1", ts: 10), try msg("m2", ts: 20)], older: [[try msg("m0", ts: 5)]])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 { if vm.lastRowID == "m2" { break }; await Task.yield() }
        #expect(vm.navigation.isAtBottom && vm.navigation.newSinceDetached == 0)

        vm.navigation.setAtBottom(false)
        #expect(!vm.navigation.isAtBottom && vm.navigation.newSinceDetached == 0)

        // Back-pagination prepends older items: count stays 0.
        await vm.loadEarlier()
        for _ in 0..<200_000 {
            if case .live(let rows, false, _, _) = vm.content, rows.contains(where: { $0.id == "m0" }) { break }
            await Task.yield()
        }
        #expect(vm.navigation.newSinceDetached == 0)

        try port.emit(.append([try msg("m3", ts: 30), try msg("m4", ts: 40)]), in: room)
        for _ in 0..<200_000 where vm.lastRowID != "m4" { await Task.yield() }
        #expect(vm.navigation.newSinceDetached == 2)

        try port.emit(.append([try msg("m5", isOwn: true, ts: 50)]), in: room)
        for _ in 0..<200_000 where vm.lastRowID != "m5" { await Task.yield() }
        #expect(vm.navigation.newSinceDetached == 2)

        vm.navigation.setAtBottom(true)
        #expect(vm.navigation.isAtBottom && vm.navigation.newSinceDetached == 0)

        try port.emit(.append([try msg("m6", ts: 60)]), in: room)
        for _ in 0..<200_000 where vm.lastRowID != "m6" { await Task.yield() }
        #expect(vm.navigation.newSinceDetached == 0)

        await vm.stop()
    }

    @Test("native emoji support: jumbo rows, :shortcode autocomplete, direct insert, custom keyboard reaction and recents")
    func nativeEmojiSupport() async throws {
        let room = try RoomID("!emoji:x.org")
        let me = try UserID("@me:x.org")
        let jumbo = TimelineItem(id: TimelineItemID("e1"), content: .event(TimelineEvent(
            eventID: try EventID("$e1"), sender: me, senderName: "Me",
            timestamp: Date(timeIntervalSince1970: 10), isOwn: true, kind: .text("🔥🚀", isEdited: false))))
        let normal = TimelineItem(id: TimelineItemID("e2"), content: .event(TimelineEvent(
            eventID: try EventID("$e2"), sender: me, senderName: "Me",
            timestamp: Date(timeIntervalSince1970: 20), isOwn: true, kind: .text("hello 🔥", isEdited: false))))
        let port = FakeTimelinePort()
        port.addRoom(room, items: [jumbo, normal])
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await vm.start()
        for _ in 0..<200_000 where vm.lastRowID != "e2" { await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content else { Issue.record("expected live"); return }
        #expect(rows.first { $0.id == "e1" }?.isJumboEmoji == true)
        #expect(rows.first { $0.id == "e2" }?.isJumboEmoji == false)

        vm.composer.draft = "ship it :rock"
        let rocket = try #require(vm.composer.emojiSuggestions.first { $0.emoji == "🚀" })
        vm.composer.pickEmojiSuggestion(rocket)
        #expect(vm.composer.draft == "ship it 🚀 ")
        #expect(vm.composer.recentEmoji.first == "🚀")

        vm.composer.insertEmoji("🎉")
        #expect(vm.composer.draft == "ship it 🚀 🎉")
        #expect(vm.composer.recentEmoji.first == "🎉")

        let target = try #require(rows.first { $0.id == "e2" })
        vm.composer.beginReactionPicker(target)
        let picked = await vm.pickCustomReaction(from: "🫶")
        #expect(picked && vm.composer.reactionTarget == nil)
        #expect(vm.composer.recentEmoji.first == "🫶")
        let rejected = await vm.pickCustomReaction(from: "not emoji")
        #expect(!rejected)

        // With device preferences, recents are shared by every conversation and saved through the port (audit F-07).
        let prefs = FakePreferencesPort()
        let store = PreferencesStore(port: prefs)
        vm.preferences = store
        let other = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        other.preferences = store
        vm.composer.insertEmoji("🍕")
        #expect(other.composer.recentEmoji == ["🍕"])
        #expect(prefs.load().recentEmoji == ["🍕"])

        await vm.stop()
    }

    @Test("multi-photo attach, individual remove, and sequential send with caption on first photo")
    func multiPhotoAttachAndSend() async throws {
        let room = try RoomID("!photos:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), images: StubPreparer())
        await vm.start()
        for _ in 0..<200_000 { if case .live = vm.content { break }; await Task.yield() }

        let png = Data("png".utf8)
        await vm.attachPhotos([
            (data: png, filename: "one.jpg"),
            (data: png, filename: "two.jpg"),
            (data: png, filename: "three.jpg"),
        ])
        #expect(vm.composer.pendingPhotos.count == 3)
        vm.composer.removePendingPhoto(at: 1)
        #expect(vm.composer.pendingPhotos.map(\.filename) == ["one.jpg", "three.jpg"])

        vm.composer.draft = "Trip photos"
        await vm.send()
        #expect(vm.composer.pendingPhotos.isEmpty)
        #expect(vm.composer.draft.isEmpty)
        let sent = port.sentImages(in: room)
        #expect(sent.count == 2)
        #expect(sent[0].filename == "one.jpg" && sent[0].caption == "Trip photos")
        #expect(sent[1].filename == "three.jpg" && sent[1].caption == nil)

        await vm.stop()
    }

    @Test("viewerPhotos returns non-sticker photos in chronological order, loads full image bytes, and exports (MEDIA_ATTACHMENTS FR-1)")
    func photoViewerItemsAndExport() async throws {
        let room = try RoomID("!photos:x.org")
        let alice = try UserID("@alice:x.org")
        let ref1 = MediaRef(token: "mxc://x.org/p1")
        let ref2 = MediaRef(token: "mxc://x.org/p2")
        let stickerRef = MediaRef(token: "mxc://x.org/s1")

        let port = FakeTimelinePort()
        port.addRoom(room, items: [
            TimelineItem(id: TimelineItemID("p1"), content: .event(TimelineEvent(
                eventID: try EventID("$p1"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 100), isOwn: false,
                kind: .media(MediaAttachment(kind: .image, body: "beach.jpg", source: ref1))))),
            TimelineItem(id: TimelineItemID("s1"), content: .event(TimelineEvent(
                eventID: try EventID("$s1"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 110), isOwn: false,
                kind: .sticker(body: "Wave", source: stickerRef)))),
            TimelineItem(id: TimelineItemID("p2"), content: .event(TimelineEvent(
                eventID: try EventID("$p2"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 120), isOwn: true,
                kind: .media(MediaAttachment(kind: .image, body: "sunset", source: ref2))))),
        ])

        let mediaPort = FakeMediaPort()
        mediaPort.add(ref1, data: Data("beach-bytes".utf8))
        mediaPort.add(ref2, data: Data("sunset-bytes".utf8))
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), media: MediaLoader(port: mediaPort))
        await vm.start()
        for _ in 0..<200_000 { if vm.lastRowID == "p2" { break }; await Task.yield() }

        let photos = vm.viewerPhotos
        #expect(photos.map(\.id) == ["p1", "p2"])
        #expect(photos[0].sender == "Alice" && photos[0].caption == "beach.jpg")
        #expect(photos[1].sender == "You" && photos[1].caption == "sunset")

        let fullFile = try #require(await vm.mediaState.fullImageFile(for: photos[0].image, filename: "beach.jpg"))
        #expect(try Data(contentsOf: fullFile) == Data("beach-bytes".utf8))
        #expect(mediaPort.fileCalls == 1 && mediaPort.contentCalls == 0, "viewer loads full photos via MediaPort.file, not content")
        try? FileManager.default.removeItem(at: fullFile.deletingLastPathComponent())

        let full = await vm.mediaState.fullImageData(for: photos[0].image)
        #expect(full == Data("beach-bytes".utf8))

        let exported = try #require(await vm.mediaState.exportViewerPhoto(photos[1]))
        #expect(exported.lastPathComponent == "sunset.jpg")
        #expect(try Data(contentsOf: exported) == Data("sunset-bytes".utf8))
        #expect(mediaPort.contentCalls == 0, "export streams via MediaPort.file, never content")
        try? FileManager.default.removeItem(at: exported.deletingLastPathComponent())

        await vm.stop()
    }

    @Test("cancelling an in-flight file open clears state and reports no error (AC-MED-3, M19-5)")
    func cancelOpenFile() async throws {
        let room = try RoomID("!cancel-file:x.org")
        let alice = try UserID("@alice:x.org")
        let ref = MediaRef(token: "mxc://x.org/video")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [
            TimelineItem(id: TimelineItemID("v1"), content: .event(TimelineEvent(
                eventID: try EventID("$v1"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 100), isOwn: false,
                kind: .media(MediaAttachment(kind: .video, body: "clip.mp4", source: ref, size: 1024 * 1024))))),
        ])
        let mediaPort = FakeMediaPort()
        mediaPort.add(ref, data: Data("video-bytes".utf8))
        mediaPort.holdNextFile()
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), media: MediaLoader(port: mediaPort))
        await vm.start()
        for _ in 0..<200_000 { if vm.lastRowID == "v1" { break }; await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content, let row = rows.first else {
            Issue.record("expected video row"); return
        }

        let openTask = Task { await vm.mediaState.openFile(row) }
        for _ in 0..<10_000 { if vm.mediaState.openingRow == "v1" { break }; await Task.yield() }
        #expect(vm.mediaState.openingRow == "v1")
        vm.mediaState.cancelOpenFile()
        await openTask.value
        #expect(vm.mediaState.openingRow == nil)
        #expect(vm.mediaState.openedFile == nil)
        #expect(vm.mediaState.openFileError == nil)

        await vm.stop()
    }

    @Test("timeline thumbnails prefer precomputed thumbnailRef and own cached uploads (M19-5)")
    func thumbnailPrefersPrecomputedAndOwnCache() async throws {
        let room = try RoomID("!thumb-cache:x.org")
        let alice = try UserID("@alice:x.org")
        let me = try UserID("@me:x.org")
        let fullRef = MediaRef(token: "mxc://x.org/full")
        let thumbRef = MediaRef(token: "mxc://x.org/thumb")
        let ownRef = MediaRef(token: "mxc://x.org/own")
        let otherRef = MediaRef(token: "mxc://x.org/other")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [
            TimelineItem(id: TimelineItemID("i1"), content: .event(TimelineEvent(
                eventID: try EventID("$i1"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 100), isOwn: false,
                kind: .media(MediaAttachment(kind: .image, body: "a.jpg", source: fullRef, thumbnail: thumbRef))))),
            TimelineItem(id: TimelineItemID("i2"), content: .event(TimelineEvent(
                eventID: try EventID("$i2"), sender: me, senderName: "Me",
                timestamp: Date(timeIntervalSince1970: 110), isOwn: true,
                kind: .media(MediaAttachment(kind: .image, body: "b.jpg", source: ownRef))))),
            TimelineItem(id: TimelineItemID("i3"), content: .event(TimelineEvent(
                eventID: try EventID("$i3"), sender: alice, senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: 120), isOwn: false,
                kind: .media(MediaAttachment(kind: .image, body: "c.jpg", source: otherRef))))),
        ])
        let mediaPort = FakeMediaPort()
        mediaPort.add(thumbRef, data: Data("precomputed-thumb".utf8))
        mediaPort.add(ownRef, data: Data("own-cached-file".utf8))
        mediaPort.add(otherRef, data: Data("server-thumb".utf8))
        let vm = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), media: MediaLoader(port: mediaPort))
        await vm.start()
        for _ in 0..<200_000 { if vm.lastRowID == "i3" { break }; await Task.yield() }
        guard case .live(let rows, _, _, _) = vm.content, rows.count == 3 else {
            Issue.record("expected 3 photo rows"); return
        }

        let t1 = await vm.mediaState.thumbnail(for: try #require(rows[0].image))
        #expect(t1 == Data("precomputed-thumb".utf8))
        #expect(mediaPort.contentCalls == 1 && mediaPort.thumbnailCalls == 0)

        let t2 = await vm.mediaState.thumbnail(for: try #require(rows[1].image))
        #expect(t2 == Data("own-cached-file".utf8))
        #expect(mediaPort.contentCalls == 2 && mediaPort.thumbnailCalls == 0)

        let t3 = await vm.mediaState.thumbnail(for: try #require(rows[2].image))
        #expect(t3 == Data("server-thumb".utf8))
        #expect(mediaPort.thumbnailCalls == 1)

        await vm.stop()
    }
}

private extension TimelineRow {
    func editedForTest() -> TimelineRow {
        var copy = self
        copy.isEdited = true
        return copy
    }
}
