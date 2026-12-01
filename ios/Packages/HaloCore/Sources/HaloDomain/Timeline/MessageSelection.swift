import HaloFoundation

/// What the signed-in user may redact (delete for everyone) in one room, from `m.room.power_levels` (MESSAGING FR-11, M20-16).
public struct RedactionPermissions: Sendable, Equatable {
    public let canRedactOwn: Bool
    public let canRedactOther: Bool

    /// The user's own messages only: the answer when the levels can't be read (the server still has the last word).
    public static let ownOnly = RedactionPermissions(canRedactOwn: true, canRedactOther: false)

    public init(canRedactOwn: Bool, canRedactOther: Bool) {
        self.canRedactOwn = canRedactOwn
        self.canRedactOther = canRedactOther
    }

    /// Whether a message may be deleted: own messages need `canRedactOwn`, everyone else's `canRedactOther`.
    public func allowsDeleting(isOwn: Bool) -> Bool { isOwn ? canRedactOwn : canRedactOther }
}

/// Pure rules for selecting several messages at once (MESSAGING FR-11, M20-16).
public enum MessageSelectionPolicy {
    /// The most messages one selection holds: a batch of redactions or forwards stays quick and its report readable.
    public static let limit = 50

    /// Whether one more message may be added to a selection of `count`.
    public static func canAdd(toCount count: Int) -> Bool { count < limit }
}
