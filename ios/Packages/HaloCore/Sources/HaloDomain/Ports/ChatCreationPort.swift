import Foundation
import HaloFoundation

/// Whether a newly created room is private (invite-only, hidden) or public (listed/joinable).
public enum RoomCreationVisibility: String, Sendable, Equatable, CaseIterable, Hashable {
    case privateRoom
    case publicRoom
}

/// Options for creating a group room. Direct chats and Saved Messages always stay private and encrypted.
public struct RoomCreationOptions: Sendable, Equatable {
    public let name: String
    public let topic: String?
    public let invite: [UserID]
    public let visibility: RoomCreationVisibility
    public let isEncrypted: Bool
    /// Optional localpart for a public room's canonical alias (for example `halo` for `#halo:server`).
    public let localAlias: String?

    public init(
        name: String,
        topic: String? = nil,
        invite: [UserID] = [],
        visibility: RoomCreationVisibility = .privateRoom,
        isEncrypted: Bool = true,
        localAlias: String? = nil
    ) {
        self.name = name
        self.topic = topic
        self.invite = invite
        self.visibility = visibility
        self.isEncrypted = isEncrypted
        self.localAlias = localAlias
    }

    /// Validates an optional alias localpart (strips a single leading `#`, rejects empty/whitespace/`:`/`#`/controls).
    public static func validatedLocalAlias(_ raw: String?) throws(HaloError) -> String? {
        guard let raw else { return nil }
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("#") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace || $0 == ":" || $0 == "#" }),
              !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw .invalidInput("ADDRESS_INVALID")
        }
        return trimmed
    }
}

/// A user found by the directory search.
public struct UserSummary: Sendable, Equatable, Identifiable {
    public let id: UserID
    public let displayName: String?
    public let avatar: MediaRef?

    public init(id: UserID, displayName: String?, avatar: MediaRef? = nil) {
        self.avatar = avatar
        self.id = id
        self.displayName = displayName
    }

    /// The name to show: the display name, else the user ID.
    public var title: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return id.rawValue
    }
}

/// Starting conversations. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol ChatCreationPort: Sendable {
    /// Users matching `term` in the server's user directory. An empty term gives no results.
    func searchUsers(_ term: String, limit: Int) async throws(HaloError) -> [UserSummary]

    /// The people the user has a direct chat with, the most recently active first. Read from this device; nothing is sent.
    func recentPeople(limit: Int) async throws(HaloError) -> [UserSummary]

    /// The existing direct chat with `user`, or a new encrypted one with an invitation. Never creates a second chat with the same user.
    func startDirectChat(with user: UserID) async throws(HaloError) -> RoomID

    /// A new private, encrypted room that invites `invite`.
    func createRoom(name: String, invite: [UserID]) async throws(HaloError) -> RoomID

    /// A new room configured with explicit visibility, encryption, and optional public alias.
    func createRoom(_ options: RoomCreationOptions) async throws(HaloError) -> RoomID

    /// Returns the user's private encrypted Saved Messages room (stored in `one.mbm.halo.saved_room` account data),
    /// creating it once if none exists or if the previously recorded room was left.
    func openOrCreateSavedRoom() async throws(HaloError) -> RoomID

    /// Joins an existing room by Matrix room alias (`#room:server`) or room ID (`!room:server`).
    func joinRoom(_ idOrAlias: String) async throws(HaloError) -> RoomID
}

extension ChatCreationPort {
    public func recentPeople(limit: Int) async throws(HaloError) -> [UserSummary] { [] }

    public func createRoom(_ options: RoomCreationOptions) async throws(HaloError) -> RoomID {
        try await createRoom(name: options.name, invite: options.invite)
    }

    public func openOrCreateSavedRoom() async throws(HaloError) -> RoomID {
        try await createRoom(name: "Saved Messages", invite: [])  // l10n:exempt: room name stored on the server
    }

    public func joinRoom(_ idOrAlias: String) async throws(HaloError) -> RoomID {
        throw .unsupported("JOIN_ROOM")
    }
}
