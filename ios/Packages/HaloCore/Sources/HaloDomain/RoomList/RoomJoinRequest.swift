import Foundation
import HaloFoundation

/// Somebody's open request to join a room (`m.room.member` with membership `knock`).
public struct RoomJoinRequest: Sendable, Equatable, Identifiable {
    /// The event of this request: asking again after an answer makes a new one.
    public let id: EventID
    public let user: UserID
    public let displayName: String?
    public let avatar: MediaRef?
    public let reason: String?
    public let date: Date?

    public init(id: EventID, user: UserID, displayName: String? = nil, avatar: MediaRef? = nil, reason: String? = nil, date: Date? = nil) {
        self.id = id
        self.user = user
        self.displayName = displayName
        self.avatar = avatar
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.reason = trimmed?.isEmpty == false ? trimmed : nil
        self.date = date
    }

    public var title: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return user.rawValue
    }
}

/// Which answers to a request to join may be offered. Approving is an invitation and declining is a removal, so each needs that level.
public struct RoomJoinRequestAnswers: Sendable, Equatable {
    public let canApprove: Bool
    public let canDecline: Bool

    public static let none = RoomJoinRequestAnswers(canApprove: false, canDecline: false)

    public var isEmpty: Bool { !canApprove && !canDecline }

    public init(canApprove: Bool, canDecline: Bool) {
        self.canApprove = canApprove
        self.canDecline = canDecline
    }

    public init(_ state: RoomAdminState) {
        self.init(canApprove: state.canInvite, canDecline: state.canRemove)
    }
}
