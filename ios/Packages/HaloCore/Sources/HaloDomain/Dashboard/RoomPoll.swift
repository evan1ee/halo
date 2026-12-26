import Foundation
import HaloFoundation

/// A poll of a chat with its votes and whether it has ended, as the SDK counts them.
public struct RoomPoll: Sendable, Equatable, Identifiable {
    /// The event that asked the question.
    public let id: EventID
    public let senderName: String?
    public let timestamp: Date
    public let details: PollDetails

    public init(id: EventID, senderName: String?, timestamp: Date, details: PollDetails) {
        self.id = id
        self.senderName = senderName
        self.timestamp = timestamp
        self.details = details
    }
}

/// The polls of one chat, open while someone looks at them. Nothing indexes polls: they are found in the history that is loaded.
public protocol RoomPollSession: Sendable {
    /// Every poll found so far, ended ones included, newest first.
    func polls() async throws(HaloError) -> [RoomPoll]
    /// Yields when a poll was added, voted on, ended or deleted. For one reader.
    var changes: AsyncStream<Void> { get }
    /// Looks further back, a bounded stretch at a time. False once the start of the chat is reached.
    func loadOlder() async throws(HaloError) -> Bool
    func close() async
}
