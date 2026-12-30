import Foundation
import HaloFoundation

/// Who wrote a message and where, kept apart from the ready-made title and body so the extension can show the sender's name
/// and photo. An invitation has none: a stranger's chosen name must not get the prominence iOS gives to people.
public struct NotificationMessage: Sendable, Equatable {
    public let sender: UserID
    /// The name to show; carries the Matrix ID too when somebody else in the room uses the same name.
    public let senderName: String
    /// The sender's photo on the server; only a copy the app has already stored may be shown.
    public let avatar: MediaRef?
    public let roomName: String
    public let isDirect: Bool
    /// The message alone, without the "Sender: " a group's body starts with.
    public let text: String

    public init(sender: UserID, senderName: String, avatar: MediaRef?, roomName: String, isDirect: Bool, text: String) {
        self.sender = sender
        self.senderName = senderName
        self.avatar = avatar
        self.roomName = roomName
        self.isDirect = isDirect
        self.text = text
    }
}

/// What to show for one push. `title` and `body` stand on their own, for when the sender can't be shown as a person.
public struct NotificationDisplay: Sendable, Equatable {
    public let title: String
    public let body: String
    /// When the event was sent, and whether it mentions the user; both feed the notification record.
    public let timestamp: Date?
    public let isMention: Bool
    /// The room's effective notification mode, used by the NSE's mode-aware badge evaluation.
    public let mode: NotificationMode
    /// Whether this event is a room invitation (rule E0: always needs attention).
    public let isInvite: Bool
    /// The sender and the message on their own; `nil` for an invitation or when the sender is unknown.
    public let message: NotificationMessage?

    public init(
        title: String, body: String, timestamp: Date? = nil, isMention: Bool = false,
        mode: NotificationMode = .allMessages, isInvite: Bool = false, message: NotificationMessage? = nil
    ) {
        self.title = title
        self.body = body
        self.timestamp = timestamp
        self.isMention = isMention
        self.mode = mode
        self.isInvite = isInvite
        self.message = message
    }
}

public enum NotificationFetchResult: Sendable, Equatable {
    case display(NotificationDisplay)
    /// The event is encrypted and this device can't read it (yet): "Encrypted message" in `roomName`, stamped with the
    /// raw event's `origin_server_ts` and carrying the room's notification mode. `message.text` is empty: nothing was read.
    case encrypted(roomName: String?, timestamp: Date?, mode: NotificationMode = .allMessages, message: NotificationMessage? = nil)
    /// The user's push rules or the event's state say nothing should be shown (filtered out, redacted).
    case suppressed
}

/// Fetches and decrypts the event a push points at, through the SDK, in the notification extension.
/// Implemented by `HaloMatrixAdapter`. Throws `.notFound` when the event can't be
/// found, `.unauthorized` without a session.
public protocol NotificationFetchPort: Sendable {
    func fetch(room: RoomID, event: EventID) async throws(HaloError) -> NotificationFetchResult
}
