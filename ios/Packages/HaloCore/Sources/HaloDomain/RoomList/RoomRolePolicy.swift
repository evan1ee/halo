import HaloFoundation

/// Which roles may be given to a member, following the authorization rules of `m.room.power_levels`: nobody gives more than they
/// have, and nobody changes somebody at or above their own level. Lowering oneself is the one exception.
public enum RoomRolePolicy {
    /// What has to be said before a change, because the person making it can't take it back.
    public enum Warning: Sendable, Equatable {
        /// The member gets the user's own level and is out of their reach from then on.
        case sameLevelAsYou
        case lowersYourself
        /// Nobody is left who could manage the room.
        case lastAdministrator
    }

    public struct Choice: Sendable, Equatable, Identifiable {
        public let role: RoomMemberRole
        public let level: Int64
        public let isCurrent: Bool
        public let warning: Warning?
        public var id: Int64 { level }

        public init(role: RoomMemberRole, level: Int64, isCurrent: Bool, warning: Warning? = nil) {
            self.role = role
            self.level = level
            self.isCurrent = isCurrent
            self.warning = warning
        }
    }

    /// The level that stands for `role`. An ordinary member has the room's default, unless that default is itself a moderator's level.
    public static func level(for role: RoomMemberRole, usersDefault: Int64) -> Int64 {
        switch role {
        case .administrator: 100
        case .moderator: 50
        case .user: usersDefault < 50 ? usersDefault : 0
        }
    }

    /// The roles to offer for `member`, highest first; empty when nothing about their role can be changed. A member whose level
    /// is none of the three has no current choice.
    public static func choices(for member: RoomMemberInfo, state: RoomAdminState, isOnlyAdministrator: Bool) -> [Choice] {
        // A creator's level (room version 12) isn't in the power levels, so nobody can change it.
        guard state.canChangeRoles, !member.isBanned, case .level = member.powerLevel else { return [] }
        guard member.isMe || member.powerLevel < state.ownPowerLevel else { return [] }
        let choices = [RoomMemberRole.administrator, .moderator, .user].compactMap { role -> Choice? in
            let level = level(for: role, usersDefault: state.usersDefault)
            guard .level(level) <= state.ownPowerLevel else { return nil }
            let isCurrent = member.powerLevel == .level(level)
            let warning: Warning? = if isCurrent { nil }
                else if member.isMe { isOnlyAdministrator ? .lastAdministrator : .lowersYourself }
                else if .level(level) == state.ownPowerLevel { .sameLevelAsYou } else { nil }
            return Choice(role: role, level: level, isCurrent: isCurrent, warning: warning)
        }
        return choices.contains { !$0.isCurrent } ? choices : []
    }

    /// Whether the user is the only joined administrator. Members who are only invited can't manage anything yet.
    public static func isOnlyAdministrator(among members: [RoomMemberInfo]) -> Bool {
        let administrators = members.filter { $0.role == .administrator && !$0.isInvited && !$0.isBanned }
        return administrators.count == 1 && administrators[0].isMe
    }
}
