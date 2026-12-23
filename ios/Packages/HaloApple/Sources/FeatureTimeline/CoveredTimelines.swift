import Foundation

/// Chats that are still open under another page (Room info, a thread, a member's chat).
///
/// SwiftUI calls `onDisappear` both when a chat is closed and when a page is pushed over it. Closing the timeline in the second
/// case lost the reader's place: coming back opened the chat again at its newest message. A covered chat therefore keeps its
/// timeline, and since a chat that leaves the stack while covered gets no second `onDisappear`, this is what closes it then.
@MainActor
public final class CoveredTimelines<Route: Hashable> {
    private var onStack: Set<Route> = []
    private var covered: [(route: Route, model: TimelineViewModel)] = []

    public init() {}

    /// The screen of `route` disappeared. `true` when a page covers it: the caller must not close `model`.
    public func cover(_ model: TimelineViewModel, for route: Route) -> Bool {
        guard onStack.contains(route) else { return false }
        if !covered.contains(where: { $0.model === model }) { covered.append((route, model)) }
        return true
    }

    /// The screen showing `model` is on top again and closes its timeline itself from now on.
    public func uncover(_ model: TimelineViewModel) {
        covered.removeAll { $0.model === model }
    }

    /// The navigation stack changed: covered chats that are no longer on it are closed.
    public func screensChanged(_ routes: Set<Route>) {
        onStack = routes
        close { !routes.contains($0) }
    }

    /// Closes every covered chat (sign-out, another account).
    public func dropAll() { close { _ in true } }

    private func close(where gone: (Route) -> Bool) {
        let closing = covered.filter { gone($0.route) }
        covered.removeAll { gone($0.route) }
        for entry in closing { Task { await entry.model.stop() } }
    }
}
