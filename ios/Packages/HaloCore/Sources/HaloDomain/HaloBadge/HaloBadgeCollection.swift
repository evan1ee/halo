import Foundation
import HaloFoundation

/// Who is looking. Admin = can send `one.mbm.halo.badge.anchor` in the room now (fail-closed when unknown).
public struct HaloBadgeViewer: Sendable, Hashable {
    public let user: UserID
    public let isAdmin: Bool

    public init(user: UserID, isAdmin: Bool) {
        self.user = user
        self.isAdmin = isAdmin
    }
}

public enum HaloBadgeSort: String, Sendable, CaseIterable {
    case newest, oldest
}

/// A recipient's accepted badges in one room, split by whether they are still a member.
public struct HaloBadgeShelf: Sendable, Equatable {
    /// Honors of the current membership.
    public let current: [HaloBadgeGrant]
    /// Accepted while a member, kept after leaving; never shown as current honors.
    public let pastMembership: [HaloBadgeGrant]

    public var count: Int { current.count }
    public static let empty = HaloBadgeShelf(current: [], pastMembership: [])
}

/// Why a member can or can't be picked for an award.
public enum HaloBadgeEligibility: Sendable, Equatable {
    case eligible
    /// Already holds an active (pending or accepted) copy of this badge.
    case alreadyHolds
    case notMember
    /// The issuer: Halo never offers self-awards (an admin could still send one with another client; readers mark it).
    case issuer
    case badgeArchived
}

/// Collection, pending and history queries over a reduced room (docs/badge/DESIGN.md §7, §10). Pure.
public enum HaloBadgeCollection {
    /// What `viewer` may see (D3): admins see every grant; anyone else sees their own grants and other members' accepted badges,
    /// without the recognition message. This is UI policy, not cryptography: every member's client can decrypt the room.
    public static func visible(_ state: HaloBadgeRoomState, to viewer: HaloBadgeViewer) -> [HaloBadgeGrant] {
        if viewer.isAdmin { return state.grants }
        return state.grants.compactMap { grant in
            if grant.recipient == viewer.user { return grant }
            guard grant.status == .accepted else { return nil }
            var redacted = grant
            redacted.message = nil
            return redacted
        }
    }

    public static func shelf(of user: UserID, in grants: [HaloBadgeGrant], isMember: Bool, sort: HaloBadgeSort = .newest,
                             badge: String? = nil) -> HaloBadgeShelf {
        let accepted = sorted(grants.filter { $0.recipient == user && $0.status == .accepted && (badge == nil || $0.badgeID == badge) }, by: sort)
        return isMember ? HaloBadgeShelf(current: accepted, pastMembership: []) : HaloBadgeShelf(current: [], pastMembership: accepted)
    }

    /// Awards waiting for `user`'s answer, newest first. Never expire.
    public static func pending(for user: UserID, in grants: [HaloBadgeGrant]) -> [HaloBadgeGrant] {
        sorted(grants.filter { $0.recipient == user && $0.status == .pending }, by: .newest)
    }

    /// Every grant of one badge, newest first: the badge's award history.
    public static func history(of badgeID: String, in grants: [HaloBadgeGrant]) -> [HaloBadgeGrant] {
        sorted(grants.filter { $0.badgeID == badgeID }, by: .newest)
    }

    /// The badges management lists: active first, then archived, each by name.
    public static func managed(_ state: HaloBadgeRoomState) -> [HaloBadgeRecord] {
        state.badges.values.sorted { lhs, rhs in
            if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
            let order = lhs.current.definition.name.localizedStandardCompare(rhs.current.definition.name)
            return order == .orderedSame ? lhs.badgeID < rhs.badgeID : order == .orderedAscending
        }
    }

    public static func eligibility(of candidate: UserID, for badgeID: String, in state: HaloBadgeRoomState, members: Set<UserID>,
                                   issuer: UserID) -> HaloBadgeEligibility {
        if state.badges[badgeID]?.isArchived != false { return .badgeArchived }
        if candidate == issuer { return .issuer }
        if !members.contains(candidate) { return .notMember }
        if state.grants.contains(where: { $0.badgeID == badgeID && $0.recipient == candidate && $0.status.isActive }) { return .alreadyHolds }
        return .eligible
    }

    private static func sorted(_ grants: [HaloBadgeGrant], by sort: HaloBadgeSort) -> [HaloBadgeGrant] {
        grants.sorted { lhs, rhs in
            if lhs.issuedAt != rhs.issuedAt { return sort == .newest ? lhs.issuedAt > rhs.issuedAt : lhs.issuedAt < rhs.issuedAt }
            return lhs.id < rhs.id
        }
    }
}
