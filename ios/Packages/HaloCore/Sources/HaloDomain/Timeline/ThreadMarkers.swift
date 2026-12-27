import HaloFoundation

/// How many replies each loaded message has in its thread.
public struct ThreadMarkers: Sendable, Equatable {
    private let counts: [EventID: Int]

    /// - Parameter reachesNewest: The items run up to the chat's newest message. Every reply to a loaded message is then loaded
    ///   too, so the loaded ones are counted: the SDK's summary only knows the replies in its local store and misses older ones.
    ///   An excerpt can lack replies, so there the larger of the two is the better answer.
    public init(items: [TimelineItem], reachesNewest: Bool) {
        var loaded: [EventID: Int] = [:], summaries: [EventID: Int] = [:]
        for case .event(let event) in items.lazy.map(\.content) {
            // Only confirmed replies count; one still being sent may never arrive.
            guard let id = event.eventID else { continue }
            if let root = event.threadRoot, event.isThreadReply { loaded[root, default: 0] += 1 }
            if !reachesNewest, event.threadReplies > 0 { summaries[id] = event.threadReplies }
        }
        counts = loaded.merging(summaries) { max($0, $1) }
    }

    public func replies(to event: EventID) -> Int { counts[event] ?? 0 }
}

extension TimelineEvent {
    /// Whether a person sees this event as a reply: not a deleted one, and not data that has no row of its own.
    fileprivate var isThreadReply: Bool {
        kind != .redacted && !isInteractiveUpdate && !CoinEventType.isProtocolEvent(eventType)
    }
}
