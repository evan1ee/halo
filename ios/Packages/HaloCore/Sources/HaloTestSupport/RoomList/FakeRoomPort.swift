import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `RoomPort`: one room's details, a member list, and records of what was changed.
public final class FakeRoomPort: RoomPort {
    private struct State {
        var details: RoomDetails
        var members: [RoomMemberInfo]
        var banned: [RoomMemberInfo] = []
        var removedMembers: [(user: UserID, reason: String?)] = []
        var bannedCalls: [(user: UserID, reason: String?)] = []
        var unbannedCalls: [(user: UserID, reason: String?)] = []
        var messageReports: [(event: EventID, room: RoomID, reason: String?)] = []
        var roomReports: [(room: RoomID, reason: String)] = []
        var avatars: [Data] = []
        var avatarRemovals = 0
        var error: HaloError?
        var modes: [RoomNotificationChoice] = []
        var left: [RoomID] = []
        var forgotten: [RoomID] = []
        var knocks: [(address: String, reason: String?)] = []
        var previews: [String: RoomLifecyclePreview] = [:]
        var inactive: [RoomSummary] = []
        var edits: [(name: String, topic: String)] = []
        var invites: [[UserID]] = []
        var favourites: [(room: RoomID, on: Bool)] = []
        var lowPriority: [(room: RoomID, on: Bool)] = []
        var accepted: [RoomID] = []
        var declined: [RoomID] = []
        var gallery: [RoomMediaItem] = []
        var exportedMessages: [RoomExportMessage] = []
        var threadPages: [RoomThreadPage] = []
        var ownProfile = RoomOwnProfile()
        var ownProfileNameChanges: [String?] = []
        var ownProfileAvatarUploads: [Data] = []
        var ownProfileAvatarRemovals = 0
        var ownProfileResets = 0
    }
    private let state: Mutex<State>

    public init(
        details: RoomDetails,
        members: [RoomMemberInfo] = [],
        banned: [RoomMemberInfo] = [],
        gallery: [RoomMediaItem] = [],
        exportedMessages: [RoomExportMessage] = []
    ) {
        state = Mutex(State(details: details, members: members, banned: banned, gallery: gallery, exportedMessages: exportedMessages))
    }

    /// Makes every following call throw (nil: stop failing).
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    /// What each `openThreads` session gives, page by page.
    public func setThreadPages(_ pages: [RoomThreadPage]) { state.withLock { $0.threadPages = pages } }
    public func setDetails(_ details: RoomDetails) { state.withLock { $0.details = details } }
    public var modeChanges: [RoomNotificationChoice] { state.withLock { $0.modes } }
    public var leftRooms: [RoomID] { state.withLock { $0.left } }

    public func details(_ room: RoomID) async throws(HaloError) -> RoomDetails {
        let (details, error) = state.withLock { ($0.details, $0.error) }
        if let error { throw error }
        guard details.id == room else { throw .notFound }
        return details
    }

    public func members(_ room: RoomID, limit: Int) async throws(HaloError) -> [RoomMemberInfo] {
        let (members, error) = state.withLock { ($0.members, $0.error) }
        if let error { throw error }
        return Array(members.prefix(limit))
    }

    public var removedMembers: [(user: UserID, reason: String?)] { state.withLock { $0.removedMembers } }
    public var bannedCalls: [(user: UserID, reason: String?)] { state.withLock { $0.bannedCalls } }
    public var unbannedCalls: [(user: UserID, reason: String?)] { state.withLock { $0.unbannedCalls } }

    public func bannedMembers(_ room: RoomID, limit: Int) async throws(HaloError) -> [RoomMemberInfo] {
        let (banned, error) = state.withLock { ($0.banned, $0.error) }
        if let error { throw error }
        return Array(banned.prefix(limit))
    }

    public func removeMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { state in
            state.removedMembers.append((user, reason))
            state.members.removeAll { $0.userID == user.rawValue }
        }
    }

    public func banMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { state in
            state.bannedCalls.append((user, reason))
            let existing = state.members.first { $0.userID == user.rawValue }
            state.members.removeAll { $0.userID == user.rawValue }
            state.banned.removeAll { $0.userID == user.rawValue }
            state.banned.append(RoomMemberInfo(
                userID: user.rawValue,
                displayName: existing?.displayName,
                role: existing?.role ?? .user,
                powerLevel: existing?.powerLevel ?? .level(0),
                isInvited: false,
                isBanned: true,
                banReason: reason,
                isMe: false,
                avatar: existing?.avatar
            ))
        }
    }

    public func unbanMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { state in
            state.unbannedCalls.append((user, reason))
            state.banned.removeAll { $0.userID == user.rawValue }
        }
    }

    public var messageReports: [(event: EventID, room: RoomID, reason: String?)] { state.withLock { $0.messageReports } }
    public var roomReports: [(room: RoomID, reason: String)] { state.withLock { $0.roomReports } }

    public func reportMessage(_ event: EventID, in room: RoomID, reason: String?) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.messageReports.append((event, room, reason)) }
    }

    public func reportRoom(_ room: RoomID, reason: String) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.roomReports.append((room, reason)) }
    }

    public func setNotificationMode(_ mode: RoomNotificationChoice, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.modes.append(mode)
            $0.details = $0.details.with(notificationMode: mode)
        }
    }

    public var detailEdits: [(name: String, topic: String)] { state.withLock { $0.edits } }
    public var sentInvites: [[UserID]] { state.withLock { $0.invites } }

    public var avatarUploads: [Data] { state.withLock { $0.avatars } }
    public var avatarRemovals: Int { state.withLock { $0.avatarRemovals } }

    public func setAvatar(mimeType: String, data: Data, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.avatars.append(data) }
    }

    public func removeAvatar(in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.avatarRemovals += 1 }
    }

    public func setDetails(name: String, topic: String, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.edits.append((name, topic))
            $0.details = $0.details.with(name: name, topic: topic.isEmpty ? nil : topic)
        }
    }

    public func invite(_ users: [UserID], to room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.invites.append(users) }
    }

    public var favouriteChanges: [(room: RoomID, on: Bool)] { state.withLock { $0.favourites } }

    public func setFavourite(_ favourite: Bool, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.favourites.append((room, favourite)) }
    }

    public var lowPriorityChanges: [(room: RoomID, on: Bool)] { state.withLock { $0.lowPriority } }

    public func setLowPriority(_ lowPriority: Bool, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.lowPriority.append((room, lowPriority)) }
    }

    public var acceptedInvites: [RoomID] { state.withLock { $0.accepted } }
    public var declinedInvites: [RoomID] { state.withLock { $0.declined } }

    public func invitePreview(_ room: RoomID) async throws(HaloError) -> RoomInvitePreview {
        if let error = state.withLock({ $0.error }) { throw error }
        return RoomInvitePreview(name: "Preview of \(room.rawValue)", topic: "About", memberCount: 3)
    }

    public func acceptInvite(_ room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.accepted.append(room) }
    }

    public func declineInvite(_ room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.declined.append(room) }
    }

    public func leave(_ room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.left.append(room)
            $0.inactive.removeAll { $0.id == room && $0.membership == .knocked }
        }
    }

    public var forgottenRooms: [RoomID] { state.withLock { $0.forgotten } }
    public var knockedAddresses: [(address: String, reason: String?)] { state.withLock { $0.knocks } }
    public func setPreview(_ preview: RoomLifecyclePreview, for address: String) {
        state.withLock { $0.previews[address] = preview }
    }
    public func setInactiveRooms(_ rooms: [RoomSummary]) {
        state.withLock { $0.inactive = rooms }
    }

    public func forget(_ room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.forgotten.append(room)
            $0.inactive.removeAll { $0.id == room }
        }
    }

    public func previewRoom(address: String) async throws(HaloError) -> RoomLifecyclePreview {
        let (preview, error) = state.withLock { ($0.previews[address], $0.error) }
        if let error { throw error }
        if let preview { return preview }
        return RoomLifecyclePreview(roomID: try? RoomID(address), address: address, name: "Room \(address)", joinAccess: .public)
    }

    public func knock(address: String, reason: String?) async throws(HaloError) -> RoomID {
        if let error = state.withLock({ $0.error }) { throw error }
        return try state.withLock { s throws(HaloError) in
            s.knocks.append((address, reason))
            let fallback = try RoomID("!knocked:example.org")
            let id = s.previews[address]?.roomID ?? (try? RoomID(address)) ?? fallback
            if let existing = s.previews[address] {
                s.previews[address] = RoomLifecyclePreview(
                    roomID: id, address: existing.address, name: existing.name, topic: existing.topic,
                    avatar: existing.avatar, memberCount: existing.memberCount, membership: .knocked, joinAccess: existing.joinAccess
                )
            }
            return id
        }
    }

    public func inactiveRooms() async -> [RoomSummary] {
        state.withLock { $0.inactive }
    }

    public func mediaGallery(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomMediaItem] {
        let (items, error) = state.withLock { ($0.gallery, $0.error) }
        if let error { throw error }
        return Array(items.prefix(limit))
    }

    public func openMediaGallery(in room: RoomID) async throws(HaloError) -> any RoomMediaGallerySession {
        let (items, error) = state.withLock { ($0.gallery, $0.error) }
        if let error { throw error }
        return FakeRoomMediaGallerySession(items: items, errorProvider: { [weak self] in
            self?.state.withLock { $0.error }
        })
    }

    public func openThreads(in room: RoomID) async throws(HaloError) -> any RoomThreadSession {
        let (pages, error) = state.withLock { ($0.threadPages, $0.error) }
        if let error { throw error }
        return FakeRoomThreadSession(pages: pages, errorProvider: { [weak self] in
            self?.state.withLock { $0.error }
        })
    }

    public func exportMessages(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomExportMessage] {
        let (items, error) = state.withLock { ($0.exportedMessages, $0.error) }
        if let error { throw error }
        return Array(items.suffix(limit))
    }

    public func setOwnProfile(_ profile: RoomOwnProfile) {
        state.withLock { $0.ownProfile = profile }
    }

    public var ownProfileNameChanges: [String?] { state.withLock { $0.ownProfileNameChanges } }
    public var ownProfileAvatarUploads: [Data] { state.withLock { $0.ownProfileAvatarUploads } }
    public var ownProfileAvatarRemovals: Int { state.withLock { $0.ownProfileAvatarRemovals } }
    public var ownProfileResets: Int { state.withLock { $0.ownProfileResets } }

    public func ownRoomProfile(in room: RoomID) async throws(HaloError) -> RoomOwnProfile {
        let (profile, error) = state.withLock { ($0.ownProfile, $0.error) }
        if let error { throw error }
        return profile
    }

    public func setOwnRoomDisplayName(_ displayName: String?, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        let trimmed = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        state.withLock {
            $0.ownProfileNameChanges.append(normalized)
            $0.ownProfile = RoomOwnProfile(displayName: normalized, avatar: $0.ownProfile.avatar)
        }
    }

    public func setOwnRoomAvatar(mimeType: String, data: Data, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.ownProfileAvatarUploads.append(data)
            let ref = MediaRef(token: "own-room-avatar-\($0.ownProfileAvatarUploads.count)")
            $0.ownProfile = RoomOwnProfile(displayName: $0.ownProfile.displayName, avatar: ref)
        }
    }

    public func removeOwnRoomAvatar(in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.ownProfileAvatarRemovals += 1
            $0.ownProfile = RoomOwnProfile(displayName: $0.ownProfile.displayName, avatar: nil)
        }
    }

    public func resetOwnRoomProfile(in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock {
            $0.ownProfileResets += 1
            $0.ownProfile = RoomOwnProfile()
        }
    }
}

/// `RoomPollSession` over polls set by the test.
public final class FakeRoomPollSession: RoomPollSession, Sendable {
    private struct State {
        var shown: [RoomPoll]
        var older: [RoomPoll]
        var error: HaloError?
        var isClosed = false
    }

    public let changes: AsyncStream<Void>
    private let changed: AsyncStream<Void>.Continuation
    private let state: Mutex<State>

    /// - Parameter older: found by the first `loadOlder`.
    public init(_ polls: [RoomPoll], older: [RoomPoll] = []) {
        state = Mutex(State(shown: polls, older: older))
        (changes, changed) = AsyncStream.makeStream()
    }

    public var isClosed: Bool { state.withLock { $0.isClosed } }

    public func set(_ polls: [RoomPoll]) {
        state.withLock { $0.shown = polls }
        changed.yield()
    }

    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }

    public func polls() async throws(HaloError) -> [RoomPoll] {
        let (polls, error) = state.withLock { ($0.shown, $0.error) }
        if let error { throw error }
        return polls
    }

    public func loadOlder() async throws(HaloError) -> Bool {
        let error = state.withLock { state in
            if state.error == nil {
                state.shown += state.older
                state.older = []
            }
            return state.error
        }
        if let error { throw error }
        return false
    }

    public func close() async {
        state.withLock { $0.isClosed = true }
        changed.finish()
    }
}

private actor FakeRoomMediaGallerySession: RoomMediaGallerySession {
    private let items: [RoomMediaItem]
    private let errorProvider: @Sendable () -> HaloError?
    private var offset = 0
    private var isClosed = false

    init(items: [RoomMediaItem], errorProvider: @escaping @Sendable () -> HaloError?) {
        self.items = items
        self.errorProvider = errorProvider
    }

    func nextPage(limit: Int) async throws(HaloError) -> MediaGalleryPage {
        if let error = errorProvider() { throw error }
        guard !isClosed, offset < items.count, limit > 0 else {
            return MediaGalleryPage(items: [], hasMore: false)
        }
        let end = min(items.count, offset + limit)
        let slice = Array(items[offset..<end])
        offset = end
        return MediaGalleryPage(items: slice, hasMore: offset < items.count)
    }

    func close() async {
        isClosed = true
    }
}

private actor FakeRoomThreadSession: RoomThreadSession {
    private var pages: [RoomThreadPage]
    private let errorProvider: @Sendable () -> HaloError?

    init(pages: [RoomThreadPage], errorProvider: @escaping @Sendable () -> HaloError?) {
        self.pages = pages
        self.errorProvider = errorProvider
    }

    func nextPage() async throws(HaloError) -> RoomThreadPage {
        if let error = errorProvider() { throw error }
        return pages.isEmpty ? RoomThreadPage(threads: [], hasMore: false) : pages.removeFirst()
    }

    func close() async { pages = [] }
}
