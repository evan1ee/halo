import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// One item of the message list: a single row, or photos that one person sent in a row, shown together as folding slices.
///
/// Only the list knows about stacks. `TimelineViewModel.Content` keeps one row per message, so read state, jumps, selection, the
/// viewer and every message action still work on single messages, and nothing about a stack is sent or stored.
public struct TimelineEntry: Equatable, Identifiable, Sendable {
    /// Oldest first; never empty.
    public let rows: [TimelineRow]

    /// The first row's ID: a photo that joins the stack at its end keeps the list item, its place and its state.
    public var id: String { rows[0].id }
    public var isStack: Bool { rows.count > 1 }

    init(rows: [TimelineRow]) {
        precondition(!rows.isEmpty)
        self.rows = rows
    }

    func contains(rowID: String) -> Bool { rows.contains { $0.id == rowID } }

    static func entries(for rows: [TimelineRow]) -> [TimelineEntry] {
        var entries: [TimelineEntry] = []
        entries.reserveCapacity(rows.count)
        var stack: [TimelineRow] = []
        for row in rows {
            // `continuesRun` already means: the same person, directly after their previous message, within a few minutes.
            if let last = stack.last, last.canStack, row.canStack, row.continuesRun, last.threadRoot == row.threadRoot {
                stack.append(row)
            } else {
                if !stack.isEmpty { entries.append(TimelineEntry(rows: stack)) }
                stack = [row]
            }
        }
        if !stack.isEmpty { entries.append(TimelineEntry(rows: stack)) }
        return entries
    }
}

extension TimelineRow {
    /// A plain photo. One with a caption, a quoted message or a thread stays on its own: folded into a slice, they would be hidden.
    var canStack: Bool {
        (style == .message || style == .ownMessage) && image != nil && !isSticker && !showsText && reply == nil
            && file == nil && video == nil && !showsInteractiveCard && !showsLifeCard && badgeNotice == nil && cardStep == nil
            && threadReplies == 0
    }

    var hasFailed: Bool {
        if case .failed = delivery { true } else { false }
    }

    /// The open photo as its stack shows it. It keeps its own actions, reactions and failure; the group's shape and the read status
    /// belong to the whole stack.
    func shown(in stack: [TimelineRow]) -> TimelineRow {
        guard stack.count > 1, let first = stack.first, let last = stack.last else { return self }
        var shown = self
        shown.continuesRun = first.continuesRun
        shown.endsRun = last.endsRun
        shown.startsThreadStretch = first.startsThreadStretch
        if hasFailed { return shown }
        if stack.contains(where: { $0.delivery == .sending }) {
            // One photo still on its way: the stack must not look sent.
            shown.delivery = .sending
        } else if !stack.contains(where: \.hasFailed) {
            shown.delivery = last.delivery
            shown.showsReadStatus = last.showsReadStatus
            shown.seenBy = last.seenBy
            shown.allReaders = last.allReaders
        }
        return shown
    }
}

/// Which photo of each stack is open. Keyed by photo, not by stack, so the choice survives a stack growing at either end or splitting.
@MainActor @Observable
public final class PhotoStackModel {
    private var openedOrder: [String: Int] = [:]
    @ObservationIgnored private var opened = 0

    init() {}

    /// Opens a photo of the stack `rows`. The one that was open counts as looked at: a failed photo that opened by itself gives way.
    func open(_ rowID: String, in rows: [TimelineRow]) {
        for id in [openRow(in: rows).id, rowID] {
            opened += 1
            openedOrder[id] = opened
        }
    }

    /// A photo that couldn't be sent and hasn't been looked at comes first, so it isn't missed; then the one opened last; then the first.
    func openRow(in rows: [TimelineRow]) -> TimelineRow {
        if let failed = rows.first(where: { $0.hasFailed && openedOrder[$0.id] == nil }) { return failed }
        let latest = rows.filter { openedOrder[$0.id] != nil }.max { openedOrder[$0.id, default: 0] < openedOrder[$1.id, default: 0] }
        return latest ?? rows[0]
    }
}

/// The sizes of folding slices.
enum PhotoSliceLayout {
    /// More slices than this are too thin to tell apart; the rest wait behind a "+N" at the edge.
    static let limit = 6
    static let gap = 3.0
    static let closedWidths = 24.0...44.0
    /// How much wider than a closed slice the open one is.
    static let openShare = 6.0

    /// The photos drawn as slices. The open one keeps neighbours on both sides, so the way on is always in view.
    static func window(count: Int, open: Int) -> Range<Int> {
        guard count > limit else { return 0..<count }
        let start = min(max(open - 2, 0), count - limit)
        return start..<(start + limit)
    }

    /// What a slice at the edge of the window says: how many photos aren't in full view there, itself included.
    static func hiddenCount(at index: Int, in window: Range<Int>, count: Int) -> Int? {
        if index == window.lowerBound, window.lowerBound > 0 { return window.lowerBound + 1 }
        if index == window.upperBound - 1, window.upperBound < count { return count - window.upperBound + 1 }
        return nil
    }

    static func widths(total: Double, slices: Int) -> (open: Double, closed: Double) {
        let space = total - gap * Double(slices - 1)
        let share = space / (Double(slices - 1) + openShare)
        let closed = min(max(share, closedWidths.lowerBound), closedWidths.upperBound)
        return (max(space - closed * Double(slices - 1), 0), closed)
    }
}
