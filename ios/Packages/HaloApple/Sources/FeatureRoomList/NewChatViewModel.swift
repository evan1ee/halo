import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// "New chat": search the directory, start a direct chat or create a private room (ROOM_MANAGEMENT FR-5).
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
    /// Room alias (`#room:server`) or room ID (`!id:server`) for joining an existing room (ROOM_MANAGEMENT FR-5).
    public var roomAddress = ""
    /// Users picked for the new room.
    public private(set) var invited: [UserSummary] = []

    private let port: any ChatCreationPort
    private let onCreated: @MainActor (RoomID) -> Void
    /// The signed-in user: never offered as someone to chat with.
    private let ownUserID: UserID?
    private var searchTask: Task<Void, Never>?
    /// The term the current `results` answer, so "no one found" never shows for a search still running.
    private var answeredTerm: String?
    /// `true` when the latest search failed, so neither "Searching…" nor "No one found" shows alongside the error.
    private var searchFailed = false

    public init(port: any ChatCreationPort, ownUserID: UserID? = nil, onCreated: @escaping @MainActor (RoomID) -> Void) {
        self.ownUserID = ownUserID
        self.port = port
        self.onCreated = onCreated
    }

    isolated deinit { searchTask?.cancel() }

    /// The typed text as a user, when it is a complete Matrix ID.
    public var typedUser: UserSummary? {
        guard let id = try? UserID(query.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return UserSummary(id: id, displayName: nil)
    }

    /// Directory matches, preceded by the typed Matrix ID when the directory doesn't list it.
    public var candidates: [UserSummary] {
        let all: [UserSummary]
        if let typed = typedUser, !results.contains(where: { $0.id == typed.id }) { all = [typed] + results } else { all = results }
        return all.filter { $0.id != ownUserID }
    }

    /// True while a search for the typed text hasn't answered yet.
    public var isSearching: Bool { !trimmedQuery.isEmpty && answeredTerm != query && !searchFailed }

    /// The typed text was searched and nobody matched: the view says so instead of showing nothing.
    public var foundNobody: Bool { !trimmedQuery.isEmpty && answeredTerm == query && !searchFailed && candidates.isEmpty }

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
            errorText = Self.text(error)
        }
    }

    public func startChat(with user: UserSummary) async {
        await run { () async throws(HaloError) -> RoomID in try await port.startDirectChat(with: user.id) }
    }

    public func toggleInvite(_ user: UserSummary) {
        if let index = invited.firstIndex(where: { $0.id == user.id }) { invited.remove(at: index) } else { invited.append(user) }
    }

    public var canCreateRoom: Bool { !roomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking }

    public func createRoom() async {
        let name = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let ids = invited.map(\.id)
        await run { () async throws(HaloError) -> RoomID in try await port.createRoom(name: name, invite: ids) }
    }

    /// Opens the user's private encrypted Saved Messages room, creating it once if needed (M8).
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
            errorText = String(localized: "Enter a full room address, like #room:server or !id:server.", bundle: .module)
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
        } catch { errorText = Self.text(error) }
    }

    private static func text(_ error: HaloError) -> String {
        switch error {
        case .network: String(localized: "You appear to be offline. Try again.", bundle: .module)
        case .forbidden: String(localized: "You can't do that on this server.", bundle: .module)
        default: String(localized: "That didn't work. Try again.", bundle: .module)
        }
    }
}
