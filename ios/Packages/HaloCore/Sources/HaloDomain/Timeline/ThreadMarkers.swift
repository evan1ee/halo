import HaloFoundation

/// How many replies each loaded message has in its thread, and who wrote the loaded ones.
public struct ThreadMarkers: Sendable, Equatable {
    /// Someone who replied in a thread, as their latest loaded reply names them.
    public struct Replier: Sendable, Equatable {
        public let user: UserID
        public let name: String?
        public let avatar: MediaRef?
    }

    private let counts: [EventID: Int]
    /// Per thread, whoever replied last at the end.
    private let people: [EventID: [Replier]]

    /// - Parameter reachesNewest: The items run up to the chat's newest message. Every reply to a loaded message is then loaded
    ///   too, so the loaded ones are counted: the SDK's summary only knows the replies in its local store and misses older ones.
    ///   An excerpt can lack replies, so there the larger of the two is the better answer.
    public init(items: [TimelineItem], reachesNewest: Bool) {
        var loaded: [EventID: Int] = [:], summaries: [EventID: Int] = [:], people: [EventID: [Replier]] = [:]
        for case .event(let event) in items.lazy.map(\.content) {
            // Only confirmed replies count; one still being sent may never arrive.
            guard let id = event.eventID else { continue }
            if let root = event.threadRoot, event.isThreadReply {
                loaded[root, default: 0] += 1
                // A face says who wrote it, so a sender that can't be told gets none.
                if let user = event.sender, !event.isUnproven {
                    people[root, default: []].removeAll { $0.user == user }
                    people[root, default: []].append(Replier(user: user, name: event.senderName, avatar: event.senderAvatar))
                }
            }
            if !reachesNewest, event.threadReplies > 0 { summaries[id] = event.threadReplies }
        }
        self.people = people
        counts = loaded.merging(summaries) { max($0, $1) }
    }

    public func replies(to event: EventID) -> Int { counts[event] ?? 0 }

    /// Who wrote the loaded replies, the latest first. Empty when only the summary's count is known.
    public func repliers(to event: EventID, limit: Int) -> [Replier] { Array((people[event] ?? []).reversed().prefix(limit)) }
}

extension TimelineEvent {
    /// Whether a person sees this event as a reply: not a deleted one, and not data that has no row of its own.
    fileprivate var isThreadReply: Bool {
        kind != .redacted && !isInteractiveUpdate && !CoinEventType.isProtocolEvent(eventType)
    }
}
