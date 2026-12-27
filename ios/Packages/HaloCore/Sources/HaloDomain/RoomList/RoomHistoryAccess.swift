import Foundation

/// What new members may see of the messages from before (`m.room.history_visibility`).
public enum RoomHistoryAccess: Sendable, Hashable {
    /// `shared`.
    case everything
    case sinceInvited
    case sinceJoined
    /// People who never joined can read along (`world_readable`). Halo shows it and doesn't offer it.
    case anyoneEvenOutside
    case unknown(String?)

    public static let offered: [RoomHistoryAccess] = [.everything, .sinceInvited, .sinceJoined]

    public var isOffered: Bool { Self.offered.contains(self) }

    /// - Parameter content: the event's content; `nil` when the room has none, which the specification treats as `shared`.
    public init(content: [String: Any]?) {
        guard let content else { self = .everything; return }
        let visibility = content["history_visibility"] as? String
        switch visibility {
        case "shared": self = .everything
        case "invited": self = .sinceInvited
        case "joined": self = .sinceJoined
        case "world_readable": self = .anyoneEvenOutside
        default: self = .unknown(visibility)
        }
    }
}
