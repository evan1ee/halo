import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// "New chat": search the directory, start a direct chat or create a private room.
@MainActor @Observable
public final class NewChatViewModel: Identifiable {
    public private(set) var results: [UserSummary] = []
    public private(set) var isWorking = false
    public private(set) var errorText: String?
    /// Matrix IDs the user typed in full are offered even when the directory doesn't list them.
    public var query = "" {
        didSet {
            guard query != oldValue else { return }
            searchTask?.cancel()
            searchFailed = false
            if trimmedQuery.isEmpty {
                results = []
                answeredTerm = nil
                errorText = nil
                return
            }
            searchTask = Task { await search() }
        }
    }
    public var roomName = ""
    /// Room alias (`#room:server`) or room ID (`!id:server`) for joining an existing room.
    public var roomAddress = ""
    public var roomVisibility: RoomCreationVisibility = .privateRoom
    public var roomIsEncrypted = true
    public var roomLocalAlias = ""
    public private(set) var invited: [UserSummary] = []
    /// The people the user already has a direct chat with, offered before anything is typed.
    public private(set) var people: [UserSummary] = []

    private let port: any ChatCreationPort
    private let publicRooms: (any PublicRoomsPort)?
    private let onPreviewPublicRoom: (@MainActor (String) -> Void)?
    private let onCreated: @MainActor (RoomID) -> Void
    /// The signed-in user: never offered as someone to chat with.
    private let ownUserID: UserID?
    private let loadAvatar: (@MainActor (MediaRef) async -> Data?)?
    private var searchTask: Task<Void, Never>?
    /// The term the current `results` answer, so "no one found" never shows for a search still running.
    private var answeredTerm: String?
    /// `true` when the latest search failed, so neither "Searching…" nor "No one found" shows alongside the error.
    private var searchFailed = false

    public init(
        port: any ChatCreationPort,
        publicRooms: (any PublicRoomsPort)? = nil,
        ownUserID: UserID? = nil,
        avatar: (@MainActor (MediaRef) async -> Data?)? = nil,
        onPreviewPublicRoom: (@MainActor (String) -> Void)? = nil,
        onCreated: @escaping @MainActor (RoomID) -> Void
    ) {
        self.publicRooms = publicRooms
        self.onPreviewPublicRoom = onPreviewPublicRoom
        loadAvatar = avatar
        self.ownUserID = ownUserID
        self.port = port
        self.onCreated = onCreated
    }

    public var ownServerName: String? { ownUserID?.serverName }
    public var canExplorePublicRooms: Bool { publicRooms != nil && onPreviewPublicRoom != nil }

    public func makeExplorePublicRoomsModel() -> ExplorePublicRoomsViewModel? {
        guard let publicRooms, let onPreviewPublicRoom else { return nil }
        return ExplorePublicRoomsViewModel(
            port: publicRooms,
            ownServerName: ownUserID?.serverName,
            avatar: loadAvatar,
            onSelectRoom: { onPreviewPublicRoom($0.previewAddress) }
        )
    }

    public func selectRoomVisibility(_ visibility: RoomCreationVisibility) {
        roomVisibility = visibility
        roomIsEncrypted = (visibility == .privateRoom)
        if visibility == .privateRoom {
            roomLocalAlias = ""
        }
    }

    public var isLocalAliasValid: Bool {
        guard roomVisibility == .publicRoom else { return true }
        return (try? RoomCreationOptions.validatedLocalAlias(roomLocalAlias)) != nil
    }

    isolated deinit { searchTask?.cancel() }

    /// The typed text as a user, when it is a complete Matrix ID.
    public var typedUser: UserSummary? {
        guard let id = try? UserID(query.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return UserSummary(id: id, displayName: nil)
    }

    /// People already chatted with, then directory matches, preceded by the typed Matrix ID when neither lists it.
    public var candidates: [UserSummary] {
        let term = trimmedQuery
        let known = term.isEmpty ? [] : people.filter {
            $0.title.localizedStandardContains(term) || $0.id.rawValue.localizedStandardContains(term)
        }
        let matches = known + results.filter { result in !known.contains { $0.id == result.id } }
        let all = typedUser.map { typed in matches.contains { $0.id == typed.id } ? matches : [typed] + matches } ?? matches
        return all.filter { $0.id != ownUserID }
    }

    /// True while a search for the typed text hasn't answered yet.
    public var isSearching: Bool { !trimmedQuery.isEmpty && answeredTerm != query && !searchFailed }

    /// The typed text was searched and nobody matched: the view says so instead of showing nothing.
    public var foundNobody: Bool { !trimmedQuery.isEmpty && answeredTerm == query && !searchFailed && candidates.isEmpty }

    /// Who a page lists: the people already chatted with until something is typed.
    public var listed: [UserSummary] { trimmedQuery.isEmpty ? people.filter { $0.id != ownUserID } : candidates }

    public var isQueryEmpty: Bool { trimmedQuery.isEmpty }

    public func loadPeople() async {
        guard people.isEmpty else { return }
        people = (try? await port.recentPeople(limit: 50)) ?? []  // best-effort: the search field still finds everyone
    }

    public func avatarData(_ ref: MediaRef) async -> Data? { await loadAvatar?(ref) }

    /// Another page of the sheet is shown: it starts with an empty search and without the last page's error.
    public func pageAppeared() {
        query = ""
        errorText = nil
    }

    public func isPicked(_ user: UserSummary) -> Bool { invited.contains { $0.id == user.id } }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    func search() async {
        let term = query
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            results = []
            answeredTerm = nil
            searchFailed = false
            return
        }
        do {
            let found = try await port.searchUsers(term, limit: 20)
            guard !Task.isCancelled, term == query else { return }
            results = found
            answeredTerm = term
            searchFailed = false
            errorText = nil
        } catch {
            guard !Task.isCancelled, term == query else { return }
            results = []
            searchFailed = true
            errorText = HaloErrorCopy.message(for: error, during: .startChat)
        }
    }

    public func startChat(with user: UserSummary) async {
        await run { () async throws(HaloError) -> RoomID in try await port.startDirectChat(with: user.id) }
    }

    public func toggleInvite(_ user: UserSummary) {
        if let index = invited.firstIndex(where: { $0.id == user.id }) { invited.remove(at: index) } else { invited.append(user) }
    }

    public var canCreateRoom: Bool {
        !roomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isLocalAliasValid && !isWorking
    }

    public func createRoom() async {
        let name = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let localAlias: String?
        if roomVisibility == .publicRoom {
            do throws(HaloError) {
                localAlias = try RoomCreationOptions.validatedLocalAlias(roomLocalAlias)
            } catch {
                errorText = HaloErrorCopy.message(for: error, during: .changeRoomAddress)
                return
            }
        } else {
            localAlias = nil
        }
        let ids = invited.map(\.id)
        let options = RoomCreationOptions(
            name: name,
            invite: ids,
            visibility: roomVisibility,
            isEncrypted: roomIsEncrypted,
            localAlias: localAlias
        )
        await run { () async throws(HaloError) -> RoomID in try await port.createRoom(options) }
    }

    /// Opens the user's private encrypted Saved Messages room, creating it once if needed.
    public func openSavedMessages() async {
        await run { () async throws(HaloError) -> RoomID in try await port.openOrCreateSavedRoom() }
    }

    /// True when `roomAddress` looks like a complete `#alias:server` or `!id:server` address.
    public var canJoinRoom: Bool {
        Self.isValidRoomAddress(roomAddress) && !isWorking
    }

    public func joinRoom() async {
        let address = roomAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidRoomAddress(address) else {
            errorText = String(localized: "Enter a full address, like #room:server or !id:server.", bundle: .module)
            return
        }
        await run { () async throws(HaloError) -> RoomID in try await port.joinRoom(address) }
    }

    static func isValidRoomAddress(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("#") || trimmed.hasPrefix("!")),
              !trimmed.contains(where: \.isWhitespace),
              let colon = trimmed.firstIndex(of: ":"),
              trimmed.distance(from: trimmed.startIndex, to: colon) > 1
        else { return false }
        let server = trimmed[trimmed.index(after: colon)...]
        return !server.isEmpty
    }

    private func run(_ action: () async throws(HaloError) -> RoomID) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do throws(HaloError) {
            let room = try await action()
            errorText = nil
            onCreated(room)
        } catch { errorText = HaloErrorCopy.message(for: error, during: .startChat) }
    }
}
