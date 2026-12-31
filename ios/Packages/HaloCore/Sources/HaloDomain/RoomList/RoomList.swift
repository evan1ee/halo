import Foundation
import HaloFoundation

/// A room as the room list shows it.
public struct RoomSummary: Sendable, Equatable, Identifiable {
    public let id: RoomID
    /// The computed display name, or `nil` while the SDK has none.
    public let name: String?
    public let isDirect: Bool
    public let isEncrypted: Bool
    public let membership: Membership
    /// Unread inputs for the read-state policy (`ReadStatePolicy`); `.none` until known.
    public let read: RoomReadCounts
    /// The newest event the SDK knows in the room (time and whether the user sent it); `nil` when unknown.
    public let latestEvent: LatestEventRef?
    /// The time of the event the user's own newest read receipt (any device) points at; `nil` when unknown or not resolved.
    public let ownReadThrough: Date?
    /// The event ID the user's own newest read receipt (any device) points at; `nil` when unknown or not resolved.
    public let ownReceiptEventID: EventID?
    /// The user marked the room as a favourite (room tag `m.favourite`).
    public let isFavourite: Bool
    /// The user marked the room as low priority (room tag `m.lowpriority`, shared with Element).
    public let isLowPriority: Bool
    /// The newest message as one line for the room list; `nil` when the newest event has no text form.
    public let preview: LatestMessagePreview?
    /// The room's own picture; `nil` when it has none, which is usual for a direct chat.
    public let avatar: MediaRef?
    /// For a direct chat with one other person: that person's profile photo, the one their messages carry.
    public let personPhoto: MediaRef?
    /// The picture a chat list shows: the room's own, else the other person's in a direct chat the user has joined.
    /// An invitation keeps to the room's own, so a stranger's photo isn't loaded before the user accepts.
    public var listAvatar: MediaRef? { avatar ?? (membership == .joined ? personPhoto : nil) }
    /// For an invitation: who invited the user (display name, else Matrix ID); `nil` when unknown or not an invitation.
    public let inviter: String?
    /// For an invitation: the inviter's Matrix user ID (used to hide invitations from ignored users); `nil` when unknown or not an invitation.
    public let inviterID: UserID?
    /// Replacement room announced by `m.room.tombstone`, if this room has been upgraded.
    public let successor: RoomSuccessor?

    public init(
        id: RoomID, name: String?, isDirect: Bool, isEncrypted: Bool, membership: Membership, read: RoomReadCounts = .none,
        latestEvent: LatestEventRef? = nil, ownReadThrough: Date? = nil, ownReceiptEventID: EventID? = nil,
        isFavourite: Bool = false, preview: LatestMessagePreview? = nil,
        avatar: MediaRef? = nil, inviter: String? = nil, inviterID: UserID? = nil,
        successor: RoomSuccessor? = nil, isLowPriority: Bool = false, personPhoto: MediaRef? = nil
    ) {
        self.personPhoto = personPhoto
        self.isLowPriority = isLowPriority
        self.successor = successor
        self.inviter = inviter
        self.inviterID = inviterID
        self.avatar = avatar
        self.preview = preview
        self.isFavourite = isFavourite
        self.latestEvent = latestEvent
        self.ownReadThrough = ownReadThrough
        self.ownReceiptEventID = ownReceiptEventID
        self.read = read
        self.id = id
        self.name = name
        self.isDirect = isDirect
        self.isEncrypted = isEncrypted
        self.membership = membership
    }
}

/// One line of the newest message: its text (or a label such as "Photo") and who wrote it.
public struct LatestMessagePreview: Sendable, Equatable {
    public let text: String
    /// The sender's display name; `nil` when unknown.
    public let senderName: String?
    public let isOwn: Bool
    public let isReply: Bool
    /// The message explicitly mentions the signed-in user or the whole room via `m.mentions`.
    public let mentionsMe: Bool
    /// The text already says who did it ("Ann sent you 30 PTS"), so no name goes before it.
    public let isWholeSentence: Bool
    /// Set for a voice message: what finds its transcript.
    public let voice: VoiceAudioKey?
    /// Whether the message is confirmed by the server. Anything but `.sent` is the user's own and must look unconfirmed.
    public let sendState: SendState

    public init(
        text: String, senderName: String?, isOwn: Bool,
        isReply: Bool = false, mentionsMe: Bool = false, isWholeSentence: Bool = false,
        voice: VoiceAudioKey? = nil, sendState: SendState = .sent
    ) {
        self.sendState = sendState
        self.voice = voice
        self.isWholeSentence = isWholeSentence
        self.text = text
        self.senderName = senderName
        self.isOwn = isOwn
        self.isReply = isReply
        self.mentionsMe = mentionsMe
    }

    /// The same line about `words` instead of its label.
    public func saying(_ words: String) -> LatestMessagePreview {
        LatestMessagePreview(
            text: words, senderName: senderName, isOwn: isOwn, isReply: isReply, mentionsMe: mentionsMe,
            isWholeSentence: isWholeSentence, voice: voice, sendState: sendState)
    }

    /// The same line in another send state.
    public func sending(_ state: SendState) -> LatestMessagePreview {
        LatestMessagePreview(
            text: text, senderName: senderName, isOwn: isOwn, isReply: isReply, mentionsMe: mentionsMe,
            isWholeSentence: isWholeSentence, voice: voice, sendState: state)
    }

    /// The line a row shows: "You: …" / "You replied: …" for own messages, "Name: …" / "Name replied: …" / "Name mentioned you: …" in a group,
    /// and bare text (or "Replied: …" / "Mentioned you: …") in a direct chat.
    public func line(isDirect: Bool) -> String {
        if isWholeSentence { return text }
        let body = text
        if isOwn { return (isReply ? coreString("You replied: ") : coreString("You: ")) + body }
        let named = !isDirect ? senderName.flatMap { $0.isEmpty ? nil : $0 } : nil
        if mentionsMe { return (named.map { coreString("\($0) mentioned you: ") } ?? coreString("Mentioned you: ")) + body }
        if isReply { return (named.map { coreString("\($0) replied: ") } ?? coreString("Replied: ")) + body }
        if let named { return "\(named): \(body)" }
        return body
    }
}

public enum Membership: Sendable, Equatable {
    case joined, invited, knocked, left, banned
}

public enum RoomListFilter: Sendable, Equatable {
    case all, unread, people, rooms, favourites, invites
}

/// What a Focus (Do Not Disturb, Work, …) lets the chat list show. The person picks it in Settings → Focus; the
/// app maps it to the room-list filter while the Focus is on.
public enum FocusChats: String, Sendable, Equatable, CaseIterable {
    case people, rooms, favourites, unread

    public var listFilter: RoomListFilter {
        switch self {
        case .people: .people
        case .rooms: .rooms
        case .favourites: .favourites
        case .unread: .unread
        }
    }

    public var title: String {
        switch self {
        case .people: coreString("People")
        case .rooms: coreString("Rooms")
        case .favourites: coreString("Favourites")
        case .unread: coreString("Unread")
        }
    }
}

/// One change to the ordered room list (see `ListDiff`).
public typealias RoomListDiff = ListDiff<RoomSummary>

/// Applies room-list diffs to an array. Pure.
public enum RoomListReducer {
    /// Applies `diff` to `rooms`; throws `.internal(code: "ROOM_LIST_DIFF_OUT_OF_RANGE")` for a diff that
    /// doesn't fit, leaving `rooms` unchanged. The caller must resubscribe to get a `.reset`.
    public static func apply(_ diff: RoomListDiff, to rooms: inout [RoomSummary]) throws(HaloError) {
        do { try ListReducer.apply(diff, to: &rooms) } catch { throw .internal(code: "ROOM_LIST_DIFF_OUT_OF_RANGE") }
    }
}
