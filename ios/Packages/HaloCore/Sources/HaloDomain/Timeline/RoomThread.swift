import Foundation
import HaloFoundation

/// One thread of a chat, as the thread list shows it.
public struct RoomThread: Sendable, Equatable, Identifiable {
    /// A message of the thread, with a one-line preview. `text` is `nil` when there is nothing to say about it.
    public struct Message: Sendable, Equatable {
        public let sender: UserID
        public let senderName: String?
        public let senderAvatar: MediaRef?
        public let text: String?
        public let timestamp: Date

        public init(sender: UserID, senderName: String? = nil, senderAvatar: MediaRef? = nil, text: String?, timestamp: Date) {
            self.sender = sender
            self.senderName = senderName
            self.senderAvatar = senderAvatar
            self.text = text
            self.timestamp = timestamp
        }
    }

    /// The event that started the thread; what opens it.
    public let id: EventID
    public let root: Message
    public let latestReply: Message?
    public let replies: Int

    public init(id: EventID, root: Message, latestReply: Message?, replies: Int) {
        self.id = id
        self.root = root
        self.latestReply = latestReply
        self.replies = replies
    }
}

public struct RoomThreadPage: Sendable, Equatable {
    /// In the server's order. Can be empty while older ones are left.
    public let threads: [RoomThread]
    public let hasMore: Bool

    public init(threads: [RoomThread], hasMore: Bool) {
        self.threads = threads
        self.hasMore = hasMore
    }
}

/// Reads one chat's threads from the server. A new session starts from the newest again.
public protocol RoomThreadSession: AnyObject, Sendable {
    func nextPage() async throws(HaloError) -> RoomThreadPage
    func close() async
}
