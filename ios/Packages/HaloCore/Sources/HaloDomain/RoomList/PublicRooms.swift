import Foundation
import HaloFoundation

/// One room listed in a homeserver's public room directory (`POST /_matrix/client/v3/publicRooms`).
public struct PublicRoomSummary: Sendable, Equatable, Identifiable {
    public let id: RoomID
    public let name: String?
    public let topic: String?
    public let canonicalAlias: String?
    public let memberCount: Int
    public let avatar: MediaRef?
    public let joinRule: RoomJoinRule
    public let worldReadable: Bool
    public let guestCanJoin: Bool
    public let roomType: String?

    public init(
        id: RoomID,
        name: String? = nil,
        topic: String? = nil,
        canonicalAlias: String? = nil,
        memberCount: Int = 0,
        avatar: MediaRef? = nil,
        joinRule: RoomJoinRule = .anyone,
        worldReadable: Bool = false,
        guestCanJoin: Bool = false,
        roomType: String? = nil
    ) {
        self.id = id
        self.name = name
        self.topic = topic
        self.canonicalAlias = canonicalAlias
        self.memberCount = memberCount
        self.avatar = avatar
        self.joinRule = joinRule
        self.worldReadable = worldReadable
        self.guestCanJoin = guestCanJoin
        self.roomType = roomType
    }

    public var title: String {
        if let name, !name.isEmpty { return name }
        if let canonicalAlias, !canonicalAlias.isEmpty { return canonicalAlias }
        return id.rawValue
    }

    public var previewAddress: String {
        if let canonicalAlias, !canonicalAlias.isEmpty { return canonicalAlias }
        return id.rawValue
    }
}

/// Filter, server, and pagination parameters for listing public rooms.
public struct PublicRoomsQuery: Sendable, Equatable {
    public let searchTerm: String
    public let server: String?
    public let since: String?
    public let limit: Int

    public init(searchTerm: String = "", server: String? = nil, since: String? = nil, limit: Int = 25) {
        self.searchTerm = searchTerm
        self.server = server
        self.since = since
        self.limit = limit
    }

    /// Validates an optional federated homeserver name (for example `matrix.org` or `hs.example:8448`).
    public static func validatedServer(_ raw: String?) throws(HaloError) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let forbidden: Set<Character> = ["/", "?", "#", "@"]
        guard !trimmed.contains(where: { $0.isWhitespace || forbidden.contains($0) }),
              !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw .invalidInput("SERVER_NAME")
        }
        return trimmed
    }
}

/// One page returned from the public room directory.
public struct PublicRoomsPage: Sendable, Equatable {
    public let rooms: [PublicRoomSummary]
    public let nextBatch: String?
    public let totalEstimate: Int?

    public init(rooms: [PublicRoomSummary], nextBatch: String? = nil, totalEstimate: Int? = nil) {
        self.rooms = rooms
        self.nextBatch = nextBatch
        self.totalEstimate = totalEstimate
    }
}
