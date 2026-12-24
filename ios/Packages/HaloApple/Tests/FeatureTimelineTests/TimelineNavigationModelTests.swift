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

        func show(_ rows: [TimelineRow], hasMessage: Bool = true) {
            let snapshot = TimelineCoordinator.Snapshot(items: [], isPaginating: false, reachedStart: true, paginationError: nil)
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
}
