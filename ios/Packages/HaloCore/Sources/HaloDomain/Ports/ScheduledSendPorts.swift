import Foundation
import HaloFoundation

/// Durable storage of one account's scheduled messages. Implemented by `HaloPersistence`; faked in `HaloTestSupport`.
public protocol ScheduledMessagePort: Sendable {
    /// Every message, soonest first.
    func all() async throws(HaloError) -> [ScheduledMessage]
    /// Adds it, or replaces the one with its ID.
    func save(_ message: ScheduledMessage) async throws(HaloError)
    func remove(_ id: UUID) async throws(HaloError)
    /// What the server last allowed; `nil` when it didn't offer delayed events or was never asked.
    func knownLimits() async throws(HaloError) -> ScheduledSendLimits?
    func keepLimits(_ limits: ScheduledSendLimits?) async throws(HaloError)
}

/// The homeserver's delayed events (MSC4140). Implemented in `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol ScheduledSendPort: Sendable {
    /// `nil` when the server doesn't offer delayed events.
    func limits() async throws(HaloError) -> ScheduledSendLimits?
    func isEncrypted(_ room: RoomID) async throws(HaloError) -> Bool
    /// Hands the message to the server, encrypted now in an encrypted room. Never repeated by the caller after `.unclear`.
    func schedule(_ message: ScheduledMessage) async -> ScheduleOutcome
    /// What the server is still to send for this account, from any of its devices.
    func waiting() async throws(HaloError) -> [WaitingDelayedEvent]
    /// `false` when the server doesn't have it any more: sent, dropped or cancelled already.
    func cancel(delayID: String) async throws(HaloError) -> Bool
    /// `false` as for `cancel`.
    func sendNow(delayID: String) async throws(HaloError) -> Bool
    /// Looks for the message in its chat. Without a delay ID it is recognised by its time; `known` are the IDs of other messages.
    func proof(of message: ScheduledMessage, known: Set<String>) async throws(HaloError) -> DelayedEventProof
    /// The server still counts messages as unread in a chat that notifies about all of them. Asked of the server, because the SDK and
    /// `ReadStatePolicy` (rule E1b) take an own latest message for having read the chat, which a message that sends itself isn't.
    func hasUnreadMessages(in room: RoomID) async throws(HaloError) -> Bool
}
