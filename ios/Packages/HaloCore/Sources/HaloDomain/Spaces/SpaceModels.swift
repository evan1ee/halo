import Foundation
import HaloFoundation

/// The current user's membership state in a Matrix Space or child room.
public enum SpaceMembership: String, Sendable, Equatable, Hashable {
    case joined
    case invited
    case knocked
    case left
    case banned
    case unknown
}

/// The join rule reported for a Space or child room in `/hierarchy`.
public enum SpaceJoinRule: String, Sendable, Equatable, Hashable {
    case `public`
    case knock
    case invite
    case restricted
    case knockRestricted
    case `private`
    case unknown
}

/// Truthful permission flags for managing a Matrix Space. Defaults to `.none` so UI never guesses permissions.
public struct SpaceCapabilities: Sendable, Equatable {
    public let canEditName: Bool
    public let canEditTopic: Bool
    public let canEditAvatar: Bool
    public let canInvite: Bool
    public let canManageChildren: Bool

    public init(
        canEditName: Bool = false,
        canEditTopic: Bool = false,
        canEditAvatar: Bool = false,
        canInvite: Bool = false,
        canManageChildren: Bool = false
    ) {
        self.canEditName = canEditName
        self.canEditTopic = canEditTopic
        self.canEditAvatar = canEditAvatar
        self.canInvite = canInvite
        self.canManageChildren = canManageChildren
    }

    public static let none = SpaceCapabilities()
}

/// Summary of a joined or invited Matrix Space (`m.space`). Spaces are containers, never chat message targets.
public struct SpaceSummary: Sendable, Equatable, Identifiable {
    public let id: RoomID
    public let name: String
    public let topic: String?
    public let avatar: MediaRef?
    public let canonicalAlias: String?
    public let membership: SpaceMembership
    public let memberCount: Int
    public let childRoomIDs: Set<RoomID>
    public let subSpaceIDs: Set<RoomID>
    public let isTopLevel: Bool
    public let canManageChildren: Bool
    public let capabilities: SpaceCapabilities
    public let inviter: String?

    public init(
        id: RoomID,
        name: String,
        topic: String? = nil,
        avatar: MediaRef? = nil,
        canonicalAlias: String? = nil,
        membership: SpaceMembership = .joined,
        memberCount: Int = 0,
        childRoomIDs: Set<RoomID> = [],
        subSpaceIDs: Set<RoomID> = [],
        isTopLevel: Bool = true,
        canManageChildren: Bool = false,
        capabilities: SpaceCapabilities? = nil,
        inviter: String? = nil
    ) {
        self.id = id
        self.name = name
        self.topic = topic
        self.avatar = avatar
        self.canonicalAlias = canonicalAlias
        self.membership = membership
        self.memberCount = memberCount
        self.childRoomIDs = childRoomIDs
        self.subSpaceIDs = subSpaceIDs
        self.isTopLevel = isTopLevel
        let resolvedCapabilities = capabilities ?? SpaceCapabilities(canManageChildren: canManageChildren)
        self.capabilities = resolvedCapabilities
        self.canManageChildren = canManageChildren || resolvedCapabilities.canManageChildren
        self.inviter = inviter
    }
}

/// A room or sub-space returned by `GET /_matrix/client/v1/rooms/{roomId}/hierarchy`.
public struct SpaceHierarchyItem: Sendable, Equatable, Identifiable {
    public let id: RoomID
    public let name: String
    public let topic: String?
    public let avatar: MediaRef?
    public let canonicalAlias: String?
    public let isSpace: Bool
    public let isSuggested: Bool
    public let membership: SpaceMembership
    public let memberCount: Int
    public let joinRule: SpaceJoinRule
    public let via: [String]
    public let childrenCount: Int
    public let order: String?

    public init(
        id: RoomID,
        name: String,
        topic: String? = nil,
        avatar: MediaRef? = nil,
        canonicalAlias: String? = nil,
        isSpace: Bool = false,
        isSuggested: Bool = false,
        membership: SpaceMembership = .unknown,
        memberCount: Int = 0,
        joinRule: SpaceJoinRule = .unknown,
        via: [String] = [],
        childrenCount: Int = 0,
        order: String? = nil
    ) {
        self.id = id
        self.name = name
        self.topic = topic
        self.avatar = avatar
        self.canonicalAlias = canonicalAlias
        self.isSpace = isSpace
        self.isSuggested = isSuggested
        self.membership = membership
        self.memberCount = memberCount
        self.joinRule = joinRule
        self.via = via
        self.childrenCount = childrenCount
        self.order = order
    }
}

/// One page of a Space's hierarchy listing.
public struct SpaceHierarchyPage: Sendable, Equatable {
    public let spaceID: RoomID
    public let items: [SpaceHierarchyItem]
    public let nextBatch: String?

    public init(spaceID: RoomID, items: [SpaceHierarchyItem], nextBatch: String? = nil) {
        self.spaceID = spaceID
        self.items = items
        self.nextBatch = nextBatch
    }
}

/// Aggregate unread indicator for a Space, computed strictly from `ReadStatePolicy` / `BadgeCalculator`.
public struct SpaceUnreadIndicator: Sendable, Equatable {
    public let attentionCount: Int
    public let hasQuietUnread: Bool

    public init(attentionCount: Int, hasQuietUnread: Bool) {
        self.attentionCount = attentionCount
        self.hasQuietUnread = hasQuietUnread
    }

    public var hasAnyUnread: Bool { attentionCount > 0 || hasQuietUnread }
}

/// Pure graph traversal, filtering, sorting, and unread aggregation rules for Matrix Spaces.
public enum SpacePolicy {
    /// Cycle-safe traversal returning all descendant non-space room IDs under `spaceID`.
    public static func descendantRoomIDs(for spaceID: RoomID, spacesByID: [RoomID: SpaceSummary]) -> Set<RoomID> {
        var visitedSpaces: Set<RoomID> = []
        var queue: [RoomID] = [spaceID]
        var rooms: Set<RoomID> = []

        while let current = queue.popLast() {
            guard visitedSpaces.insert(current).inserted,
                  let space = spacesByID[current] else { continue }
            for roomID in space.childRoomIDs where spacesByID[roomID] == nil {
                rooms.insert(roomID)
            }
            for subSpaceID in space.subSpaceIDs where !visitedSpaces.contains(subSpaceID) {
                queue.append(subSpaceID)
            }
        }
        return rooms
    }

    /// Returns `nil` when viewing "All Chats" (`selectedSpace == nil`), otherwise the deduplicated descendant room IDs.
    public static func filteredRoomIDs(selectedSpace: RoomID?, spacesByID: [RoomID: SpaceSummary]) -> Set<RoomID>? {
        guard let selectedSpace else { return nil }
        return descendantRoomIDs(for: selectedSpace, spacesByID: spacesByID)
    }

    /// Computes a Space's unread indicator strictly via `BadgeCalculator` over deduplicated descendant non-space rooms.
    public static func unreadIndicator(
        for spaceID: RoomID,
        spacesByID: [RoomID: SpaceSummary],
        roomStates: [RoomID: RoomReadState],
        lowPriority: Set<RoomID> = []
    ) -> SpaceUnreadIndicator {
        let descendants = descendantRoomIDs(for: spaceID, spacesByID: spacesByID)
        let matchedStates = descendants.compactMap { roomStates[$0] }
        let attentionCounts = BadgeCalculator.attentionCounts(evaluated: matchedStates, lowPriority: lowPriority)
        let totalAttention = BadgeCalculator.total(attentionCounts)
        let hasQuietUnread = matchedStates.contains { state in
            !lowPriority.contains(state.roomID) && state.hasUnread && !state.attention
        }
        return SpaceUnreadIndicator(attentionCount: totalAttention, hasQuietUnread: hasQuietUnread)
    }

    /// Orders hierarchy entries by `order` (lexicographical, non-nil first), then `isSuggested`, then `isSpace`, then name.
    public static func sortHierarchyItems(_ items: [SpaceHierarchyItem]) -> [SpaceHierarchyItem] {
        items.sorted { lhs, rhs in
            switch (lhs.order, rhs.order) {
            case (let l?, let r?) where l != r:
                return l < r
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            default:
                break
            }
            if lhs.isSuggested != rhs.isSuggested {
                return lhs.isSuggested && !rhs.isSuggested
            }
            if lhs.isSpace != rhs.isSpace {
                return lhs.isSpace && !rhs.isSpace
            }
            let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id.rawValue < rhs.id.rawValue
        }
    }
}
