import Foundation
import HaloFoundation

/// What the room info sheet shows.
public struct RoomDetails: Sendable, Equatable {
    public let id: RoomID
    public let name: String?
    public let topic: String?
    public let isDirect: Bool
    public let isEncrypted: Bool
    public let joinedMemberCount: Int
    public let notificationMode: RoomNotificationChoice
    /// The user may change the name and topic (power levels).
    public let canEditDetails: Bool
    public let canInvite: Bool
    /// Live moderation permissions for removing, banning, and unbanning members.
    public let moderation: RoomModerationPermissions
    /// The room's own avatar, the one "Remove photo" removes; usually `nil` in a direct chat.
    public let avatar: MediaRef?
    /// The other person's photo in a direct chat (`RoomSummary.personPhoto`).
    public let personPhoto: MediaRef?
    /// Replacement room announced by `m.room.tombstone`, if this room has been upgraded.
    public let successor: RoomSuccessor?
    public let membership: Membership
    /// Matrix room version (e.g. `"10"`, `"11"`, `"12"`), if reported by the SDK.
    public let roomVersion: String?

    public init(
        id: RoomID, name: String?, topic: String?, isDirect: Bool, isEncrypted: Bool, joinedMemberCount: Int, notificationMode: RoomNotificationChoice,
        canEditDetails: Bool = false, canInvite: Bool = false, moderation: RoomModerationPermissions = .none, avatar: MediaRef? = nil,
        successor: RoomSuccessor? = nil, membership: Membership = .joined, roomVersion: String? = nil, personPhoto: MediaRef? = nil
    ) {
        self.personPhoto = personPhoto
        self.successor = successor
        self.membership = membership
        self.roomVersion = roomVersion
        self.avatar = avatar
        self.canEditDetails = canEditDetails
        self.canInvite = canInvite
        self.moderation = moderation
        self.id = id
        self.name = name
        self.topic = topic
        self.isDirect = isDirect
        self.isEncrypted = isEncrypted
        self.joinedMemberCount = joinedMemberCount
        self.notificationMode = notificationMode
    }
}

extension RoomDetails {
    /// The picture the page shows, chosen as in the chat list (`RoomSummary.listAvatar`).
    public var shownAvatar: MediaRef? { avatar ?? (membership == .joined ? personPhoto : nil) }

    public func with(notificationMode: RoomNotificationChoice) -> RoomDetails {
        RoomDetails(id: id, name: name, topic: topic, isDirect: isDirect, isEncrypted: isEncrypted, joinedMemberCount: joinedMemberCount, notificationMode: notificationMode, canEditDetails: canEditDetails, canInvite: canInvite, moderation: moderation, avatar: avatar, successor: successor, membership: membership, roomVersion: roomVersion, personPhoto: personPhoto)
    }

    public func with(name: String?, topic: String?) -> RoomDetails {
        RoomDetails(id: id, name: name, topic: topic, isDirect: isDirect, isEncrypted: isEncrypted, joinedMemberCount: joinedMemberCount, notificationMode: notificationMode, canEditDetails: canEditDetails, canInvite: canInvite, moderation: moderation, avatar: avatar, successor: successor, membership: membership, roomVersion: roomVersion, personPhoto: personPhoto)
    }

    public func with(avatar: MediaRef?) -> RoomDetails {
        RoomDetails(id: id, name: name, topic: topic, isDirect: isDirect, isEncrypted: isEncrypted, joinedMemberCount: joinedMemberCount, notificationMode: notificationMode, canEditDetails: canEditDetails, canInvite: canInvite, moderation: moderation, avatar: avatar, successor: successor, membership: membership, roomVersion: roomVersion, personPhoto: personPhoto)
    }
}

public enum RoomNotificationChoice: Sendable, Equatable, CaseIterable {
    case allMessages, mentionsAndKeywords, mute
}

/// A joined, invited, or banned member.
public struct RoomMemberInfo: Sendable, Equatable, Identifiable {
    public var id: String { userID }
    /// The raw Matrix user ID, shown to the user in the members list only; never logged.
    public let userID: String
    public let displayName: String?
    public let role: RoomMemberRole
    public let powerLevel: RoomPowerLevel
    public let isInvited: Bool
    public let isBanned: Bool
    public let banReason: String?
    public let isMe: Bool
    public let avatar: MediaRef?

    public init(
        userID: String, displayName: String?, role: RoomMemberRole, powerLevel: RoomPowerLevel = .level(0),
        isInvited: Bool = false, isBanned: Bool = false, banReason: String? = nil, isMe: Bool = false, avatar: MediaRef? = nil
    ) {
        self.avatar = avatar
        self.isMe = isMe
        self.userID = userID
        self.displayName = displayName
        self.role = role
        self.powerLevel = powerLevel
        self.isInvited = isInvited
        self.isBanned = isBanned
        self.banReason = banReason
    }

    /// The name to show: the display name, else the user ID.
    public var title: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return userID
    }
}

/// Power-level badge of a member.
public enum RoomMemberRole: Sendable, Equatable {
    case administrator, moderator, user
}

/// What an invitation shows before it is accepted: the room's public face.
public struct RoomInvitePreview: Sendable, Equatable {
    public let name: String?
    public let topic: String?
    /// Joined members; `nil` when unknown (an invited room's local state often has no count, and an invited room is never empty).
    public let memberCount: Int?
    public let avatar: MediaRef?

    public init(name: String?, topic: String?, memberCount: Int?, avatar: MediaRef? = nil) {
        self.name = name
        self.topic = topic
        self.memberCount = memberCount
        self.avatar = avatar
    }
}

/// One media item (image, video, audio or file) in a room's media gallery.
public struct RoomMediaItem: Sendable, Equatable, Identifiable {
    public let eventID: EventID
    public let senderName: String
    public let timestamp: Date
    public let attachment: MediaAttachment

    public var id: String { eventID.rawValue }

    public init(eventID: EventID, senderName: String, timestamp: Date, attachment: MediaAttachment) {
        self.eventID = eventID
        self.senderName = senderName
        self.timestamp = timestamp
        self.attachment = attachment
    }
}

/// One page of media items from a room's gallery.
public struct MediaGalleryPage: Sendable, Equatable {
    public let items: [RoomMediaItem]
    /// `true` when older media items may still be available via another `nextPage(limit:)` call.
    public let hasMore: Bool

    public init(items: [RoomMediaItem], hasMore: Bool) {
        self.items = items
        self.hasMore = hasMore
    }
}
