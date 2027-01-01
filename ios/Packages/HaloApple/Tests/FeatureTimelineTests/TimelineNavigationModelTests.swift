@testable import FeatureTimeline
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@Suite("Where the reader is in a timeline")
@MainActor
struct TimelineNavigationModelTests {
    /// A navigation model on its own; `show` gives it rows the way a snapshot does.
    @MainActor
    private final class Screen {
        var content = TimelineViewModel.Content.opening
        let navigation: TimelineNavigationModel

        init() throws {
            navigation = TimelineNavigationModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")))
            navigation.content = { [weak self] in self?.content ?? .opening }
        }

        func show(_ rows: [TimelineRow], hasMessage: Bool = true, focus: EventID? = nil) {
            var snapshot = TimelineCoordinator.Snapshot(items: [], isPaginating: false, reachedStart: true, paginationError: nil)
            snapshot.focus = focus
            navigation.noteFocus(of: snapshot)
            navigation.place(rows, of: snapshot, hasMessage: hasMessage)
            content = .live(rows: rows, isPaginating: false, canLoadEarlier: false, paginationError: nil)
        }
    }

    private func row(_ id: String, own: Bool = false) throws -> TimelineRow {
        TimelineRow(id: id, style: own ? .ownMessage : .message, sender: nil, text: id, eventID: try EventID("$\(id)"), isOwn: own)
    }

    @Test("only others' messages count as new while scrolled up, and coming back to the bottom clears them")
    func countsNewMessages() throws {
        let screen = try Screen()
        let a = try row("a"), b = try row("b"), mine = try row("mine", own: true), c = try row("c")
        screen.show([a])
        #expect(screen.navigation.landed && screen.navigation.landingRow == "a")
        screen.navigation.setAtBottom(false)
        screen.show([a, b, mine, c])
        #expect(screen.navigation.newSinceDetached == 2)
        screen.navigation.setAtBottom(true)
        #expect(screen.navigation.newSinceDetached == 0)
    }

    @Test("a room opened at a message holds read receipts until the reader is there, then says so")
    func holdsReceiptsUntilPlaced() async throws {
        let screen = try Screen()
        var heldWhenPlaced: Bool?
        screen.navigation.onPlaced = { [navigation = screen.navigation] in heldWhenPlaced = navigation.holdsReceipts }
        screen.navigation.initialEvent = try EventID("$a")
        screen.navigation.reset()
        screen.show([try row("a"), try row("b")])
        #expect(screen.navigation.holdsReceipts)
        screen.navigation.landingShown()
        for _ in 0..<500_000 where heldWhenPlaced == nil { await Task.yield() }
        #expect(heldWhenPlaced == false)
        #expect(screen.navigation.jumpRequest == "a" && screen.navigation.initialEvent == nil)
    }

    @Test("a room opened normally never holds receipts")
    func normalOpening() throws {
        let screen = try Screen()
        screen.navigation.reset()
        #expect(!screen.navigation.holdsReceipts)
    }

    @Test("going to a message of an open chat jumps at once, and again after the reader left it")
    func goesToMessage() async throws {
        let screen = try Screen()
        screen.show([try row("a"), try row("b")])
        screen.navigation.landingShown()
        for _ in 0..<2 {
            await screen.navigation.goTo(try EventID("$a"))
            #expect(screen.navigation.jumpRequest == "a" && screen.navigation.highlightedRowID == "a")
            screen.navigation.jumpHandled()
            screen.navigation.clearHighlight()
        }
    }

    @Test("a message asked for while the chat is opening is gone to once it is placed", arguments: [false, true])
    func goesToMessageWhenPlaced(hasRows: Bool) async throws {
        let screen = try Screen()
        if hasRows { screen.show([try row("a"), try row("b")]) }
        await screen.navigation.goTo(try EventID("$a"))
        #expect(screen.navigation.jumpRequest == nil && screen.navigation.holdsReceipts, "the opening scroll comes first")
        if !hasRows { screen.show([try row("a"), try row("b")]) }
        screen.navigation.landingShown()
        for _ in 0..<500_000 where screen.navigation.jumpRequest == nil { await Task.yield() }
        #expect(screen.navigation.jumpRequest == "a" && !screen.navigation.holdsReceipts)
    }

    @Test("older history waits while a jump is being shown, so it can't push the message away")
    func holdsHistoryDuringJump() async throws {
        let screen = try Screen()
        screen.show([try row("a"), try row("b")])
        screen.navigation.landingShown()
        #expect(!screen.navigation.holdsHistory)
        await screen.navigation.goTo(try EventID("$b"))
        #expect(screen.navigation.holdsHistory)
        screen.navigation.jumpHandled()
        #expect(screen.navigation.holdsHistory, "still tinted")
        screen.navigation.clearHighlight()
        #expect(!screen.navigation.holdsHistory)
    }

    @Test("at the end of an excerpt older history waits until the reader scrolls up")
    func holdsHistoryAtExcerptEnd() throws {
        let screen = try Screen()
        screen.show([try row("a"), try row("b")], focus: try EventID("$b"))
        #expect(screen.navigation.holdsHistory)
        screen.navigation.setAtBottom(false)
        #expect(!screen.navigation.holdsHistory)
        screen.show([try row("a"), try row("b")])
        screen.navigation.setAtBottom(true)
        #expect(!screen.navigation.holdsHistory, "the live chat fills the screen as before")
    }

    @Test("a notification's message that sync brings a moment later is gone to in the live chat")
    func waitsForNewMessage() async throws {
        let screen = try Screen()
        screen.show([try row("a")])
        screen.navigation.landingShown()
        let going = Task { await screen.navigation.goTo(try EventID("$new"), isNew: true) }
        for _ in 0..<50 { await Task.yield() }
        #expect(screen.navigation.jumpRequest == nil && screen.navigation.jumpError == nil)
        screen.show([try row("a"), try row("new")])
        try await going.value
        #expect(screen.navigation.jumpRequest == "new" && !screen.navigation.isFocused)
    }

    @Test("a chat opened by a notification waits for its message too, instead of opening an excerpt")
    func waitsForNewMessageWhenOpened() async throws {
        let screen = try Screen()
        await screen.navigation.goTo(try EventID("$new"), isNew: true)
        screen.show([try row("a")])
        screen.navigation.landingShown()
        for _ in 0..<50 { await Task.yield() }
        #expect(screen.navigation.jumpRequest == nil && screen.navigation.jumpError == nil)
        screen.show([try row("a"), try row("new")])
        while screen.navigation.jumpRequest == nil { await Task.yield() }
        #expect(screen.navigation.jumpRequest == "new" && !screen.navigation.isFocused)
    }
}
