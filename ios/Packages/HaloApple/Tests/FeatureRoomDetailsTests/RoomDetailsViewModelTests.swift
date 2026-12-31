import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("RoomDetailsViewModel")
struct RoomDetailsViewModelTests {
    private func fixture(members: [RoomMemberInfo]? = nil, count: Int = 3) throws -> (FakeRoomPort, RoomDetailsViewModel, RoomID) {
        let id = try RoomID("!r:x.org")
        let details = RoomDetails(id: id, name: "General", topic: "Chat", isDirect: false, isEncrypted: true, joinedMemberCount: count, notificationMode: .allMessages)
        let list = members ?? [
            RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .administrator, isMe: true),
            RoomMemberInfo(userID: "@b:x.org", displayName: nil, role: .user),
        ]
        let port = FakeRoomPort(details: details, members: list)
        return (port, RoomDetailsViewModel(port: port, room: id), id)
    }

    @Test("loads the details and members")
    func loads() async throws {
        let (_, model, id) = try fixture()
        await model.load()
        guard case .loaded(let details, let members) = model.content else { Issue.record("not loaded"); return }
        #expect(details.id == id)
        #expect(members.count == 2)
        #expect(members[1].title == "@b:x.org")
    }

    @Test("refresh re-reads quietly: new data shows without a loading state, a failure keeps what is shown and reports it")
    func refreshing() async throws {
        let (port, model, id) = try fixture()
        await model.load()
        try await port.setNotificationMode(.mute, in: id)
        await model.refresh()
        guard case .loaded(let details, _) = model.content else { Issue.record("not loaded"); return }
        #expect(details.notificationMode == .mute && model.actionError == nil)
        port.fail(with: .network(retryable: true))
        await model.refresh()
        guard case .loaded = model.content else { Issue.record("lost the content"); return }
        #expect(model.actionError != nil)
    }

    @Test("a failing load shows a message")
    func failedLoad() async throws {
        let (port, model, _) = try fixture()
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(model.content == .failed("Can't reach the server. Check your connection and try again."))
    }

    @Test("changing the mode is stored and shown; a failure keeps the old mode")
    func mode() async throws {
        let (port, model, _) = try fixture()
        await model.load()
        await model.setNotificationMode(.mute)
        #expect(port.modeChanges == [.mute])
        guard case .loaded(let details, _) = model.content else { Issue.record("not loaded"); return }
        #expect(details.notificationMode == .mute)
        port.fail(with: .forbidden)
        await model.setNotificationMode(.allMessages)
        guard case .loaded(let after, _) = model.content else { Issue.record("not loaded"); return }
        #expect(after.notificationMode == .mute)
        #expect(model.actionError == "You don't have permission to do that.")
    }

    @Test("leaving reports success; a failure is shown and the room stays")
    func leaving() async throws {
        let (port, model, id) = try fixture()
        await model.load()
        port.fail(with: .network(retryable: true))
        await model.leave()
        #expect(!model.hasLeft)
        #expect(model.actionError != nil)
        port.fail(with: nil)
        await model.leave()
        #expect(model.hasLeft)
        #expect(port.leftRooms == [id])
    }

    @Test("leaving warns when the user is the only administrator of a room with others")
    func lastAdmin() async throws {
        let (_, model, _) = try fixture()
        await model.load()
        #expect(model.leavingStrandsRoom)
        let (_, other, _) = try fixture(members: [RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .administrator, isMe: true)], count: 0)
        await other.load()
        #expect(!other.leavingStrandsRoom)
    }
}

extension RoomDetailsViewModelTests {
    @Test("the member count falls back to the loaded members when the SDK count is 0")
    func countFallback() async throws {
        let (_, model, _) = try fixture(count: 0)
        await model.load()
        #expect(model.joinedMemberCount == 2)
        #expect(model.memberCountText == "2 members")
        let (_, solo, _) = try fixture(members: [RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .administrator, isMe: true)], count: 1)
        await solo.load()
        #expect(solo.memberCountText == "1 member")
    }
}

extension RoomDetailsViewModelTests {
    @Test("saving a name and topic is stored and shown; an empty name is refused; a failure is shown")
    func editDetails() async throws {
        let (port, model, _) = try fixture()
        await model.load()
        #expect(await model.saveDetails(name: "  ", topic: "x") == false)
        #expect(port.detailEdits.isEmpty && model.actionError == "The chat needs a name.")
        #expect(await model.saveDetails(name: " Renamed ", topic: "") == true)
        #expect(port.detailEdits.first?.name == "Renamed")
        guard case .loaded(let details, _) = model.content else { Issue.record("not loaded"); return }
        #expect(details.name == "Renamed" && details.topic == nil)
        port.fail(with: .forbidden)
        #expect(await model.saveDetails(name: "Again", topic: "t") == false)
        #expect(model.actionError == "You don't have permission to do that.")
    }

    @Test("inviting needs a complete Matrix ID")
    func inviting() async throws {
        let (port, model, _) = try fixture()
        await model.load()
        #expect(await model.invite("ann") == false)
        #expect(port.sentInvites.isEmpty && model.actionError != nil)
        #expect(await model.invite(" @ann:x.org ") == true)
        #expect(port.sentInvites.first?.map(\.rawValue) == ["@ann:x.org"])
        #expect(model.actionError == nil)
    }

    @Test("a room with more members than one page offers more, and a second page loads them all")
    func memberPaging() async throws {
        let many = (0..<450).map { RoomMemberInfo(userID: "@u\($0):x.org", displayName: "User \($0)", role: .user) }
        let (_, model, _) = try fixture(members: many, count: 450)
        await model.load()
        guard case .loaded(_, let first) = model.content else { Issue.record("not loaded"); return }
        #expect(first.count == 200)
        #expect(model.hasMoreMembers)
        await model.loadMoreMembers()
        await model.loadMoreMembers()
        guard case .loaded(_, let all) = model.content else { Issue.record("not loaded"); return }
        #expect(all.count == 450)
        #expect(!model.hasMoreMembers)
    }

    private struct PassThrough: ImagePreparing {
        func prepare(data: Data, filename: String) throws(HaloError) -> OutgoingImage {
            guard !data.isEmpty else { throw .invalidInput("EMPTY_IMAGE") }
            return OutgoingImage(data: data, filename: filename, mimeType: "image/png", width: 1, height: 1)
        }
    }

    @Test("changing the room photo uploads the prepared image; removing calls the port; failures are explained")
    func roomPhoto() async throws {
        let (port, _, id) = try fixture()
        let model = RoomDetailsViewModel(port: port, room: id, images: PassThrough())
        await model.load()
        #expect(!model.hasAvatar && model.localAvatar == nil)
        #expect(await model.changePhoto(Data([1, 2])))
        #expect(port.avatarUploads == [Data([1, 2])])
        #expect(model.hasAvatar && model.localAvatar == Data([1, 2]))
        #expect(await model.changePhoto(Data()) == false)
        #expect(model.actionError?.contains("couldn't be used") == true)
        await model.removePhoto()
        #expect(port.avatarRemovals == 1 && model.actionError == nil && !model.hasAvatar && model.localAvatar == nil)
        port.fail(with: .forbidden)
        #expect(await model.changePhoto(Data([3])) == false)
        #expect(model.actionError?.contains("permission") == true)
    }

    @Test("a direct chat without its own picture shows the other person's, which can't be removed as the room's")
    func directChatShowsPersonPhoto() async throws {
        let id = try RoomID("!dm:x.org")
        let own = MediaRef(token: "room-picture"), photo = MediaRef(token: "person")
        func details(_ membership: Membership = .joined, avatar: MediaRef? = nil) -> RoomDetails {
            RoomDetails(
                id: id, name: "Ben", topic: nil, isDirect: true, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages,
                avatar: avatar, membership: membership, personPhoto: photo)
        }
        #expect(details(.invited).shownAvatar == nil, "a stranger's photo isn't loaded before the user accepts")

        let port = FakeRoomPort(details: details(avatar: own))
        let model = RoomDetailsViewModel(port: port, room: id)
        func shown() -> MediaRef? { if case .loaded(let details, _) = model.content { details.shownAvatar } else { nil } }
        await model.load()
        #expect(shown() == own && model.hasAvatar)
        await model.removePhoto()
        #expect(shown() == photo && !model.hasAvatar)
        await model.setNotificationMode(.mute)
        #expect(shown() == photo, "changing something else keeps the photo")
    }

    @Test("avatar bytes come from the media loader; without one, or on failure, there are none")
    func avatarData() async throws {
        let (port, _, id) = try fixture()
        let ref = MediaRef(token: "a")
        let media = FakeMediaPort()
        media.add(ref, data: Data([7]))
        let withMedia = RoomDetailsViewModel(port: port, room: id, media: MediaLoader(port: media))
        #expect(await withMedia.avatarData(ref) == Data([7]))
        #expect(await withMedia.avatarData(MediaRef(token: "none")) == nil)
        #expect(await RoomDetailsViewModel(port: port, room: id).avatarData(ref) == nil)
    }

    @Test("loadGallery populates room media items and exportMediaFile writes sanitized temporary file (M9)")
    func roomMediaGalleryAndExport() async throws {
        let id = try RoomID("!gal:x.org")
        let ref = MediaRef(token: "photo-1")
        let item = RoomMediaItem(
            eventID: try EventID("$m1"),
            senderName: "Alice",
            timestamp: Date(timeIntervalSince1970: 500),
            attachment: MediaAttachment(kind: .image, body: "../../sunset.png", source: ref, size: 4))
        let details = RoomDetails(id: id, name: "Trips", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        let port = FakeRoomPort(details: details, gallery: [item])
        let mediaPort = FakeMediaPort()
        mediaPort.add(ref, data: Data([9, 8, 7, 6]))
        let model = RoomDetailsViewModel(port: port, room: id, media: MediaLoader(port: mediaPort))

        await model.loadGallery()
        #expect(model.galleryItems == [item] && model.galleryError == nil)

        let exported = try #require(await model.exportMediaFile(item))
        #expect(exported.lastPathComponent == "sunset.png")
        #expect(try Data(contentsOf: exported) == Data([9, 8, 7, 6]))
        #expect(mediaPort.fileCalls == 1 && mediaPort.contentCalls == 0, "gallery export streams via MediaPort.file")
        try? FileManager.default.removeItem(at: exported.deletingLastPathComponent())
    }

    @Test("room media gallery paginates across pages and closes when exhausted (M19-5)")
    func roomMediaGalleryPaging() async throws {
        let id = try RoomID("!gal-page:x.org")
        let items = try (1...5).map { index in
            RoomMediaItem(
                eventID: try EventID("$m\(index)"),
                senderName: "Alice",
                timestamp: Date(timeIntervalSince1970: TimeInterval(600 - index)),
                attachment: MediaAttachment(kind: .image, body: "photo\(index).jpg", source: MediaRef(token: "p\(index)")))
        }
        let details = RoomDetails(id: id, name: "Trips", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        let port = FakeRoomPort(details: details, gallery: items)
        let model = RoomDetailsViewModel(port: port, room: id)

        await model.loadGallery(limit: 2)
        #expect(model.galleryItems.map(\.eventID.rawValue) == ["$m1", "$m2"])
        #expect(model.hasMoreGallery)

        await model.loadMoreGallery(limit: 2)
        #expect(model.galleryItems.map(\.eventID.rawValue) == ["$m1", "$m2", "$m3", "$m4"])
        #expect(model.hasMoreGallery)

        await model.loadMoreGallery(limit: 2)
        #expect(model.galleryItems.map(\.eventID.rawValue) == ["$m1", "$m2", "$m3", "$m4", "$m5"])
        #expect(!model.hasMoreGallery)
    }

    @Test("exportEncryptedRoom validates passphrase, encrypts RoomExportDocument, and writes .halo-export.json (D32)")
    func encryptedRoomExport() async throws {
        struct ReverseEncryptor: RoomExportEncryptor {
            func encrypt(_ plaintext: Data, passphrase: String) throws(HaloError) -> Data {
                guard passphrase.count >= Self.minimumPassphraseLength else { throw .invalidInput("PASSPHRASE_TOO_SHORT") }
                return Data(plaintext.reversed())
            }
            func decrypt(_ archive: Data, passphrase: String) throws(HaloError) -> Data {
                Data(archive.reversed())
            }
        }

        let id = try RoomID("!exp:x.org")
        let details = RoomDetails(id: id, name: "Project / Alpha", topic: "Plans", isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        let msg = RoomExportMessage(
            eventID: "$e1",
            senderID: "@alice:x.org",
            senderName: "Alice",
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            kind: "text",
            body: "Ship it"
        )
        let port = FakeRoomPort(details: details, exportedMessages: [msg])
        let encryptor = ReverseEncryptor()
        let model = RoomDetailsViewModel(port: port, room: id, encryptor: encryptor)

        #expect(!model.canExportEncryptedRoom, "nothing is offered before the chat's encryption is known")
        await model.load()
        #expect(model.canExportEncryptedRoom)
        let open = RoomDetailsViewModel(
            port: FakeRoomPort(details: RoomDetails(id: id, name: "Open", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2, notificationMode: .allMessages)),
            room: id, encryptor: encryptor)
        await open.load()
        #expect(!open.canExportEncryptedRoom, "an encrypted export of an unencrypted chat promises too much")


        // Short passphrase is rejected before writing anything.
        let rejected = await model.exportEncryptedRoom(passphrase: "short")
        #expect(rejected == nil)
        #expect(model.roomExportError != nil)

        // Valid passphrase produces a sanitized .halo-export.json archive containing the encrypted RoomExportDocument.
        let result = try #require(await model.exportEncryptedRoom(passphrase: "strong-passphrase"))
        #expect(model.roomExportError == nil)
        #expect(result.messageCount == 1)
        #expect(result.url.lastPathComponent == "Project _ Alpha.halo-export.json")

        let archive = try Data(contentsOf: result.url)
        let plaintext = try encryptor.decrypt(archive, passphrase: "strong-passphrase")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(RoomExportDocument.self, from: plaintext)
        #expect(decoded.roomID == id.rawValue)
        #expect(decoded.roomName == "Project / Alpha")
        #expect(decoded.roomTopic == "Plans")
        #expect(decoded.messages == [msg])
        try? FileManager.default.removeItem(at: result.url.deletingLastPathComponent())
    }

    @Test("load recovers after a failure and dismissActionError clears an action error")
    func retryAndDismiss() async throws {
        let (port, _, id) = try fixture()
        port.fail(with: .network(retryable: true))
        let model = RoomDetailsViewModel(port: port, room: id)
        await model.load()
        if case .failed = model.content {} else { Issue.record("expected failed") }
        port.fail(with: nil)
        await model.load()
        if case .loaded = model.content {} else { Issue.record("expected loaded on retry") }
        port.fail(with: .forbidden)
        await model.removePhoto()
        #expect(model.actionError != nil)
        model.dismissActionError()
        #expect(model.actionError == nil)
    }

    @Test("refresh picks up updated permissions without a sleep workaround (TD-13)")
    func refreshUpdatesMissingPermissions() async throws {
        let id = try RoomID("!new:x.org")
        let initial = RoomDetails(id: id, name: "New", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 1, notificationMode: .allMessages, canEditDetails: false, canInvite: false)
        let updated = RoomDetails(id: id, name: "New", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 1, notificationMode: .allMessages, canEditDetails: true, canInvite: true)
        let port = FakeRoomPort(details: initial)
        let model = RoomDetailsViewModel(port: port, room: id)
        await model.load()
        port.setDetails(updated)
        await model.refresh()
        guard case .loaded(let finalDetails, _) = model.content else { Issue.record("not loaded"); return }
        #expect(finalDetails.canEditDetails && finalDetails.canInvite)
    }
}

extension RoomDetailsViewModelTests {
    @Test("the info page shows the four newest photos and videos; the media page groups them by month and keeps files apart")
    func recentPhotosAndMonths() async throws {
        let id = try RoomID("!m:x.org")
        let kinds: [MediaKind] = [.image, .file, .video, .image, .audio, .image, .image]
        let items = try kinds.enumerated().map { index, kind in
            RoomMediaItem(
                eventID: try EventID("$m\(index)"), senderName: "Ann",
                timestamp: Date(timeIntervalSince1970: 1_767_225_600 - Double(index) * 20 * 86_400),  // 1 Jan 2026, then every 20 days back
                attachment: MediaAttachment(kind: kind, body: "f\(index)", source: MediaRef(token: "t\(index)")))
        }
        let details = RoomDetails(id: id, name: "Trips", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        let model = RoomDetailsViewModel(port: FakeRoomPort(details: details, gallery: items), room: id)
        await model.loadRecentMedia()
        #expect(model.recentPhotos.map(\.eventID.rawValue) == ["$m0", "$m2", "$m3", "$m5"])
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        #expect(model.months(of: .photos, calendar: utc).map(\.id) == ["2026-01", "2025-11", "2025-09"])
        #expect(model.months(of: .files, calendar: utc).flatMap(\.items).map(\.attachment.body) == ["f1"])
    }

    @Test("older media still loads after the info page showed the newest and let its session go")
    func mediaPageAfterInfoPage() async throws {
        let id = try RoomID("!m:x.org")
        let items = try (0..<40).map { index in
            RoomMediaItem(
                eventID: try EventID("$m\(index)"), senderName: "Ann", timestamp: Date(timeIntervalSince1970: Double(1_000 - index)),
                attachment: MediaAttachment(kind: .image, body: "p\(index)", source: MediaRef(token: "t\(index)")))
        }
        let details = RoomDetails(id: id, name: "Trips", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages)
        let model = RoomDetailsViewModel(port: FakeRoomPort(details: details, gallery: items), room: id)
        await model.loadRecentMedia()
        #expect(model.galleryItems.count == 30 && model.hasMoreGallery)
        await model.openGallery()
        await model.loadMoreGallery()
        #expect(model.galleryItems.count == 40)
        await model.leaveGallery()
        #expect(model.galleryItems.count == 40, "going back keeps what the info page shows")
    }

    @Test("Mute switches off, and back to what was set before")
    func muteRestoresMode() async throws {
        let (port, model, _) = try fixture()
        await model.load()
        await model.setNotificationMode(.mentionsAndKeywords)
        await model.toggleMute()
        await model.toggleMute()
        #expect(port.modeChanges == [.mentionsAndKeywords, .mute, .mentionsAndKeywords])
    }

    @Test("inviteLinkURL is exposed only for group chats and DM peer block toggles ignored state")
    func inviteLinkAndDirectPeerBlock() async throws {
        let groupID = try RoomID("!group:x.org")
        let groupPort = FakeRoomPort(
            details: RoomDetails(id: groupID, name: "Team", topic: nil, isDirect: false, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages),
            members: [RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .administrator, isMe: true)]
        )
        let groupModel = RoomDetailsViewModel(port: groupPort, room: groupID)
        await groupModel.load()
        #expect(groupModel.inviteLinkURL?.absoluteString == "https://matrix.to/#/!group:x.org")
        #expect(groupModel.directPeer == nil && !groupModel.canToggleDirectBlock)

        let dmID = try RoomID("!dm:x.org")
        let peerID = try UserID("@bob:x.org")
        let profiles = FakeProfilePort(ignored: [])
        let dmPort = FakeRoomPort(
            details: RoomDetails(id: dmID, name: "Bob", topic: nil, isDirect: true, isEncrypted: true, joinedMemberCount: 2, notificationMode: .allMessages),
            members: [
                RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .user, isMe: true),
                RoomMemberInfo(userID: "@bob:x.org", displayName: "Bob", role: .user),
            ]
        )
        var ignoreChanged = 0
        let dmModel = RoomDetailsViewModel(
            port: dmPort, room: dmID, profiles: profiles,
            onIgnoreChanged: { @Sendable in await MainActor.run { ignoreChanged += 1 } }
        )
        await dmModel.load()
        #expect(dmModel.inviteLinkURL == nil)
        #expect(dmModel.directPeer?.userID == peerID.rawValue && dmModel.canToggleDirectBlock)
        #expect(!dmModel.isDirectPeerBlocked)

        await dmModel.toggleDirectPeerBlock()
        #expect(dmModel.isDirectPeerBlocked && profiles.ignored == [peerID])
        await dmModel.toggleDirectPeerBlock()
        #expect(!dmModel.isDirectPeerBlocked && profiles.ignored.isEmpty)
        #expect(ignoreChanged == 2)
    }

    @Test("RoomInviteViewModel excludes existing members and self, supports selection and manual Matrix ID")
    func roomInviteViewModelFilteringAndSelection() async throws {
        let ann = UserSummary(id: try UserID("@a:x.org"), displayName: "Ann")
        let bob = UserSummary(id: try UserID("@b:x.org"), displayName: "Bob")
        let carol = UserSummary(id: try UserID("@c:x.org"), displayName: "Carol")
        let chats = FakeChatCreationPort(directory: [ann, bob, carol], people: [ann, bob, carol])
        var sent: [[UserID]] = []
        let invite = RoomInviteViewModel(
            chats: chats,
            existingMemberIDs: [bob.id.rawValue],
            ownUserID: ann.id,
            onInvite: { ids in sent.append(ids); return nil }
        )
        await invite.loadPeople()
        #expect(invite.listed.map(\.id) == [carol.id])

        invite.toggle(carol)
        #expect(invite.canInvite && invite.inviteButtonTitle == "Invite (1)")
        #expect(await invite.sendInvites())
        #expect(sent == [[carol.id]])

        invite.toggle(carol)
        invite.query = "@new:x.org"
        #expect(invite.typedUser?.id.rawValue == "@new:x.org")
        #expect(await invite.sendInvites())
        #expect(sent.last?.map(\.rawValue) == ["@new:x.org"])
    }

    @Test("enableEncryption respects admin permission, refreshes state on success, and reports failures")
    func enableEncryptionFlow() async throws {
        let room = try RoomID("!plain:x.org")
        let rooms = FakeRoomPort(
            details: RoomDetails(id: room, name: "Plain", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2, notificationMode: .allMessages),
            members: [RoomMemberInfo(userID: "@a:x.org", displayName: "Ann", role: .administrator, isMe: true)]
        )
        let admin = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), canEnableEncryption: true, isEncrypted: false))
        let model = RoomDetailsViewModel(port: rooms, room: room, admin: admin)
        await model.load()
        #expect(model.adminState.canEnableEncryption)

        admin.failWrites(with: .forbidden)
        let failed = await model.enableEncryption()
        #expect(!failed && model.actionError == "You aren't allowed to turn on encryption in this chat.")
        #expect(model.adminState.canEnableEncryption)

        admin.failWrites(with: nil)
        let ok = await model.enableEncryption()
        #expect(ok && model.actionError == nil && admin.enabledEncryptionRooms == [room])
        #expect(!model.adminState.canEnableEncryption && model.adminState.isEncrypted)

        let second = await model.enableEncryption()
        #expect(!second && admin.enabledEncryptionRooms.count == 1)
    }
}
