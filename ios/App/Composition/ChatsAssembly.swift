import FeatureMedia
import FeatureProfile
import FeatureRoomDetails
import FeatureRoomList
import FeatureStickers
import FeatureTimeline
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPlatform

extension AppRoot {
    /// The "New chat" sheet; `onCreated` gets the room to open.
    func makeNewChat(
        onCreated: @escaping @MainActor (RoomID) -> Void,
        onPreviewRoom: (@MainActor (String) -> Void)? = nil
    ) -> NewChatViewModel {
        NewChatViewModel(
            port: chatCreation,
            publicRooms: publicRoomsPort,
            ownUserID: signedInUser,
            avatar: { [roomList] in await roomList.avatarData($0) },
            onPreviewPublicRoom: onPreviewRoom,
            onCreated: onCreated
        )
    }

    /// Global media gallery opened from the preset non-Matrix room entry in the room list.
    func makeGlobalMediaGallery() -> GlobalMediaGalleryViewModel {
        GlobalMediaGalleryViewModel(rooms: roomCoordinator, roomPort: roomPort, media: media, log: log.with(category: .ui))
    }

    /// The profile sheet of a room member; `nil` when the member's ID is not valid.
    func makeUserProfile(member: RoomMemberInfo, in room: RoomID? = nil, onOpenRoom: @escaping @MainActor (RoomID) -> Void) -> UserProfileViewModel? {
        guard let user = try? UserID(member.userID) else { return nil }
        let context = reportContext
        let makeReport: (@MainActor (String) -> ReportModel?)? = if let room, !member.isMe, let context {
            { [roomPort, profilePort, roomCoordinator, search] displayName in
                let followUp = ReportModel.FollowUp(name: displayName, activity: .viewProfile) { () async throws(HaloError) in
                    try await profilePort.ignore(user)
                    await roomCoordinator.refreshIgnoredUsers()
                    await search.refreshIgnoredUsers()
                }
                return ReportModel(subject: .room, room: room, rooms: roomPort, context: context, followUp: followUp)
            }
        } else {
            nil
        }
        return UserProfileViewModel(
            profiles: profilePort, chats: chatCreation, user: user, roomDisplayName: member.displayName,
            isMe: member.isMe, avatar: member.avatar, media: media,
            onIgnoreChanged: { [roomCoordinator, search] in
                await roomCoordinator.refreshIgnoredUsers()
                await search.refreshIgnoredUsers()
            },
            makeReport: makeReport,
            onOpenRoom: onOpenRoom
        )
    }

    /// Where reports go and Halo's support address (`HALO_SUPPORT_ADDRESS`, empty omits it); `nil` before sign-in.
    var reportContext: ReportContext? {
        ReportContext(account: signedInUser, supportAddress: Bundle.main.object(forInfoDictionaryKey: "HaloSupportAddress") as? String)
    }

    /// The room's display name for the timeline's title; `nil` while the list doesn't know it.
    func roomName(_ room: RoomID) async -> String? {
        await roomCoordinator.rooms.first { $0.id == room }?.name
    }

    func makeRoomDetails(room: RoomID) -> RoomDetailsViewModel {
        let model = RoomDetailsViewModel(
            port: roomPort, room: room, images: ImagePreparer(maximumDimension: 512),
            media: media, encryptor: CryptoKitRoomExportEncryptor(),
            chats: chatCreation,
            profiles: profilePort,
            admin: roomAdminPort,
            ownUserID: signedInUser,
            onIgnoreChanged: { [roomCoordinator, search] in
                await roomCoordinator.refreshIgnoredUsers()
                await search.refreshIgnoredUsers()
            }
        )
        model.reportContext = reportContext
        model.backgrounds = roomBackgrounds
        return model
    }

    func makeRoomThreads(room: RoomID) -> RoomThreadsViewModel {
        RoomThreadsViewModel(port: roomPort, room: room, media: media)
    }

    func makeCreateSpace(onCreated: @escaping @MainActor (RoomID) -> Void) -> CreateSpaceViewModel {
        CreateSpaceViewModel(port: spacePort, onCreated: onCreated)
    }

    func makeSpaceHome(spaceID: RoomID) -> SpaceHomeViewModel {
        let initial = roomList.joinedSpaces.first { $0.id == spaceID }
        return SpaceHomeViewModel(
            spaceID: spaceID,
            port: spacePort,
            initialSummary: initial,
            availableRooms: roomList.allJoinedRows,
            prepareAvatar: { data in
                guard let image = try? ImagePreparer(maximumDimension: 512).prepare(data: data, filename: "space-avatar") else { return nil }
                return (image.mimeType, image.data)
            }
        )
    }

    /// Preview sheet for joining, knocking on, or managing a room by ID or alias.
    func makeRoomPreview(address: String, focusEvent: EventID? = nil) -> RoomPreviewViewModel {
        RoomPreviewViewModel(address: address, focusEvent: focusEvent, rooms: roomPort, chats: chatCreation)
    }

    /// List of `.knocked`, `.left`, and `.banned` rooms so no room can remain stuck.
    func makeInactiveRooms() -> InactiveRoomsViewModel {
        InactiveRoomsViewModel(roomPort: roomPort, chats: chatCreation)
    }

    /// A view model for the timeline of `room`; each screen gets its own coordinator and session.
    func makeTimeline(room: RoomID, threadRoot: EventID? = nil) -> TimelineViewModel {
        let coordinator = TimelineCoordinator(port: timelinePort, room: room, threadRoot: threadRoot)
        let readThroughClosure: (@Sendable () async -> Date?)? = threadRoot == nil
            ? { @Sendable [roomCoordinator] in await roomCoordinator.rooms.first { $0.id == room }?.ownReadThrough }
            : nil
        let model = TimelineViewModel(
            coordinator: coordinator,
            media: media,
            previewsAllowed: { [previewPolicy] in await previewPolicy.previewsAllowed(in: room) },
            receipts: threadRoot == nil ? receipts : nil,
            room: room,
            drafts: threadRoot == nil ? drafts : nil,
            images: ImagePreparer(),
            videos: VideoPreparer(),
            readThrough: readThroughClosure,
            lifecycle: TimelineLifecycleModel(room: makeRoomLifecycle(room)),
            dependencies: makeTimelineDependencies(room)
        )
        configure(model)
        return model
    }

    private func makeTimelineDependencies(_ room: RoomID) -> TimelineDependencies {
        TimelineDependencies(
            ownUserID: signedInUser,
            preferences: preferences,
            customEffects: customEffects,
            linkPreviews: linkPreviews,
            sendsTypingNotices: { [preferences] in preferences.sendTypingNotices },
            makeReport: makeMessageReport(room),
            forwarder: ForwardCoordinator(timeline: timelinePort, media: MatrixMediaPort(session: matrixSession)),
            loadForwardTargets: { @Sendable [roomCoordinator] in
                let allRooms = await roomCoordinator.rooms
                let sourceIsEncrypted = allRooms.first { $0.id == room }?.isEncrypted ?? false
                let targets = allRooms
                    .filter { $0.membership == .joined }
                    .map { summary in
                        ForwardTarget(
                            id: summary.id,
                            name: summary.name ?? String(localized: "Unnamed room"),
                            isDirect: summary.isDirect,
                            isEncrypted: summary.isEncrypted,
                            avatar: summary.listAvatar
                        )
                    }
                return (sourceIsEncrypted, targets)
            },
            reminders: reminderEnvironment,
            scheduling: schedulingEnvironment(room),
            transcripts: voiceTranscripts,
            translations: .init(port: services.translation, target: { Locale.preferredLanguages.first ?? "en" }),
            stickers: stickers,
            emojiStatuses: emojiStatusDirectory,
            encryption: encryption
        )
    }

    /// Builds the report sheet's model for a message of `room`; `nil` when this account can't report.
    private func makeMessageReport(_ room: RoomID) -> (@MainActor (EventID, String?, String?) -> ReportModel)? {
        guard let context = reportContext else { return nil }
        return { [roomPort, profilePort, roomCoordinator, search] event, senderID, senderName in
            let sender = senderID.flatMap { try? UserID($0) }
            let followUp = sender.map { user in
                ReportModel.FollowUp(name: senderName ?? user.rawValue, activity: .viewProfile) { () async throws(HaloError) in
                    try await profilePort.ignore(user)
                    await roomCoordinator.refreshIgnoredUsers()
                    await search.refreshIgnoredUsers()
                }
            }
            return ReportModel(subject: .message(event), room: room, rooms: roomPort, context: context, followUp: followUp)
        }
    }

    private func makeRoomLifecycle(_ room: RoomID) -> TimelineLifecycleModel.Room {
        .init(
            banner: { [roomPort] in
                guard let details = try? await roomPort.details(room) else { return nil }  // best-effort: unread lifecycle defaults to active room
                return RoomLifecyclePolicy.banner(membership: details.membership, successor: details.successor, roomID: room)
            },
            isEncrypted: { [roomCoordinator] in await roomCoordinator.rooms.first { $0.id == room }?.isEncrypted },
            leaveAndForget: { [roomPort] () async throws(HaloError) in
                try await roomPort.leave(room)
                try? await roomPort.forget(room)  // best-effort: some servers auto-forget on leave
            },
            forget: { [roomPort] () async throws(HaloError) in try await roomPort.forget(room) },
            cancelJoinRequest: { [roomPort] () async throws(HaloError) in
                try await roomPort.leave(room)
                try? await roomPort.forget(room)  // best-effort: some servers auto-forget cancelled knocks
            })
    }

    /// The settings a model reads when it is shown; set again on a model started ahead, as they may have changed meanwhile.
    private func configure(_ model: TimelineViewModel) {
        model.klipy = klipy.isAvailable ? klipy : nil
        model.mediaState.onAvatarShown = { [notificationAvatars] avatar in Task { await notificationAvatars.publish(avatar) } }
    }

    /// The view model of a room screen: the one started when the room was chosen in the chat list, so the first
    /// frame has rows; otherwise a new one. A room opened at a message always gets a new one.
    func makeRoomTimeline(room: RoomID, jumpTo: EventID?) -> TimelineViewModel {
        if jumpTo == nil, let started = preparedTimelines.take(room) {
            configure(started)
            return started
        }
        let model = makeTimeline(room: room)
        model.navigation.initialEvent = jumpTo
        return model
    }

    /// A KLIPY grid (GIFs or stickers) for the timeline of `room`; `nil` without a KLIPY key. Sending goes through that
    /// timeline's view model as a message holding the KLIPY URL.
    func makeKlipyPanel(_ kind: KlipyKind, timeline: TimelineViewModel) -> KlipyPanelModel? {
        guard klipy.isAvailable else { return nil }
        return KlipyPanelModel(kind: kind, catalog: klipy) { item throws(HaloError) in try await timeline.sendKlipy(item) }
    }

    /// The sticker panel for the timeline of `room`; sending goes through that timeline's view model.
    func makeStickerPanel(room: RoomID, timeline: TimelineViewModel) -> StickerPanelViewModel {
        let creator = StickerPackCreator(
            port: MatrixStickerPackCreationPort(session: matrixSession),
            preparer: ImagePreparer(maximumDimension: 512)
        )
        return StickerPanelViewModel(
            library: stickers, media: media, room: room,
            newPack: { done in NewPackViewModel(creator: creator, onCreated: done) },
            notice: StickerPanelViewModel.EncryptionNotice(
                roomIsEncrypted: { [roomCoordinator] in await roomCoordinator.rooms.first { $0.id == room }?.isEncrypted ?? false },
                isAcknowledged: { UserDefaults.standard.bool(forKey: "halo.stickers.encryptionNoticeSeen") },
                acknowledge: { UserDefaults.standard.set(true, forKey: "halo.stickers.encryptionNoticeSeen") }
            ),
            send: { sticker throws(HaloError) in try await timeline.sendSticker(sticker) },
            log: log.with(category: .stickers)
        )
    }
}
