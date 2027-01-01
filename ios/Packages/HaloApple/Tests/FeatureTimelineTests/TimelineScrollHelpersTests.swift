import Foundation
import Testing
@testable import FeatureTimeline

@Suite("PrependedAnchor")
struct PrependedAnchorTests {
    @Test("the newest message stays in place when something above it grows, and nothing moves for a reader of older ones")
    func contentEndFollow() {
        func viewport(offset: Double, content: Double, width: Double = 390) -> TimelineViewport {
            TimelineViewport(offsetY: offset, contentHeight: content, containerWidth: width, containerHeight: 800, topInset: 100, bottomInset: 90)
        }
        let atEnd = viewport(offset: 1_290, content: 2_000)
        #expect(ContentEndFollow.offset(from: atEnd, to: viewport(offset: 1_290, content: 2_070)) == 1_360)
        #expect(ContentEndFollow.offset(from: atEnd, to: viewport(offset: 1_290, content: 1_950)) == 1_240)
        #expect(ContentEndFollow.offset(from: atEnd, to: viewport(offset: 1_360, content: 2_070)) == nil, "already there")
        #expect(ContentEndFollow.offset(from: atEnd, to: atEnd) == nil)
        #expect(ContentEndFollow.offset(from: viewport(offset: 900, content: 2_000), to: viewport(offset: 900, content: 2_070)) == nil, "scrolled up")
        #expect(ContentEndFollow.offset(from: atEnd, to: viewport(offset: 1_290, content: 1_500, width: 844)) == nil, "rotated")
    }

    @Test("re-anchors to the previous first row when older pages prepend while scrolled up")
    func prependsWhileScrolledUp() {
        let rows = ["older-1", "older-2", "prev-first", "newer-1"]
        let anchor = PrependedAnchor.anchor(
            oldFirst: "prev-first",
            newFirst: "older-1",
            rowIDs: rows,
            landed: true,
            pinnedToBottom: false,
            interacting: false
        )
        #expect(anchor == "prev-first")
    }

    @Test("does not interfere before landing, while pinned to bottom, or during an active drag")
    func skipsWhenLandingPinnedOrDragging() {
        let rows = ["older-1", "prev-first", "newer-1"]
        #expect(PrependedAnchor.anchor(
            oldFirst: "prev-first", newFirst: "older-1", rowIDs: rows,
            landed: false, pinnedToBottom: false, interacting: false
        ) == nil)
        #expect(PrependedAnchor.anchor(
            oldFirst: "prev-first", newFirst: "older-1", rowIDs: rows,
            landed: true, pinnedToBottom: true, interacting: false
        ) == nil)
        #expect(PrependedAnchor.anchor(
            oldFirst: "prev-first", newFirst: "older-1", rowIDs: rows,
            landed: true, pinnedToBottom: false, interacting: true
        ) == nil)
    }

    @Test("returns nil on append, no-op, or full timeline reset")
    func skipsAppendAndReset() {
        #expect(PrependedAnchor.anchor(
            oldFirst: "first", newFirst: "first", rowIDs: ["first", "second", "third"],
            landed: true, pinnedToBottom: false, interacting: false
        ) == nil)
        #expect(PrependedAnchor.anchor(
            oldFirst: "gone", newFirst: "new-first", rowIDs: ["new-first", "new-second"],
            landed: true, pinnedToBottom: false, interacting: false
        ) == nil)
        #expect(PrependedAnchor.anchor(
            oldFirst: nil, newFirst: "first", rowIDs: ["first"],
            landed: true, pinnedToBottom: false, interacting: false
        ) == nil)
    }

    @Test("ignores replaced date dividers and timeline-start banners when choosing the prepend anchor")
    func skipsVirtualDividersWhenSameDayEventsPrepend() {
        let before = [
            TimelineRow(id: "div-wed-old", style: .divider, sender: nil, text: "Wednesday"),
            TimelineRow(id: "msg-1", style: .message, sender: "Alice", text: "away 0"),
            TimelineRow(id: "msg-2", style: .message, sender: "Alice", text: "away 1"),
        ]
        let after = [
            TimelineRow(id: "start", style: .state, sender: nil, text: "This is the start of the conversation."),
            TimelineRow(id: "div-wed-new", style: .divider, sender: nil, text: "Wednesday"),
            TimelineRow(id: "settings-1", style: .state, sender: nil, text: "The room was updated"),
            TimelineRow(id: "join-1", style: .state, sender: nil, text: "m-6610 joined"),
            TimelineRow(id: "msg-1", style: .message, sender: "Alice", text: "away 0"),
            TimelineRow(id: "msg-2", style: .message, sender: "Alice", text: "away 1"),
        ]
        let oldFirst = PrependedAnchor.firstStableID(in: before)
        let newFirst = PrependedAnchor.firstStableID(in: after)
        #expect(oldFirst == "msg-1")
        #expect(newFirst == "join-1")
        let anchor = PrependedAnchor.anchor(
            oldFirst: oldFirst,
            newFirst: newFirst,
            rowIDs: after.map(\.id),
            landed: true,
            pinnedToBottom: false,
            interacting: false
        )
        #expect(anchor == "msg-1")
    }
}

@Suite("ShortRoomAlignment")
struct ShortRoomAlignmentTests {
    @Test("the loop guard counts per viewport: a moving keyboard gets a margin on every frame, a still viewport eight a second")
    func changeBudgetCountsPerViewport() {
        var budget = ShortRoomAlignment.ChangeBudget()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        func geometry(_ height: Double) -> ShortRoomGeometry {
            ShortRoomGeometry(containerHeight: height, topInset: 101, bottomInset: 0, contentHeight: 400, canLoadEarlier: false)
        }
        // A closing keyboard: 30 frames at 60 Hz, each with a taller list.
        for frame in 0..<30 {
            let allowed = budget.allows(geometry(478 + Double(frame) * 12), at: start + Double(frame) / 60)
            #expect(allowed, "frame \(frame)")
        }
        // The same viewport over and over is a loop.
        var still = ShortRoomAlignment.ChangeBudget()
        for change in 0..<ShortRoomAlignment.maximumChangesPerSecond {
            let allowed = still.allows(geometry(844), at: start + Double(change) / 60)
            #expect(allowed)
        }
        let ninth = still.allows(geometry(844), at: start + 0.5)
        #expect(!ninth)
        let later = still.allows(geometry(844), at: start + 2)
        #expect(later, "a second later it may change again")
    }

    /// The List reports content height including the margin in effect (measured: 97 → 397 with a 300 pt margin).
    private func margin(top: Double = 122, bottom: Double = 90, room: Double, current: Double = 0, canLoadEarlier: Bool = false) -> Double {
        ShortRoomAlignment.topMargin(containerHeight: 912, topInset: top, bottomInset: bottom, contentHeight: room + current,
                                     currentMargin: current, canLoadEarlier: canLoadEarlier)
    }

    @Test("pushes a short room down so its newest row sits just above the composer")
    func alignsShortRoomToBottom() {
        #expect(margin(room: 97) == 603)
    }

    @Test("applying the margin gives the same margin again, whatever was applied before (no layout loop)")
    func fixedPoint() {
        let first = margin(room: 97)
        #expect(margin(room: 97, current: first) == first)
        #expect(margin(room: 97, current: 300) == first)
        #expect(margin(room: 97, current: 100) == first)
    }

    @Test("shrinks as rows arrive or the keyboard opens, and is zero once full, while history can load, or with no content")
    func shrinksAndClears() {
        #expect(margin(room: 147, current: 603) == 553)
        #expect(margin(bottom: 380, room: 147, current: 553) == 263)
        #expect(margin(room: 800) == 0)
        #expect(margin(room: 97, canLoadEarlier: true) == 0)
        #expect(margin(room: 0) == 0)
    }
}

@Suite("JumpToBottom")
@MainActor
struct JumpToBottomTests {
    /// Runs a jump whose position reads `positions` in turn (then stays), reaching the bottom after `settlesNeeded` corrections.
    private func events(positions: [Double], settlesNeeded: Int) async -> [String] {
        var events: [String] = []
        var remaining = positions
        var position = 0.0
        var settles = 0
        await JumpToBottom.run(
            scroll: { events.append("scroll") },
            position: {
                if !remaining.isEmpty { position = remaining.removeFirst() }
                events.append("at \(Int(position))")
                return position
            },
            isAtBottom: { settles >= settlesNeeded },
            settle: {
                settles += 1
                events.append("settle")
            },
            pause: { _ in })
        return events
    }

    @Test("one animation, not restarted or corrected while the list is still moving")
    func oneAnimationRunsToItsEnd() async {
        let events = await events(positions: [100, 300, 300, 700, 900], settlesNeeded: 1)
        #expect(events == ["scroll", "at 100", "at 300", "at 300", "at 700", "at 900", "at 900", "at 900", "settle"])
    }

    @Test("an animation that reaches the bottom needs no correction")
    func landingNeedsNoCorrection() async {
        let events = await events(positions: [500], settlesNeeded: 0)
        #expect(events.filter { $0 == "scroll" }.count == 1)
        #expect(!events.contains("settle"))
    }

    @Test("a list that never comes to rest is still brought to the bottom")
    func endlessMovementIsBounded() async {
        let events = await events(positions: (1...100).map(Double.init), settlesNeeded: 1)
        #expect(events.last == "settle")
        #expect(events.count < 50)
    }
}

@Suite("BottomFollowState")
struct BottomFollowStateTests {
    @Test("tapping jump-to-bottom while decelerating stays pinned across intermediate frames until reaching bottom")
    func jumpToBottomSurvivesOngoingScrollMovement() {
        var state = BottomFollowState(pinnedToBottom: false, jumpingToBottom: false)
        state.beginJumpToBottom()
        #expect(state.pinnedToBottom)
        #expect(state.jumpingToBottom)

        // Intermediate frames during ongoing deceleration / animation must NOT clear pinnedToBottom or jumpingToBottom.
        #expect(state.onScrollGeometryChanged(atBottom: false, scrollMoving: true) == false)
        #expect(state.pinnedToBottom)
        #expect(state.jumpingToBottom)

        // Reaching bottom completes the jump and keeps the list pinned.
        #expect(state.onScrollGeometryChanged(atBottom: true, scrollMoving: false) == false)
        #expect(state.pinnedToBottom)
        #expect(!state.jumpingToBottom)
    }

    @Test("user interaction cancels an in-flight jump-to-bottom and detaches when not at bottom")
    func userInteractionCancelsJumpToBottom() {
        var state = BottomFollowState()
        state.beginJumpToBottom()
        state.onUserInteractionStarted(atBottom: false)
        #expect(!state.jumpingToBottom)
        #expect(!state.pinnedToBottom)
    }

    @Test("idle layout drift re-anchors when pinned, while user scrolling detaches")
    func idleReanchorsAndScrollDetaches() {
        var state = BottomFollowState(pinnedToBottom: true, jumpingToBottom: false)
        #expect(state.onScrollGeometryChanged(atBottom: false, scrollMoving: false) == true)
        #expect(state.onScrollGeometryChanged(atBottom: false, scrollMoving: true) == false)
        #expect(!state.pinnedToBottom)
    }
}


/// The keyboard measured on an iPhone 16 (2026-11-30): the list's bottom inset 90 pt at rest, 384 pt with the keyboard up;
/// closing, SwiftUI shrank the frame to 468 pt (inset 0) and grew it back to 852 pt.
@Suite("ViewportEdgeFollow")
struct ViewportEdgeFollowTests {
    private func viewport(offset: Double, height: Double = 852, bottom: Double = 90, content: Double = 3414) -> TimelineViewport {
        TimelineViewport(offsetY: offset, contentHeight: content, containerWidth: 393, containerHeight: height, topInset: 122, bottomInset: bottom)
    }

    @Test("scrolled up, the keyboard's inset growing moves the offset by the same amount, frame by frame")
    func scrolledUpFollowsInsetGrowth() throws {
        // Before this rule the content stayed put and the keyboard covered 294 pt of it (iPhone 16 trace).
        var current = viewport(offset: 2413)
        for inset in [105.5, 139.1, 178.3, 251.0, 382.4, 384.0] {
            let next = viewport(offset: current.offsetY, bottom: inset)
            let target = try #require(ViewportEdgeFollow.offset(from: current, to: next))
            #expect(abs(target - (current.offsetY + (inset - current.bottomInset))) < 0.001)
            current = viewport(offset: target, bottom: inset)
        }
        #expect(abs(current.offsetY - (2413 + 294)) < 0.001)
    }

    @Test("scrolled up, the frame shrinking and growing back while closing keeps the content at the edge")
    func scrolledUpFollowsFrameGrowth() throws {
        let open = viewport(offset: 2707, bottom: 384)
        // The frame shrinks by the inset it drops: the edge stays, nothing moves.
        let shrunk = viewport(offset: 2707, height: 468, bottom: 0)
        #expect(ViewportEdgeFollow.offset(from: open, to: shrunk) == nil)
        // It grows back: the offset goes down by as much, so the same messages stay just above the composer.
        let grown = viewport(offset: 2707, height: 716, bottom: 0)
        let target = try #require(ViewportEdgeFollow.offset(from: shrunk, to: grown))
        #expect(abs(target - (2707 - 248)) < 0.001)
    }

    @Test("at the newest message the content's end stays at the edge, also for the spring's sub-point last steps")
    func atBottomKeepsTheEnd() throws {
        // Before this rule SwiftUI's anchor stopped 5 pt short and the follow scroll aimed at the newest row's bottom.
        let resting = viewport(offset: 3414 + 382.6 - 852, bottom: 382.6)
        let step = viewport(offset: resting.offsetY, bottom: 382.9)
        let target = try #require(ViewportEdgeFollow.offset(from: resting, to: step))
        #expect(abs(target - step.bottomOffset) < 0.001)
    }

    @Test("within bottom tolerance, moves by the exact edge delta without jumping")
    func withinBottomToleranceMovesByEdgeDeltaWithoutJumping() throws {
        let baseBottomOffset = 3414 + 90.0 - 852.0
        let resting = viewport(offset: baseBottomOffset - 5.3, bottom: 90.0)
        #expect(resting.isAtBottom)
        let step = viewport(offset: resting.offsetY, bottom: 100.5)
        let target = try #require(ViewportEdgeFollow.offset(from: resting, to: step))
        #expect(abs(target - (resting.offsetY + 10.5)) < 0.001)
    }

    @Test("leaves the list alone when the edge didn't move, the width changed, or the room is too short to scroll")
    func noMoveCases() {
        let base = viewport(offset: 2000)
        // History arrived above (taller content), same edge.
        #expect(ViewportEdgeFollow.offset(from: base, to: viewport(offset: 2000, content: 4000)) == nil)
        // A rotation: positions don't carry over to the re-flowed rows.
        let rotated = TimelineViewport(offsetY: 2000, contentHeight: 3414, containerWidth: 852, containerHeight: 393, topInset: 60, bottomInset: 90)
        #expect(ViewportEdgeFollow.offset(from: base, to: rotated) == nil)
        // A short room stays at its top whatever the keyboard does.
        let short = viewport(offset: -122, content: 300)
        #expect(ViewportEdgeFollow.offset(from: short, to: viewport(offset: -122, bottom: 384, content: 300)) == nil)
    }

    @Test("never scrolls past the top")
    func clampsToTheTop() throws {
        // Scrolled near the top with the keyboard up, closing: the content would have to go above the top, so it stops there.
        let top = viewport(offset: -100, bottom: 384)
        let closed = try #require(ViewportEdgeFollow.offset(from: top, to: viewport(offset: -100, bottom: 90)))
        #expect(closed == -122)
    }

    @Test("a bottom-aligned short room moves with the edge as the keyboard closes, above the list's top until its margin grows")
    func shortRoomFollowsTheClosingKeyboard() throws {
        // Held down by a margin sized for the keyboard: the content's end is at the edge, the offset at the top.
        let open = viewport(offset: -122, height: 478, bottom: 0, content: 356)
        #expect(open.isAtBottom)
        let step = viewport(offset: -122, height: 600, bottom: 0, content: 356)
        #expect(ViewportEdgeFollow.offset(from: open, to: step, bottomAligned: true) == -244)
        // With earlier history still to load there is no margin: a short list stays at its top.
        #expect(ViewportEdgeFollow.offset(from: open, to: step) == nil)
    }
}

@Suite("HeldPlace")
struct HeldPlaceTests {
    /// Items: "Load earlier", a, b, c, d; the reader is at b.
    private let place = HeldPlace(itemsBelow: 2, lastRowID: "d", top: 30)

    @Test("the same row is found after history arrived above and messages below")
    func findsTheRow() {
        #expect(place.item(itemCount: 5, rowIDs: ["a", "b", "c", "d"]) == 2)
        #expect(place.item(itemCount: 7, rowIDs: ["y", "z", "a", "b", "c", "d"]) == 4)
        #expect(place.item(itemCount: 6, rowIDs: ["a", "b", "c", "d", "new"]) == 2)
        #expect(place.item(itemCount: 6, rowIDs: ["y", "z", "a", "b", "c", "d"]) == 3, "the start of the chat has no Load earlier row")
    }

    @Test("no place when the rows were replaced")
    func replacedRows() {
        #expect(place.item(itemCount: 3, rowIDs: ["x", "y"]) == nil)
        #expect(place.item(itemCount: 2, rowIDs: ["c", "d"]) == nil)
    }
}
