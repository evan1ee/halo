import Foundation
import HaloFoundation

/// The addresses (aliases) of a room, the main one first, then the ones it announces, then those that only exist on the user's server.
public struct RoomAddresses: Sendable, Equatable {
    public struct Entry: Sendable, Equatable, Identifiable {
        public let alias: RoomAlias
        public let isMain: Bool
        /// Named in the room itself (`m.room.canonical_alias`), so every member's app shows it.
        public let isAnnounced: Bool
        public var id: String { alias.rawValue }

        public init(alias: RoomAlias, isMain: Bool, isAnnounced: Bool) {
            self.alias = alias
            self.isMain = isMain
            self.isAnnounced = isAnnounced
        }
    }

    public let entries: [Entry]
    public var main: RoomAlias? { entries.first { $0.isMain }?.alias }

    public init(main: RoomAlias?, others: [RoomAlias] = [], onOwnServer: [RoomAlias] = []) {
        var seen: Set<RoomAlias> = [], entries: [Entry] = []
        func add(_ alias: RoomAlias, isMain: Bool, isAnnounced: Bool) {
            if seen.insert(alias).inserted { entries.append(Entry(alias: alias, isMain: isMain, isAnnounced: isAnnounced)) }
        }
        if let main { add(main, isMain: true, isAnnounced: true) }
        for alias in others { add(alias, isMain: false, isAnnounced: true) }
        for alias in onOwnServer.sorted(by: { $0.rawValue < $1.rawValue }) { add(alias, isMain: false, isAnnounced: false) }
        self.entries = entries
    }

    /// The address meant by what somebody typed: the part before the colon, or a whole address. New addresses can only be made on
    /// the user's own server.
    public static func alias(typed text: String, server: String) throws(HaloError) -> RoomAlias {
        var name = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if name.first == "#" { name.removeFirst() }
        if let colon = name.firstIndex(of: ":") {
            guard name[name.index(after: colon)...] == server else { throw .invalidInput("ADDRESS_OTHER_SERVER") }
            name = name[..<colon]
        }
        guard !name.isEmpty, !name.contains(where: { $0.isWhitespace || $0 == "#" }), !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
        else { throw .invalidInput("ADDRESS_INVALID") }
        do { return try RoomAlias("#\(name):\(server)") } catch { throw .invalidInput("ADDRESS_INVALID") }
    }
}
