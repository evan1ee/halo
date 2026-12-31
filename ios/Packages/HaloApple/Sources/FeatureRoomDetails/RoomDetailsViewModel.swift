import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation

/// The room info sheet: details, the first page of members, the notification mode and leaving.
@MainActor @Observable
public final class RoomDetailsViewModel: Identifiable {
    public enum Content: Equatable {
        case loading
        case loaded(RoomDetails, members: [RoomMemberInfo])
        case failed(String)
    }

    /// How many members one page adds; "Show more" raises the limit by this much.
    public static let memberPage = 200
    public private(set) var requestedMembers = RoomDetailsViewModel.memberPage

    public private(set) var content: Content = .loading
    public private(set) var bannedMembers: [RoomMemberInfo] = []
    /// User ID whose remove/ban/unban request is currently in flight (double-tap protection).
    public private(set) var moderatingUserID: String?
    public private(set) var isLoadingMoreMembers = false
    public private(set) var isDirectPeerBlocked = false
    public private(set) var isTogglingDirectBlock = false
    /// Set when changing the mode, moderating, or leaving fails; cleared by the next successful action or when dismissed.
    public private(set) var actionError: String?

    public func dismissActionError() { actionError = nil }
    /// `true` once the user has left; the screen closes.
    public private(set) var hasLeft = false
    public private(set) var isLeaving = false
    public private(set) var isEnablingEncryption = false
    public var confirmsLeave = false
    /// Bytes of a photo just uploaded during this sheet visit, shown immediately before the next sync delivers a new `MediaRef`.
    public private(set) var localAvatar: Data?
    /// Recent media items loaded for the room's Media & Files gallery.
    public private(set) var galleryItems: [RoomMediaItem] = []
    public private(set) var isLoadingGallery = false
    public private(set) var isLoadingMoreGallery = false
    public private(set) var hasMoreGallery = false
    public private(set) var galleryError: String?
    private var gallerySession: (any RoomMediaGallerySession)?
    /// The media page is on screen (or being pushed): the session stays open so it can load older media.
    private var isGalleryOpen = false

    /// The newest photos and videos, for the info page.
    public var recentPhotos: [RoomMediaItem] { Array(galleryItems.lazy.filter(RoomMediaKind.photos.contains).prefix(4)) }

    func months(of kind: RoomMediaKind, calendar: Calendar = .current) -> [MediaMonth<RoomMediaItem>] {
        MediaMonth.group(galleryItems.filter(kind.contains), calendar: calendar) { $0.timestamp }
    }

    /// Loads the first media page for the info page's card, and lets go of the session unless the media page opened meanwhile.
    public func loadRecentMedia() async {
        guard galleryItems.isEmpty, !isLoadingGallery else { return }
        await loadGallery()
        if !isGalleryOpen { await closeGallery() }
    }

    /// The media page opened. What the info page loaded is shown at once; its session was closed, so older media needs a new one.
    public func openGallery() async {
        isGalleryOpen = true
        if galleryItems.isEmpty || (hasMoreGallery && gallerySession == nil) { await loadGallery() }
    }

    public func leaveGallery() async {
        isGalleryOpen = false
        await closeGallery()
    }

    /// Loads the first page of photos, videos, audio and files for this room.
    public func loadGallery(limit: Int = 30) async {
        guard !isLoadingGallery else { return }
        isLoadingGallery = true
        galleryError = nil
        defer { isLoadingGallery = false }
        await closeGallery()
        do throws(HaloError) {
            let session = try await port.openMediaGallery(in: room)
            let page = try await session.nextPage(limit: limit)
            galleryItems = page.items
            hasMoreGallery = page.hasMore
            if page.hasMore {
                gallerySession = session
            } else {
                await session.close()
            }
        } catch {
            galleryError = HaloErrorCopy.message(for: error, during: .loadMedia)
        }
    }

    /// Loads the next older page of media items from the open gallery session.
    public func loadMoreGallery(limit: Int = 30) async {
        guard !isLoadingGallery, !isLoadingMoreGallery, hasMoreGallery, let session = gallerySession else { return }
        isLoadingMoreGallery = true
        galleryError = nil
        defer { isLoadingMoreGallery = false }
        do throws(HaloError) {
            let page = try await session.nextPage(limit: limit)
            let existing = Set(galleryItems.map(\.eventID))
            let fresh = page.items.filter { !existing.contains($0.eventID) }
            galleryItems.append(contentsOf: fresh)
            hasMoreGallery = page.hasMore
            if !page.hasMore {
                await closeGallery()
            }
        } catch {
            galleryError = HaloErrorCopy.message(for: error, during: .loadMedia)
        }
    }

    /// Releases the open gallery timeline session when the gallery view disappears.
    public func closeGallery() async {
        if let session = gallerySession {
            gallerySession = nil
            await session.close()
        }
    }

    /// Thumbnail bytes for a room gallery row; prefers a precomputed thumbnail via the SDK file cache.
    public func galleryThumbnailData(for item: RoomMediaItem, pixels: Int = 96) async -> Data? {
        guard let media else { return nil }
        if let thumb = item.attachment.thumbnail, let direct = try? await media.cachedContent(thumb) {  // best-effort: falls back to server thumbnail
            return direct
        }
        guard item.attachment.kind == .image, let source = item.attachment.source else { return nil }
        return try? await media.thumbnail(source, width: pixels, height: pixels)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// Streams a gallery item straight to a temporary file on disk so the user can share/export it without holding it in RAM.
    public func exportMediaFile(_ item: RoomMediaItem) async -> URL? {
        guard let media, let ref = item.attachment.source else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("halo-gallery-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let rawName = URL(fileURLWithPath: item.attachment.body).lastPathComponent
            let safeName = rawName.isEmpty || rawName == "." || rawName == ".." ? "attachment" : rawName
            let name = MediaFileName.openable(safeName, mimeType: item.attachment.mimeType)
            return try await media.file(ref, name: name, mimeType: item.attachment.mimeType, in: dir)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
    }

    public struct EncryptedRoomExportResult: Sendable, Equatable {
        public let url: URL
        public let messageCount: Int
    }

    public private(set) var isExportingRoom = false
    public private(set) var roomExportError: String?
    /// Only for a chat that is encrypted: elsewhere the server already holds the history in the clear.
    public var canExportEncryptedRoom: Bool {
        guard encryptor != nil, case .loaded(let details, _) = content else { return false }
        return details.isEncrypted
    }

    /// Exports recent room messages into a passphrase-encrypted `.halo-export.json` archive.
    public func exportEncryptedRoom(passphrase: String, limit: Int = 500) async -> EncryptedRoomExportResult? {
        guard let encryptor else {
            roomExportError = String(localized: "Encrypted export is not available.", bundle: .module)
            return nil
        }
        guard !isExportingRoom else { return nil }
        let minLen = type(of: encryptor).minimumPassphraseLength
        guard passphrase.count >= minLen else {
            roomExportError = String(localized: "Passphrase must be at least \(minLen) characters.", bundle: .module)
            return nil
        }
        isExportingRoom = true
        roomExportError = nil
        defer { isExportingRoom = false }

        do {
            let details: RoomDetails
            if case .loaded(let loaded, _) = content {
                details = loaded
            } else {
                details = try await port.details(room)
            }
            let messages = try await port.exportMessages(in: room, limit: limit)
            let doc = RoomExportDocument(
                exportedAt: Date(),
                roomID: room.rawValue,
                roomName: details.name ?? room.rawValue,
                roomTopic: details.topic,
                messages: messages
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let plaintext = try encoder.encode(doc)
            let encrypted = try encryptor.encrypt(plaintext, passphrase: passphrase)

            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("halo-room-export-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let base = (details.name ?? "room")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
            let filename = "\(base.isEmpty ? "room" : base).halo-export.json"
            let url = dir.appendingPathComponent(filename)
            try encrypted.write(to: url, options: .atomic)
            return EncryptedRoomExportResult(url: url, messageCount: messages.count)
        } catch let error as HaloError {
            roomExportError = HaloErrorCopy.message(for: error, during: .changeRoom)
            return nil
        } catch {
            roomExportError = String(localized: "Couldn't create encrypted export.", bundle: .module)
            return nil
        }
    }

    /// `true` when the room has its own avatar (from the server or just uploaded). The other person's photo in a direct chat
    /// doesn't count: the room can't remove it.
    public var hasAvatar: Bool {
        if localAvatar != nil { return true }
        if case .loaded(let details, _) = content { return details.avatar != nil }
        return false
    }

    private let port: any RoomPort
    let admin: (any RoomAdminPort)?
    let room: RoomID
    /// What the user may administer; `.none` until loaded, in a chat between two people, and when it can't be read.
    public private(set) var adminState = RoomAdminState.none

    private let images: (any ImagePreparing)?
    private let media: MediaLoader?
    private let encryptor: (any RoomExportEncryptor)?
    private let chats: (any ChatCreationPort)?
    private let profiles: (any ProfilePort)?
    private let ownUserID: UserID?
    private let onIgnoreChanged: (@Sendable () async -> Void)?

    /// An avatar's image bytes (a small thumbnail); `nil` without a loader or when the download failed, so the initial stays.
    public func avatarData(_ ref: MediaRef) async -> Data? {
        guard let media else { return nil }
        return try? await media.thumbnail(ref, width: 96, height: 96)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    public init(
        port: any RoomPort, room: RoomID, images: (any ImagePreparing)? = nil, media: MediaLoader? = nil,
        encryptor: (any RoomExportEncryptor)? = nil,
        chats: (any ChatCreationPort)? = nil,
        profiles: (any ProfilePort)? = nil,
        admin: (any RoomAdminPort)? = nil,
        ownUserID: UserID? = nil,
        onIgnoreChanged: (@Sendable () async -> Void)? = nil
    ) {
        self.images = images
        self.media = media
        self.encryptor = encryptor
        self.chats = chats
        self.profiles = profiles
        self.admin = admin
        joinRequests = admin.map { RoomJoinRequestsModel(admin: $0, rooms: port, room: room, media: media) }
        self.ownUserID = ownUserID
        self.onIgnoreChanged = onIgnoreChanged
        self.port = port
        self.room = room
    }

    /// Shareable `matrix.to` invite permalink for group chats; `nil` for 1:1 DMs or before loading.
    public var inviteLinkURL: URL? {
        guard case .loaded(let details, _) = content, !details.isDirect else { return nil }
        return MentionFormatter.matrixToURL(for: room)
    }

    /// The other person in a 1:1 direct chat; `nil` for groups or before loading.
    public var directPeer: RoomMemberInfo? {
        guard case .loaded(let details, let members) = content, details.isDirect else { return nil }
        return members.first { !$0.isMe }
    }

    public var canToggleDirectBlock: Bool { profiles != nil && directPeer != nil }

    /// The members shown under a heading; administrators and moderators carry role badges.
    public func load() async {
        content = .loading
        do throws(HaloError) {
            let details = try await port.details(room)
            let members = try await port.members(room, limit: requestedMembers)
            let banned = try await port.bannedMembers(room, limit: Self.memberPage)
            bannedMembers = banned
            content = .loaded(details, members: members)
            await refreshAdminState(details)
            await refreshDirectPeerBlocked()
        } catch { content = .failed(HaloErrorCopy.message(for: error, during: .changeRoom)) }
    }

    private func refreshAdminState(_ details: RoomDetails) async {
        // A chat between two people has nothing to administer, though both usually are administrators of it.
        guard let admin, !details.isDirect || joinedMemberCount > 2 else { adminState = .none; return }
        adminState = await admin.state(of: room)
    }

    /// The roles to offer for `member`; empty when the user may not change theirs.
    public func roleChoices(for member: RoomMemberInfo) -> [RoomRolePolicy.Choice] {
        guard case .loaded(_, let members) = content else { return [] }
        return RoomRolePolicy.choices(for: member, state: adminState, isOnlyAdministrator: RoomRolePolicy.isOnlyAdministrator(among: members))
    }

    public func makeRoleModel(for member: RoomMemberInfo) -> RoomMemberRoleModel? {
        let choices = roleChoices(for: member)
        guard let admin, !choices.isEmpty else { return nil }
        return RoomMemberRoleModel(member: member, choices: choices, port: admin, room: room) { [weak self] in await self?.refreshModerationState() }
    }

    public func makeOwnProfileModel() -> RoomOwnProfileModel {
        RoomOwnProfileModel(port: port, room: room, images: images, media: media) { [weak self] in
            await self?.refreshModerationState()
        }
    }

    /// Reads the details and members again without the loading screen (pull to refresh), so permissions that reached the SDK
    /// after the sheet opened show up (a just-created room). A failure keeps what is shown and reports it.
    public func refresh() async {
        guard case .loaded = content else { return await load() }
        do throws(HaloError) {
            let details = try await port.details(room)
            let members = try await port.members(room, limit: requestedMembers)
            let banned = try await port.bannedMembers(room, limit: Self.memberPage)
            bannedMembers = banned
            content = .loaded(details, members: members)
            await refreshAdminState(details)
            await refreshDirectPeerBlocked()
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom) }
    }

    private func refreshDirectPeerBlocked() async {
        guard let profiles, let peer = directPeer, let userID = try? UserID(peer.userID) else {
            isDirectPeerBlocked = false
            return
        }
        isDirectPeerBlocked = (try? await profiles.ignoredUsers())?.contains(userID) ?? false  // best-effort: leaves toggle state conservative
    }

    public func toggleDirectPeerBlock() async {
        guard let profiles, let peer = directPeer, let userID = try? UserID(peer.userID), !isTogglingDirectBlock else { return }
        isTogglingDirectBlock = true
        defer { isTogglingDirectBlock = false }
        do throws(HaloError) {
            if isDirectPeerBlocked {
                try await profiles.unignore(userID)
                isDirectPeerBlocked = false
            } else {
                try await profiles.ignore(userID)
                isDirectPeerBlocked = true
            }
            actionError = nil
            await onIgnoreChanged?()
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .viewProfile)
        }
    }

    // MARK: Basic moderation

    /// Live moderation actions allowed for `member` under the room's current power levels.
    public func moderationActions(for member: RoomMemberInfo) -> RoomModerationPolicy.MemberActions {
        guard case .loaded(let details, _) = content else { return .none }
        return RoomModerationPolicy.actions(for: member, permissions: details.moderation)
    }

    /// Removes (kicks) `member` from the room (or withdraws their invitation). On refusal/failure nothing changes and `actionError` explains why.
    @discardableResult
    public func removeMember(_ member: RoomMemberInfo, reason: String? = nil) async -> Bool {
        guard moderatingUserID == nil, case .loaded(let details, let members) = content else { return false }
        guard RoomModerationPolicy.actions(for: member, permissions: details.moderation).canRemove else {
            actionError = HaloErrorCopy.message(for: .forbidden, during: .removeMember)
            return false
        }
        guard let userID = try? UserID(member.userID) else {
            actionError = HaloErrorCopy.message(for: .invalidInput("USER_ID"), during: .removeMember)
            return false
        }
        moderatingUserID = member.userID
        defer { moderatingUserID = nil }
        do throws(HaloError) {
            try await port.removeMember(userID, from: room, reason: reason)
            content = .loaded(details, members: members.filter { $0.userID != member.userID })
            actionError = nil
            await refreshModerationState()
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .removeMember)
            return false
        }
    }

    /// Bans `member` from the room. On refusal/failure nothing changes and `actionError` explains why.
    @discardableResult
    public func banMember(_ member: RoomMemberInfo, reason: String? = nil) async -> Bool {
        guard moderatingUserID == nil, case .loaded(let details, let members) = content else { return false }
        guard RoomModerationPolicy.actions(for: member, permissions: details.moderation).canBan else {
            actionError = HaloErrorCopy.message(for: .forbidden, during: .banMember)
            return false
        }
        guard let userID = try? UserID(member.userID) else {
            actionError = HaloErrorCopy.message(for: .invalidInput("USER_ID"), during: .banMember)
            return false
        }
        moderatingUserID = member.userID
        defer { moderatingUserID = nil }
        do throws(HaloError) {
            try await port.banMember(userID, from: room, reason: reason)
            let trimmedReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanReason = trimmedReason?.isEmpty == false ? trimmedReason : nil
            content = .loaded(details, members: members.filter { $0.userID != member.userID })
            bannedMembers.removeAll { $0.userID == member.userID }
            bannedMembers.append(RoomMemberInfo(
                userID: member.userID, displayName: member.displayName, role: member.role,
                powerLevel: member.powerLevel, isInvited: false, isBanned: true,
                banReason: cleanReason, isMe: false, avatar: member.avatar
            ))
            bannedMembers.sort { $0.title.lowercased() < $1.title.lowercased() }
            actionError = nil
            await refreshModerationState()
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .banMember)
            return false
        }
    }

    /// Unbans a previously banned member. On refusal/failure nothing changes and `actionError` explains why.
    @discardableResult
    public func unbanMember(_ member: RoomMemberInfo, reason: String? = nil) async -> Bool {
        guard moderatingUserID == nil, case .loaded(let details, _) = content else { return false }
        guard RoomModerationPolicy.actions(for: member, permissions: details.moderation).canUnban else {
            actionError = HaloErrorCopy.message(for: .forbidden, during: .unbanMember)
            return false
        }
        guard let userID = try? UserID(member.userID) else {
            actionError = HaloErrorCopy.message(for: .invalidInput("USER_ID"), during: .unbanMember)
            return false
        }
        moderatingUserID = member.userID
        defer { moderatingUserID = nil }
        do throws(HaloError) {
            try await port.unbanMember(userID, from: room, reason: reason)
            bannedMembers.removeAll { $0.userID == member.userID }
            actionError = nil
            await refreshModerationState()
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .unbanMember)
            return false
        }
    }

    private func refreshModerationState() async {
        guard let details = try? await port.details(room),  // best-effort: post-moderation refresh keeps server-confirmed counts and lists in sync
              let members = try? await port.members(room, limit: requestedMembers),  // best-effort: post-moderation refresh
              let banned = try? await port.bannedMembers(room, limit: Self.memberPage) else { return }  // best-effort: post-moderation refresh
        bannedMembers = banned
        content = .loaded(details, members: members)
        await refreshAdminState(details)
    }

    /// `true` when the last load returned as many members as asked for, so there may be more.
    public var hasMoreMembers: Bool {
        guard case .loaded(_, let members) = content else { return false }
        return members.count >= requestedMembers
    }

    /// Sets a picked photo as the room's avatar: shrunk and stripped of metadata first. Returns `true` on success.
    @discardableResult
    public func changePhoto(_ data: Data) async -> Bool {
        guard let images else { return false }
        do throws(HaloError) {
            let image = try images.prepare(data: data, filename: "avatar")
            try await port.setAvatar(mimeType: image.mimeType, data: image.data, in: room)
            localAvatar = image.data
            actionError = nil
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .changeRoomPhoto)
            return false
        }
    }

    public func removePhoto() async {
        do throws(HaloError) {
            try await port.removeAvatar(in: room)
            localAvatar = nil
            if case .loaded(let details, let members) = content {
                content = .loaded(details.with(avatar: nil), members: members)
            }
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoomPhoto) }
    }

    /// Asks for one more page of members (administrators and moderators stay first).
    public func loadMoreMembers() async {
        guard hasMoreMembers, !isLoadingMoreMembers, case .loaded(let details, _) = content else { return }
        isLoadingMoreMembers = true
        defer { isLoadingMoreMembers = false }
        do throws(HaloError) {
            let more = try await port.members(room, limit: requestedMembers + Self.memberPage)
            requestedMembers += Self.memberPage
            content = .loaded(details, members: more)
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom) }
    }

    public func setNotificationMode(_ mode: RoomNotificationChoice) async {
        guard case .loaded(let details, let members) = content, details.notificationMode != mode else { return }
        do throws(HaloError) {
            try await port.setNotificationMode(mode, in: room)
            if mode == .mute { modeBeforeMute = details.notificationMode }
            content = .loaded(details.with(notificationMode: mode), members: members)
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom) }
    }

    /// What the chat notified about before it was muted here; unmuting goes back to it.
    private var modeBeforeMute: RoomNotificationChoice?

    /// Mutes the chat, or unmutes it to what it notified about before (all messages when it was already muted).
    public func toggleMute() async {
        guard case .loaded(let details, _) = content else { return }
        await setNotificationMode(details.notificationMode == .mute ? modeBeforeMute ?? .allMessages : .mute)
    }

    /// The number of joined members: the SDK's count, or the members actually loaded when the SDK's summary count is missing
    /// (found against infra/dev: it stays 0 under classic sync).
    public var joinedMemberCount: Int {
        guard case .loaded(let details, let members) = content else { return 0 }
        return max(details.joinedMemberCount, members.filter { !$0.isInvited }.count)
    }

    /// Grammatically pluralised member count ("1 member" / "3 members").
    public var memberCountText: String {
        String(localized: "\(joinedMemberCount) members", bundle: .module)
    }

    /// Whether leaving needs a warning: the user is the only administrator of a room with other people.
    public var leavingStrandsRoom: Bool {
        guard case .loaded(_, let members) = content, joinedMemberCount > 1 else { return false }
        return members.filter { $0.role == .administrator && !$0.isInvited }.count == 1 && ownRole == .administrator
    }

    /// The signed-in user's role in the room, once the members are loaded.
    public var ownRole: RoomMemberRole? {
        guard case .loaded(_, let members) = content else { return nil }
        return members.first { $0.isMe }?.role
    }

    /// Saves a new name and topic. An empty name is refused.
    public func saveDetails(name: String, topic: String) async -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines), topic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { actionError = String(localized: "The chat needs a name.", bundle: .module); return false }
        guard case .loaded(let details, let members) = content else { return false }
        do throws(HaloError) {
            try await port.setDetails(name: name, topic: topic, in: room)
            content = .loaded(details.with(name: name, topic: topic.isEmpty ? nil : topic), members: members)
            actionError = nil
            return true
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom); return false }
    }

    /// Invites one person by Matrix ID; the text must be a complete ID.
    public func invite(_ text: String) async -> Bool {
        guard let user = try? UserID(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            actionError = String(localized: "Enter a full Matrix ID, like @name:server.", bundle: .module)
            return false
        }
        return await inviteUsers([user])
    }

    /// Invites one or more users to the chat and refreshes the member list best-effort.
    @discardableResult
    public func inviteUsers(_ users: [UserID]) async -> Bool {
        guard !users.isEmpty else { return false }
        do throws(HaloError) {
            try await port.invite(users, to: room)
            actionError = nil
            await refreshModerationState()
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .changeRoom)
            return false
        }
    }

    public func makeInviteModel() -> RoomInviteViewModel {
        let existing: Set<String> = if case .loaded(_, let members) = content {
            Set(members.map(\.userID))
        } else {
            []
        }
        return RoomInviteViewModel(
            chats: chats,
            existingMemberIDs: existing,
            ownUserID: ownUserID,
            loadAvatar: { [weak self] ref in await self?.avatarData(ref) },
            onInvite: { [weak self] ids in
                guard let self else { return nil }
                return await self.inviteUsers(ids) ? nil : self.actionError
            }
        )
    }

    public func leave() async {
        guard !isLeaving else { return }
        isLeaving = true
        defer { isLeaving = false }
        do throws(HaloError) {
            try await port.leave(room)
            hasLeft = true
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom) }
    }

    /// Permanently turns on encryption in an unencrypted room when allowed by power levels.
    @discardableResult
    public func enableEncryption() async -> Bool {
        guard let admin, adminState.canEnableEncryption, !isEnablingEncryption else { return false }
        isEnablingEncryption = true
        defer { isEnablingEncryption = false }
        do throws(HaloError) {
            try await admin.enableEncryption(in: room)
            actionError = nil
            await refresh()
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error, during: .enableEncryption)
            return false
        }
    }

    /// Where reports go; set by the composition root. `nil` hides "Report room…".
    public var reportContext: ReportContext?

    /// Who asks to join, for people who may answer; `nil` without a `RoomAdminPort`.
    public let joinRequests: RoomJoinRequestsModel?

    /// The account's room backgrounds; `nil` hides the row.
    public var backgrounds: RoomBackgroundStore?

    /// A new report sheet for this room. Its "Also leave the room" switch leaves only after the report was sent.
    public func makeReport() -> ReportModel? {
        guard let reportContext else { return nil }
        return ReportModel(
            subject: .room, room: room, rooms: port, context: reportContext,
            followUp: .init(name: nil, activity: .leaveRoom) { [weak self, port, room] () async throws(HaloError) in
                try await port.leave(room)
                self?.hasLeft = true
            }
        )
    }

    /// Leaves the room and forgets it on the homeserver so it never lingers.
    public func leaveAndForget() async {
        guard !isLeaving else { return }
        isLeaving = true
        defer { isLeaving = false }
        do throws(HaloError) {
            try await port.leave(room)
            try? await port.forget(room)  // best-effort: some servers auto-forget on leave
            hasLeft = true
            actionError = nil
        } catch { actionError = HaloErrorCopy.message(for: error, during: .changeRoom) }
    }
}
