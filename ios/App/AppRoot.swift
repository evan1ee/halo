import AppIntents
import FeatureCards
import FeatureOnboarding
import FeatureRoomList
import FeatureTimeline
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import HaloPlatform
import Synchronization
import UIKit

/// Composition root object graph.
///
/// Builds platform and adapter implementations behind domain ports once at launch. Feature factories and
/// lifecycle routines live in `App/Composition/*Assembly.swift`.
///
/// One `AppRoot` is one account's scope (see `docs/ARCHITECTURE_RATIONALE.md`, ADR-0031): its SDK client, coordinators, ports and view models. What the whole
/// process shares (preferences, App Lock, logging, the Keychain, the account registry) lives in `AppServices`, reached
/// through the forwarding properties below so the screens keep reading `root.…`.
@MainActor
final class AppRoot {
    let services: AppServices
    var preferencesPort: any PreferencesPort { services.preferencesPort }
    var preferences: PreferencesStore { services.preferences }
    var customEffects: CustomEffectStore { services.customEffects }
    /// App Lock: the lock screen, the delay, and the check through Face ID, Touch ID or the passcode.
    var appLock: AppLockCoordinator { services.appLock }
    let auth: AuthViewModel
    let roomList: RoomListViewModel
    /// The "Send to…" sheet for what the share extension staged.
    let shareHandoff: ShareHandoffViewModel
    /// Chats offered to Siri, Shortcuts and Spotlight while the person allows it.
    var chatShortcuts: ChatShortcutPublisher { services.chatShortcuts }
    /// An outside request (Siri, Shortcuts, Spotlight) to open a chat; the root view consumes it.
    var openChat: OpenChatRequest { services.openChat }
    /// The chats the active Focus allows.
    var focus: FocusFilterState { services.focus }
    let sync: SyncCoordinator
    let recovery: RecoveryViewModel
    /// Whether this device is verified and has its keys; `recovery` shows it, open chats explain unreadable messages with it.
    let encryption: EncryptionCoordinator
    /// `nil` when no push gateway is configured (Beta/Release until one is deployed).
    let push: PushCoordinator?
    let readState: ReadStateCoordinator
    let receipts: ReadReceiptCoordinator
    let drafts: DraftCoordinator
    /// "Remind me" about a message; empty until the account is signed in.
    let reminders = ReminderCoordinator()
    /// Messages the homeserver sends later (ADR-0042); empty until the account is signed in.
    let scheduledSend: ScheduledSendCoordinator
    /// What voice messages say; empty until the account is signed in.
    let voiceTranscripts: VoiceTranscriptCoordinator
    /// What the person chose to see behind each chat; empty until the account is signed in.
    let roomBackgrounds = RoomBackgroundStore()
    let stickers: StickerLibrary
    let stickerPackManager: StickerPackManager
    /// KLIPY GIFs and stickers; unavailable when the build has no `HALO_KLIPY_API_KEY`.
    let klipy = KlipyCatalog(port: KlipyClient.configured())
    /// Link previews through the homeserver, asked only while Settings → Privacy → Link previews is on.
    let linkPreviews: LinkPreviewCoordinator
    /// Chats open under a pushed page (Room info, a thread), closed when they leave the stack.
    let coveredTimelines = CoveredTimelines<ChatsRoute>()
    /// The timeline of a room chosen in the chat list, started before its screen is pushed.
    lazy var preparedTimelines = PreparedTimelines { [unowned self] room in makeTimeline(room: room) }
    private var memoryWarning: (any NSObjectProtocol)?

    /// This account's unread counts in the App Group; the combined view before it signed in.
    var attentionCache: AttentionCache {
        accountHash.value.map { AttentionCache(suiteName: services.suite, account: $0) } ?? services.attentionCache
    }
    /// The `AccountHash` of the account signed in here, read by the badge off the main actor.
    let accountHash: AccountHashBox
    let activeRecords = ActiveRecordsBox()
    let timelinePort: MatrixTimelinePort
    /// Whose changed identity the person hasn't accepted: shown in chats, and nothing of theirs counts in a points ledger.
    let identityWatch: MatrixIdentityWatch
    let roomListPort: MatrixRoomListPort
    let sessionCoordinator: SessionCoordinator
    let matrixSession: MatrixSessionPort
    /// The accounts on this device and the active one, in the App Group for the extensions.
    var accountRegistry: any AccountRegistryPort { services.accountRegistry }
    /// Tracks Low Power Mode, thermal state, and network reachability for sync and background scheduling.
    private let deviceConditionsBox = DeviceConditionsBox()
    private var deviceConditions: DeviceConditions?
    private var conditionUpdateTask: Task<Void, Never>?
    /// Whether protected data (the search index file) is readable, and the lock/unlock calls into search.
    var searchLock: ProtectedData?
    let media: MediaLoader
    /// Copies people's photos for the notification extension.
    lazy var notificationAvatars = NotificationAvatarPublisher(media: media) { [weak self] in
        guard let self, let account = accountHash.value, !appLock.isEnabled else { return nil }
        let flag = services.appLockFlag
        return .init(
            store: NotificationAvatarStore(root: NotificationAvatarStore.defaultRoot(), account: account, isLocked: { flag.isEnabled }),
            account: account, lockCount: appLock.timesTurnedOn)
    }
    let previewPolicy: any MediaPreviewPolicyPort
    let roomPort: MatrixRoomPort
    let spacePort: MatrixSpacePort
    let roomAdminPort: MatrixRoomAdminPort
    let publicRoomsPort: MatrixPublicRoomsPort
    let chatCreation: MatrixChatCreationPort
    let profilePort: MatrixProfilePort
    /// One cache for every chat, so a person's status is asked for once.
    let emojiStatusDirectory: EmojiStatusDirectory
    let notificationDefaultsPort: MatrixNotificationDefaultsPort
    let notificationKeywordsPort: MatrixNotificationKeywordsPort
    let devicesPort: MatrixDevicesPort
    let deviceLink: DeviceLinkCoordinator
    let passwordPort: MatrixAccountPasswordPort
    let deactivationPort: MatrixAccountDeactivationPort
    let registrationPort: MatrixRegistrationPort
    let inviteBlockingPort: MatrixInviteBlockingPort
    let accountPagePort: MatrixAccountPagePort
    let storage: StorageCoordinator
    let search: MessageSearchEngine
    let roomCoordinator: RoomListCoordinator
    /// Matrix links from taps in messages and from outside; asks before joining or starting a chat.
    lazy var matrixLinks = MatrixLinkCoordinator(
        isSignedIn: { [unowned self] in if case .signedIn = auth.screen { true } else { false } },
        joinedRooms: { [unowned self] in Set(await roomCoordinator.rooms.filter { $0.membership == .joined }.map(\.id)) },
        chats: chatCreation
    )
    /// Reply and Mark as read on a notification, also when iOS starts Halo in the background for them.
    lazy var notificationActions = NotificationActionCoordinator(
        send: { [unowned self] text, room throws(HaloError) in
            try await SiriSendCoordinator(session: sessionCoordinator, timelines: timelinePort).send(text: text, to: room)
        },
        markRead: { [unowned self] room, time throws(HaloError) in
            guard await sessionIsReady() else { throw HaloError.unauthorized(soft: false) }
            try await receipts.markRoomRead(room, latestEventTime: time)
        },
        keepDraft: { [unowned self] text, room in await drafts.save(text, for: room) }
    )
    /// LifeShare for the signed-in account; `nil` while signed out or without a database.
    var lifeShare: LifeShareCoordinator?
    /// Halo Cards for the signed-in account; `nil` while signed out. Built with the account's search index.
    var cards: CardCoordinator?
    /// The same index, for To-dos, Expenses and the chats' dashboards.
    var listIndex: (any CardIndexPort & ListIndexPort)?
    /// The dashboards of the chats on screen.
    let roomDashboards = RoomDashboards()
    /// How many cards wait for an answer, for the chat list.
    let waitingCards = WaitingCardsModel()
    let dueTodos = DueTodoCoordinator()
    /// Halo Badge for the signed-in account; `nil` while signed out or without a database.
    var haloBadges: HaloBadgeService?
    /// The signed-in account, once the session is ready (kept out of "New chat" results).
    var signedInUser: UserID?
    /// The signed-in Matrix ID, for the avatar's initial before the display name is known.
    var signedInUserID: String? { signedInUser?.rawValue }
    var log: HaloLog { services.log }
    var ringLog: RingLogSink { services.ringLog }
    /// Apple's own crash, hang and performance reports, on this device only; exported with the diagnostics.
    var metricPayloads: MetricPayloadStore { services.metricPayloads }
    var webAuth: WebAuthSessionPresenter { services.webAuth }
    var auditPort: (any AuditEventPort)?
    /// Running performance signposts; dropped, not ended, when the measured path didn't happen.
    var coldStart: HaloSignpost.Running?
    var roomOpen: HaloSignpost.Running?
    var roomFirstRows: HaloSignpost.Running?
    /// The room whose chat-list row was just tapped: its timing began at the tap, not when it reached the navigation path.
    var roomChosen: RoomID?
    private(set) var hasBegun = false
    /// A scope made for the "Add account" sign-in: it restores nothing and may not add an account that is already
    /// here. It becomes an ordinary scope once its session is ready.
    var isAddingAccount: Bool
    /// The shell that owns this scope; told when its session becomes ready or ends.
    weak var shell: AppShell?
    /// The chats navigation of this account, kept while another account is on screen.
    var savedNavigation: ChatsRouter?
    var followTask: Task<Void, Never>?
    /// - Parameters:
    ///   - services: what the process shares.
    ///   - account: the account this scope restores; `nil` restores whoever the legacy single-account session item holds
    ///     or shows sign-in.
    init(services: AppServices, account: AccountID?, addingAccount: Bool = false) {
        self.services = services
        isAddingAccount = addingAccount
        let suite = services.suite
        let accountHash = AccountHashBox()
        accountHash.value = account.map { AccountHash.of($0) }
        self.accountHash = accountHash
        let preferencesPort = services.preferencesPort
        let preferences = services.preferences
        let log = services.log
        let scheduledSend = ScheduledSendCoordinator(log: log)
        self.scheduledSend = scheduledSend
        let voiceTranscripts = VoiceTranscriptCoordinator(speech: services.speech, isEnabled: { [preferences = services.preferences] in preferences.transcribesVoiceMessages })
        self.voiceTranscripts = voiceTranscripts
        let keychain = services.keychain
        let conditionsBox = deviceConditionsBox
        let sessionKeychain = SessionKeychain(keychain: keychain)
        let session = MatrixSessionPort(
            baseDirectory: HaloShared.storeDirectory(),
            readStoredSession: { user in sessionKeychain.read(user) },
            // Written inside the SDK's refresh lock, so the notification extension that refreshes next reads this pair.
            persistRefreshedSession: { refreshed in sessionKeychain.persistRefreshed(refreshed) },
            syncConditions: { conditionsBox.syncConditions },
            offlineDisproved: { conditionsBox.current?.restartNetworkMonitor() },
            mediaRetention: { preferencesPort.load().mediaCacheRetention }
        )
        matrixSession = session
        let sessionCoordinator = SessionCoordinator(port: session, keychain: keychain, account: account, log: log)
        self.sessionCoordinator = sessionCoordinator

        let profilePort = MatrixProfilePort(session: session)
        self.profilePort = profilePort
        emojiStatusDirectory = EmojiStatusDirectory(profiles: profilePort)
        self.notificationDefaultsPort = MatrixNotificationDefaultsPort(session: session)
        self.notificationKeywordsPort = MatrixNotificationKeywordsPort(session: session)
        self.devicesPort = MatrixDevicesPort(session: session)
        self.deviceLink = DeviceLinkCoordinator(port: MatrixDeviceLinkPort(session: session, allowsLocalHTTP: Self.allowsLocalNetworking), log: log)
        self.publicRoomsPort = MatrixPublicRoomsPort(session: session)
        self.passwordPort = MatrixAccountPasswordPort(session: session)
        self.deactivationPort = MatrixAccountDeactivationPort(session: session)
        self.registrationPort = MatrixRegistrationPort(allowsLocalHTTP: Self.allowsLocalNetworking)
        self.inviteBlockingPort = MatrixInviteBlockingPort(session: session)
        self.accountPagePort = MatrixAccountPagePort(session: session, allowsLocalHTTP: Self.allowsLocalNetworking)

        let recordsBox = activeRecords
        let roomListPort = MatrixRoomListPort(
            session: session,
            hasRecords: { room in
                recordsBox.current?.all().contains { $0.roomID == room } ?? false
            },
            eventTimeCacheFile: HaloShared.eventTimeCacheFile()
        )
        self.roomListPort = roomListPort
        let roomCoordinator = RoomListCoordinator(
            port: roomListPort,
            loadsAllPages: true, hiddenRooms: MatrixHiddenRoomsPort(session: session), profiles: profilePort
        )
        self.roomCoordinator = roomCoordinator

        let receipts = ReadReceiptCoordinator(
            port: MatrixReadMarkerPort(session: session),
            privateReceipts: preferences.privateReceipts,
            log: log
        )
        self.receipts = receipts
        drafts = DraftCoordinator()
        let stickerPackPort = MatrixStickerPackPort(session: session)
        let stickers = StickerLibrary(
            packs: stickerPackPort,
            prefs: MatrixStickerPrefsPort(session: session)
        )
        self.stickers = stickers
        self.stickerPackManager = StickerPackManager(
            port: MatrixStickerPackManagementPort(session: session, packs: stickerPackPort),
            preparer: ImagePreparer(maximumDimension: 512),
            library: stickers
        )
        readState = ReadStateCoordinator(rooms: roomCoordinator, port: SystemBadge(suiteName: suite, account: { [accountHash] in accountHash.value }), receipts: receipts)

        let identityWatch = MatrixIdentityWatch(session: session, log: log)
        self.identityWatch = identityWatch
        timelinePort = MatrixTimelinePort(session: session, identities: identityWatch)
        let media = MediaLoader(port: MatrixMediaPort(session: session))
        self.media = media
        let linkPreviews = LinkPreviewCoordinator(
            port: MatrixLinkPreviewPort(session: session), settings: { preferencesPort.load().linkPreviewSettings })
        self.linkPreviews = linkPreviews
        storage = StorageCoordinator(
            port: MatrixStoragePort(
                session: session,
                haloDatabaseDirectory: HaloShared.storeDirectory().appendingPathComponent("halo", isDirectory: true)
            ),
            currentRetention: { preferencesPort.load().mediaCacheRetention },
            clearMemoryCaches: {
                media.clearCache()
                linkPreviews.reset()
                await MainActor.run { ImagePipeline.clearCache() }
            }
        )
        previewPolicy = MatrixMediaPreviewPolicyPort(session: session)
        roomPort = MatrixRoomPort(session: session)
        spacePort = MatrixSpacePort(session: session)
        roomAdminPort = MatrixRoomAdminPort(session: session)
        chatCreation = MatrixChatCreationPort(session: session)
        let encryption = EncryptionCoordinator(port: MatrixEncryptionPort(session: session), session: sessionCoordinator, log: log)
        self.encryption = encryption
        recovery = RecoveryViewModel(coordinator: encryption)
        let search = MessageSearchEngine(
            source: MatrixMessageIndexSource(session: session), rooms: roomCoordinator, profiles: profilePort, encryption: encryption,
            preferences: preferences, environment: MessageSearchEngine.environment(conditions: conditionsBox, log: log), log: log,
            coin: Self.coin(MatrixCoinTransport(session: session), identities: identityWatch), spoken: voiceTranscripts.spokenWords)
        search.onDeleted = { [voiceTranscripts] deletions in
            for (room, events) in deletions.events { await voiceTranscripts.messagesDeleted(events, in: room) }
            for room in deletions.left { await voiceTranscripts.roomLeft(room) }
        }
        voiceTranscripts.onChange = { [weak search] room in await search?.spokenWordsChanged(in: room) }
        self.search = search
        // The index file is unreadable while the phone is locked: it closes before and opens again after.
        searchLock = ProtectedData(
            willLock: { [weak search] in Task { @MainActor in await search?.phoneWillLock() } },
            didUnlock: { [weak search] in Task { @MainActor in await search?.phoneUnlocked() } })
        let gate = search.gate
        sync = SyncCoordinator(port: MatrixSyncPort(session: session), session: sessionCoordinator, beforeStart: { await gate.wait() })
        let push = Self.pushConfiguration().map {
            PushCoordinator(port: MatrixPushPort(session: session), session: sessionCoordinator, appID: $0.appID, gatewayURL: $0.gateway, accountTag: { user in AccountHash.of(user) })
        }
        self.push = push

        Task {
            await sessionCoordinator.setBeforeSignOut {
                // Started together: offline, sign-out waits once for all of them, not once for each.
                async let search: Void = search.stop()
                async let receipts: Void = receipts.flush()
                async let stickers: Void = stickers.flush()
                async let pusher: Void? = push?.unregister()
                // The server would send them after the sign-out all the same.
                async let scheduled: Int = scheduledSend.cancelAll()
                _ = await (search, receipts, stickers, pusher, scheduled)
            }
        }

        let webAuth = services.webAuth
        auth = AuthViewModel(
            coordinator: sessionCoordinator,
            registrationPort: registrationPort,
            runWebAuth: { url in
                await webAuth.authenticate(url: url, callbackScheme: "one.mbm.halo")
            },
            camera: SystemCameraAuthorizer()
        )
        roomList = RoomListViewModel(
            session: sessionCoordinator, rooms: roomCoordinator, readState: readState,
            sync: sync, receipts: receipts, actions: roomPort, spaces: spacePort, media: media, drafts: drafts
        )
        roomList.spokenWords = { [voiceTranscripts] audio, room in voiceTranscripts.words(for: audio, in: room) }
        shareHandoff = ShareHandoffViewModel(coordinator: ShareCoordinator(
            inbox: FileShareInbox(directory: HaloShared.shareInboxDirectory()), timelines: timelinePort
        ))
        services.siriSend.coordinator = SiriSendCoordinator(session: sessionCoordinator, timelines: timelinePort)

        // The adapter keeps the SDK timelines of the top rooms ready; skipped under Low Power Mode or thermal stress.
        roomList.warm = { [timelinePort, conditionsBox] rooms in
            guard !SyncEnergyPolicy.schedule(for: conditionsBox.syncConditions).pauseAuxiliaryWork else { return }
            await timelinePort.warm(rooms)
        }
        let readStateRef = readState
        let device = DeviceConditions { [weak self, session, readStateRef, conditionsBox] in
            Task { @MainActor in
                self?.applyDeviceConditions(session: session, readState: readStateRef, conditionsBox: conditionsBox)
                self?.search.conditionsChanged()
            }
        }
        deviceConditions = device
        conditionsBox.current = device
        applyDeviceConditions(session: session, readState: readStateRef, conditionsBox: conditionsBox)
        // Under memory pressure a timeline started for a room not yet pushed goes first.
        memoryWarning = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.preparedTimelines.dropAll()
                self?.linkPreviews.reset()
                self?.media.clearCache()  // the encoded pictures; ImagePipeline's decoded ones are the system's to purge
            }
        }
    }
}

extension AppRoot {
    /// Begins the `room-open` and `room-first-rows` signposts (a room is being opened); `chosen` when a chat-list row was tapped.
    func beginRoomOpen(chosen: RoomID? = nil) {
        roomChosen = chosen
        roomOpen = HaloSignpost.begin(.roomOpen)
        roomFirstRows = HaloSignpost.begin(.roomFirstRows)
    }

    /// Background refresh interval adapted to Low Power Mode and thermal state.
    nonisolated var backgroundRefreshInterval: TimeInterval {
        SyncEnergyPolicy.schedule(for: deviceConditionsBox.syncConditions).backgroundRefreshInterval
    }

    /// Serialises device-condition notifications so rapid transitions never apply stale low-energy flags out of order.
    fileprivate func applyDeviceConditions(
        session: MatrixSessionPort,
        readState: ReadStateCoordinator,
        conditionsBox: DeviceConditionsBox
    ) {
        let previous = conditionUpdateTask
        conditionUpdateTask = Task {
            await previous?.value
            await session.conditionsChanged()
            let pause = SyncEnergyPolicy.schedule(for: conditionsBox.syncConditions).pauseAuxiliaryWork
            await readState.setLowEnergyMode(pause)
        }
    }

    /// Starts everything that must run whenever the process runs, with or without a window: iOS launches the app in the
    /// background for a silent push or an app refresh without connecting a scene. Call it as often as you like.
    func begin() async {
        guard !hasBegun else { return }
        hasBegun = true
        if isAddingAccount {
            await sessionCoordinator.setMirrorsLegacy(false)
            await sessionCoordinator.setExcludedAccounts(Set(accountRegistry.load().profiles.map(\.id)))
            await sessionCoordinator.startNewAccount()
        }
        await push?.begin()
        await readState.begin()
        followTask = Task { await followReadIntents() }
        await sync.begin()
        await roomList.start()  // subscribes the room list, which the badge is computed from
        await recovery.start()  // before the banner exists: a hidden banner view runs no task
        await auth.start()
    }
}

extension AppRoot {
    /// Another account comes on screen: this one stops its sync loop and live work and keeps its client.
    func park() async {
        await setForeground(false)
        await sessionCoordinator.setMirrorsLegacy(false)
    }

    /// This account comes on screen: mirrors the legacy single-account session item so an older build would find it. The root view starts the rest.
    func becomeActive() async {
        emojiStatusDirectory.askAgain()  // this account was parked while another one may have changed its status
        await sessionCoordinator.setMirrorsLegacy(true)
    }

    /// Lets go of this account's client without signing out (beyond the warm limit, or a cancelled "Add account").
    func close() async {
        followTask?.cancel()
        followTask = nil
        await setForeground(false)
        await receipts.flush()
        await search.stop()
        await matrixSession.close()
    }
}

/// The `AccountHash` of the account a scope has signed in.
final class AccountHashBox: Sendable {
    private let state = Mutex<String?>(nil)
    var value: String? {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
}

final class ActiveRecordsBox: Sendable {
    private let value = Mutex<(any NotificationRecordPort)?>(nil)
    var current: (any NotificationRecordPort)? {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

final class DeviceConditionsBox: Sendable {
    private let value = Mutex<DeviceConditions?>(nil)
    var current: DeviceConditions? {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }

    var syncConditions: SyncEnergyPolicy.Conditions {
        guard let snap = current?.snapshot else { return .init() }
        return SyncEnergyPolicy.Conditions(lowPower: snap.lowPower, isHot: snap.isHot, offline: snap.offline)
    }

    var searchDevice: MessageSearchEngine.DeviceState {
        guard let snap = current?.snapshot else { return .init() }
        return .init(lowPower: snap.lowPower, isHot: snap.isHot, onMobileData: snap.onMobileData, offline: snap.offline)
    }
}
