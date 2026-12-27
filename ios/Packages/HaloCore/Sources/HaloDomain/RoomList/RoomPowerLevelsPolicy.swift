import HaloFoundation

/// Editable action and room-info thresholds in `m.room.power_levels`.
public struct RoomPowerLevelThresholds: Sendable, Equatable {
    public var eventsDefault: Int64
    public var stateDefault: Int64
    public var invite: Int64
    public var kick: Int64
    public var ban: Int64
    public var redact: Int64
    public var roomName: Int64
    public var roomTopic: Int64
    public var roomAvatar: Int64
    public var roomCanonicalAlias: Int64
    public var roomHistoryVisibility: Int64
    public var roomPowerLevels: Int64
    public let usersDefault: Int64

    public init(
        eventsDefault: Int64 = 0,
        stateDefault: Int64 = 50,
        invite: Int64 = 0,
        kick: Int64 = 50,
        ban: Int64 = 50,
        redact: Int64 = 50,
        roomName: Int64 = 50,
        roomTopic: Int64 = 50,
        roomAvatar: Int64 = 50,
        roomCanonicalAlias: Int64 = 50,
        roomHistoryVisibility: Int64 = 50,
        roomPowerLevels: Int64 = 100,
        usersDefault: Int64 = 0
    ) {
        self.eventsDefault = eventsDefault
        self.stateDefault = stateDefault
        self.invite = invite
        self.kick = kick
        self.ban = ban
        self.redact = redact
        self.roomName = roomName
        self.roomTopic = roomTopic
        self.roomAvatar = roomAvatar
        self.roomCanonicalAlias = roomCanonicalAlias
        self.roomHistoryVisibility = roomHistoryVisibility
        self.roomPowerLevels = roomPowerLevels
        self.usersDefault = usersDefault
    }

    static var editableKeyPaths: [WritableKeyPath<RoomPowerLevelThresholds, Int64>] {
        [
            \.eventsDefault,
            \.stateDefault,
            \.invite,
            \.kick,
            \.ban,
            \.redact,
            \.roomName,
            \.roomTopic,
            \.roomAvatar,
            \.roomCanonicalAlias,
            \.roomHistoryVisibility,
            \.roomPowerLevels,
        ]
    }
}

/// Authorization rules for editing `m.room.power_levels` action and event thresholds.
/// Preserves Room v12 creator privileges (`.infinite` dominates every finite threshold).
public enum RoomPowerLevelsPolicy {
    public static func memberLevel(usersDefault: Int64) -> Int64 {
        usersDefault < 50 ? usersDefault : 0
    }

    public static func canEdit(current: Int64, ownPowerLevel: RoomPowerLevel) -> Bool {
        .level(current) <= ownPowerLevel
    }

    /// Standard role levels within the user's own power level, plus `current` when non-standard so it displays honestly.
    public static func selectableLevels(current: Int64, usersDefault: Int64, ownPowerLevel: RoomPowerLevel) -> [Int64] {
        var levels = Set([memberLevel(usersDefault: usersDefault), 50, 100].filter { .level($0) <= ownPowerLevel })
        levels.insert(current)
        return levels.sorted()
    }

    /// Throws `.forbidden` if any changed threshold is currently above `ownPowerLevel` or raised above `ownPowerLevel`.
    public static func validate(
        updating next: RoomPowerLevelThresholds,
        from old: RoomPowerLevelThresholds,
        ownPowerLevel: RoomPowerLevel
    ) throws(HaloError) {
        for keyPath in RoomPowerLevelThresholds.editableKeyPaths {
            let previous = old[keyPath: keyPath]
            let updated = next[keyPath: keyPath]
            guard updated != previous else { continue }
            guard canEdit(current: previous, ownPowerLevel: ownPowerLevel),
                  .level(updated) <= ownPowerLevel else {
                throw .forbidden
            }
        }
    }
}
