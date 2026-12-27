import Foundation
import HaloFoundation

/// Who can join a room (`m.room.join_rules`), as its administrators see it.
public enum RoomJoinRule: Sendable, Hashable {
    case inviteOnly
    case askToJoin
    case anyone
    /// Members of certain Spaces or rooms can join; with `canAsk`, others may ask to. Halo shows it and can't set it.
    case members(of: Set<String>, canAsk: Bool)
    /// A rule Halo doesn't know, by its Matrix name.
    case unknown(String?)

    /// The rules Halo can set.
    public static let offered: [RoomJoinRule] = [.inviteOnly, .askToJoin, .anyone]

    public var isOffered: Bool { Self.offered.contains(self) }

    /// - Parameter content: the event's content; `nil` when the room has none, which the specification treats as invite only.
    public init(content: [String: Any]?) {
        guard let content else { self = .inviteOnly; return }
        let rooms = Set((content["allow"] as? [[String: Any]] ?? []).compactMap { $0["room_id"] as? String })
        let rule = content["join_rule"] as? String
        switch rule {
        case "invite": self = .inviteOnly
        case "knock": self = .askToJoin
        case "public": self = .anyone
        case "restricted": self = .members(of: rooms, canAsk: false)
        case "knock_restricted": self = .members(of: rooms, canAsk: true)
        default: self = .unknown(rule)
        }
    }

    /// Whether people can ask to join a room of this version. Older servers and clients ignore the rule there, so nobody could;
    /// a version that isn't a number can't be judged.
    public static func supportsRequests(roomVersion: String?) -> Bool {
        guard let version = roomVersion.flatMap(Int.init) else { return false }
        return version >= 7
    }
}
