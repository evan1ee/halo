#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The account's media preview setting as the Settings screen offers it.
public enum MediaPreviewChoice: String, CaseIterable, Sendable, Identifiable {
    case always, privateRoomsOnly, never
    public var id: String { rawValue }
    var title: String {
        switch self {
        case .always: String(localized: "Always", bundle: .module)
        case .privateRoomsOnly: String(localized: "In private rooms only", bundle: .module)
        case .never: String(localized: "Never", bundle: .module)
        }
    }
}

/// "Verify this device" in Settings → Security: shown while the device needs the recovery key; the app supplies the screen.
public struct VerifyDeviceAction {
    public let isNeeded: @MainActor () -> Bool
    public let makeView: @MainActor () -> AnyView

    public init(isNeeded: @escaping @MainActor () -> Bool, makeView: @escaping @MainActor () -> AnyView) {
        self.isNeeded = isNeeded
        self.makeView = makeView
    }
}

public struct SettingsConfiguration {
    public let version: String
    public let build: String
    public let supportAddress: String?
    /// The app's one preference store (`PreferencesPort`); every toggle here writes through it, so the rest of the app sees the change at once.
    public let preferences: PreferencesStore
    public let onPrivateReceiptsChange: (Bool) -> Void
    public let loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)?
    public let saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)?
    public let initialProfile: SettingsProfileSummary?
    public let loadProfileSummary: (@Sendable () async -> SettingsProfileSummary)?
    public let makeProfileView: (@MainActor () -> AnyView)?
    public let onOpenAccounts: (@MainActor () -> Void)?
    public let stickerPacks: StickerPackSettingsActions?
    public let onOpenStickers: (@MainActor () -> Void)?
    public let devices: DevicesSettingsActions?
    /// The account's website in Settings → Security; `nil` leaves only a text about it.
    public let accountPage: AccountPageActions?
    public let changePassword: ChangePasswordActions?
    public let deactivateAccount: DeactivateAccountActions?
    /// Blocking invitations in Settings → Privacy; `nil` hides it.
    public let inviteBlocking: (any InviteBlockingPort)?
    public let verifyDevice: VerifyDeviceAction?
    public let diagnostics: (@Sendable () async -> String)?
    public let exportDiagnosticsZip: (@Sendable () async -> URL?)?
    public let reconcile: (@Sendable () async -> Void)?
    public let storage: StorageSettingsActions?
    public let searchIndex: SearchIndexSettingsActions?
    public let security: (@MainActor () -> [StorageSize])?
    /// App Lock's switch and delay in Settings → Security; `nil` hides the rows.
    public let appLock: AppLockCoordinator?
    /// The app icon picker in Appearance & Effects; `nil` hides it.
    public let appIcon: AppIconActions?
    /// The signed-in account's chat backgrounds for the global default picker in Appearance & Effects; `nil` hides it.
    public let roomBackgrounds: RoomBackgroundStore?
    public let setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    public let replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    public let resetIdentity: IdentityResetActions?
    public let notificationDefaults: NotificationDefaultsActions?
    public let notificationKeywords: (any NotificationKeywordsPort)?
    public let notificationStatus: (@Sendable () async -> String)?
    public let openSystemSettings: (() -> Void)?
    /// How many messages the server is still to send for this account; signing out cancels them.
    public let scheduledMessages: @MainActor () -> Int
    public let onSignOut: () -> Void

    public init(
        version: String,
        build: String,
        supportAddress: String? = nil,
        preferences: PreferencesStore,
        onPrivateReceiptsChange: @escaping (Bool) -> Void = { _ in },
        loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)? = nil,
        saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)? = nil,
        initialProfile: SettingsProfileSummary? = nil,
        loadProfileSummary: (@Sendable () async -> SettingsProfileSummary)? = nil,
        makeProfileView: (@MainActor () -> AnyView)? = nil,
        onOpenAccounts: (@MainActor () -> Void)? = nil,
        stickerPacks: StickerPackSettingsActions? = nil,
        onOpenStickers: (@MainActor () -> Void)? = nil,
        devices: DevicesSettingsActions? = nil,
        accountPage: AccountPageActions? = nil,
        changePassword: ChangePasswordActions? = nil,
        deactivateAccount: DeactivateAccountActions? = nil,
        inviteBlocking: (any InviteBlockingPort)? = nil,
        verifyDevice: VerifyDeviceAction? = nil,
        diagnostics: (@Sendable () async -> String)? = nil,
        exportDiagnosticsZip: (@Sendable () async -> URL?)? = nil,
        reconcile: (@Sendable () async -> Void)? = nil,
        storage: StorageSettingsActions? = nil,
        searchIndex: SearchIndexSettingsActions? = nil,
        security: (@MainActor () -> [StorageSize])? = nil,
        appLock: AppLockCoordinator? = nil,
        appIcon: AppIconActions? = nil,
        roomBackgrounds: RoomBackgroundStore? = nil,
        setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? = nil,
        replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? = nil,
        resetIdentity: IdentityResetActions? = nil,
        notificationDefaults: NotificationDefaultsActions? = nil,
        notificationKeywords: (any NotificationKeywordsPort)? = nil,
        notificationStatus: (@Sendable () async -> String)? = nil,
        openSystemSettings: (() -> Void)? = nil,
        scheduledMessages: @escaping @MainActor () -> Int = { 0 },
        onSignOut: @escaping () -> Void
    ) {
        self.version = version
        self.build = build
        self.supportAddress = supportAddress
        self.preferences = preferences
        self.onPrivateReceiptsChange = onPrivateReceiptsChange
        self.loadMediaPreviews = loadMediaPreviews
        self.saveMediaPreviews = saveMediaPreviews
        self.initialProfile = initialProfile
        self.loadProfileSummary = loadProfileSummary
        self.makeProfileView = makeProfileView
        self.onOpenAccounts = onOpenAccounts
        self.stickerPacks = stickerPacks
        self.onOpenStickers = onOpenStickers
        self.devices = devices
        self.accountPage = accountPage
        self.changePassword = changePassword
        self.deactivateAccount = deactivateAccount
        self.inviteBlocking = inviteBlocking
        self.verifyDevice = verifyDevice
        self.diagnostics = diagnostics
        self.exportDiagnosticsZip = exportDiagnosticsZip
        self.reconcile = reconcile
        self.storage = storage
        self.searchIndex = searchIndex
        self.security = security
        self.appLock = appLock
        self.appIcon = appIcon
        self.roomBackgrounds = roomBackgrounds
        self.setUpRecovery = setUpRecovery
        self.replaceRecovery = replaceRecovery
        self.resetIdentity = resetIdentity
        self.notificationDefaults = notificationDefaults
        self.notificationKeywords = notificationKeywords
        self.notificationStatus = notificationStatus
        self.openSystemSettings = openSystemSettings
        self.scheduledMessages = scheduledMessages
        self.onSignOut = onSignOut
    }
}

/// At accessibility text sizes a row's icon and title side by side leave the title a narrow column that breaks words
/// ("Ses-sions"); the icon moves above the title instead, as in Apple's own Settings.
struct AccessibilityStackedLabels: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize { content.labelStyle(StackedLabelStyle()) } else { content }
    }
}

private struct StackedLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            configuration.icon
            configuration.title
        }
    }
}

public struct SettingsView: View {
    private let config: SettingsConfiguration
    private var version: String { config.version }
    private var build: String { config.build }
    private var onSignOut: () -> Void { config.onSignOut }
    private var preferences: PreferencesStore { config.preferences }
    private var onPrivateReceiptsChange: (Bool) -> Void { config.onPrivateReceiptsChange }
    private var loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)? { config.loadMediaPreviews }
    private var saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)? { config.saveMediaPreviews }
    private var diagnostics: (@Sendable () async -> String)? { config.diagnostics }
    private var exportDiagnosticsZip: (@Sendable () async -> URL?)? { config.exportDiagnosticsZip }
    private var reconcile: (@Sendable () async -> Void)? { config.reconcile }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var makeProfileView: (@MainActor () -> AnyView)? { config.makeProfileView }
    private var stickerPacks: StickerPackSettingsActions? { config.stickerPacks }
    private var devices: DevicesSettingsActions? { config.devices }
    private var changePassword: ChangePasswordActions? { config.changePassword }
    private var deactivateAccount: DeactivateAccountActions? { config.deactivateAccount }
    @State private var canChangePassword = false
    @State private var canDeactivateInApp = false
    @State private var confirmingNewRecoveryKey = false
    @State private var changingRecoveryKey = false
    private var verifyDevice: VerifyDeviceAction? { config.verifyDevice }
    @State private var verifying = false
    private var security: (@MainActor () -> [StorageSize])? { config.security }
    private var appLock: AppLockCoordinator? { config.appLock }
    private var setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? { config.setUpRecovery }
    @State private var recoveryFailure: SettingsMessage?
    private var replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? { config.replaceRecovery }
    private var resetIdentity: IdentityResetActions? { config.resetIdentity }
    @State private var resettingIdentity = false
    @State private var newRecoveryKey: String?
    @State private var settingUpRecovery = false
    private var notificationDefaults: NotificationDefaultsActions? { config.notificationDefaults }
    private var notificationStatus: (@Sendable () async -> String)? { config.notificationStatus }
    private var openSystemSettings: (() -> Void)? { config.openSystemSettings }
    @State private var notifications = ""
    @State private var appearance: AppAppearance
    @State private var mediaPreviews: MediaPreviewChoice = .always
    @State private var mediaPreviewsLoaded = false
    @State private var profileSummary: SettingsProfileSummary
    @State private var sessionCount: Int?
    @State private var totalStorageBytes: Int64?
    @State private var hasLoadedOnce = false
    @State private var confirmingSignOut = false
    @State private var showingFeedback = false
    @State private var showingWhatsNew = false
    @State private var privateReceipts: Bool
    @State private var sendTypingNotices: Bool
    @State private var privacyBlur: Bool
    @State private var chatsInSystemSearch: Bool
    @State private var followFocusFilter: Bool
    @State private var linkPreviews: Bool
    @State private var linkPreviewsInEncryptedChats: Bool
    @State private var effectSound: Bool
    @State private var effectHaptics: Bool

    public init(config: SettingsConfiguration) {
        self.config = config
        _profileSummary = State(initialValue: config.initialProfile ?? SettingsProfileSummary())
        _privateReceipts = State(initialValue: config.preferences.privateReceipts)
        _sendTypingNotices = State(initialValue: config.preferences.sendTypingNotices)
        _privacyBlur = State(initialValue: config.preferences.privacyBlur)
        _chatsInSystemSearch = State(initialValue: config.preferences.chatsInSystemSearch)
        _followFocusFilter = State(initialValue: config.preferences.followFocusFilter)
        _linkPreviews = State(initialValue: config.preferences.linkPreviews)
        _linkPreviewsInEncryptedChats = State(initialValue: config.preferences.linkPreviewsInEncryptedChats)
        _appearance = State(initialValue: config.preferences.appearance)
        _effectSound = State(initialValue: config.preferences.effectSound)
        _effectHaptics = State(initialValue: config.preferences.effectHaptics)
    }

    private var needsDeviceVerification: Bool {
        verifyDevice?.isNeeded() ?? false
    }

    /// An unverified device has its own card below, so the profile card doesn't repeat it.
    private var showsVerifiedPill: Bool {
        (verifyDevice != nil || security != nil) && !needsDeviceVerification
    }

    private var hasNotificationsSection: Bool {
        notificationStatus != nil || notificationDefaults != nil || config.notificationKeywords != nil
    }

    private var hasSecuritySection: Bool {
        security != nil || appLock != nil || (changePassword != nil && canChangePassword) || (deactivateAccount != nil && canDeactivateInApp)
    }

    private var hasStorageSection: Bool {
        config.storage != nil || config.searchIndex != nil
    }

    private var sessionCountSummary: String? {
        guard let sessionCount, sessionCount > 0 else { return nil }
        return sessionCount.formatted()
    }

    private var storageSummary: String? {
        guard let totalStorageBytes else { return nil }
        return StorageSettingsViewModel.formatBytes(totalStorageBytes)
    }

    private var securitySummary: String? {
        guard let appLock else { return nil }
        return appLock.isEnabled
            ? String(localized: "App Lock on", bundle: .module)
            : nil
    }

    public var body: some View {
        GeometryReader { proxy in
            let horizontalMargin = horizontalSizeClass == .regular
                ? max(HaloSpacing.l, (proxy.size.width - HaloLayout.detailContentMaxWidth) / 2)
                : HaloSpacing.l
            List {
            if let makeProfileView {
                Section {
                    NavigationLink {
                        makeProfileView()
                    } label: {
                        SettingsProfileHeroCard(
                            summary: profileSummary,
                            isVerified: showsVerifiedPill
                        )
                    }
                    .accessibilityIdentifier("profile")
                    if let onOpenAccounts = config.onOpenAccounts {
                        Button(action: onOpenAccounts) {
                            SettingsHubRow(
                                systemImage: "person.2.fill",
                                tone: .indigo,
                                title: String(localized: "Accounts", bundle: .module),
                                showsDisclosureChevron: true
                            )
                        }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("settings-accounts")
                    }
                }
            }

            if needsDeviceVerification {
                Section {
                    SettingsVerifyDeviceBanner { verifying = true }
                }
            }

            Section {
                if hasNotificationsSection {
                    NavigationLink {
                        NotificationsSettingsView(
                            notificationStatus: notificationStatus,
                            openSystemSettings: openSystemSettings,
                            notificationDefaults: notificationDefaults,
                            notificationKeywords: config.notificationKeywords,
                            preferences: config.preferences,
                            statusText: $notifications
                        )
                    } label: {
                        SettingsHubRow(
                            systemImage: "bell.badge.fill",
                            tone: .rose,
                            title: String(localized: "Notifications", bundle: .module),
                            value: notifications.isEmpty ? nil : notifications
                        )
                    }
                    .accessibilityIdentifier("settings-notifications")
                }

                NavigationLink {
                    ChatsMediaSettingsView(
                        preferences: preferences,
                        loadMediaPreviews: loadMediaPreviews,
                        saveMediaPreviews: saveMediaPreviews,
                        mediaPreviews: $mediaPreviews,
                        mediaPreviewsLoaded: $mediaPreviewsLoaded
                    )
                } label: {
                    SettingsHubRow(
                        systemImage: "bubble.left.and.bubble.right.fill",
                        tone: .teal,
                        title: String(localized: "Chats & Media", bundle: .module)
                    )
                }
                .accessibilityIdentifier("settings-chats")

                NavigationLink {
                    AppearanceAndEffectsSettingsView(
                        preferences: preferences,
                        appIcon: config.appIcon,
                        roomBackgrounds: config.roomBackgrounds,
                        appearance: $appearance,
                        effectSound: $effectSound,
                        effectHaptics: $effectHaptics,
                        followFocusFilter: $followFocusFilter
                    )
                } label: {
                    SettingsHubRow(
                        systemImage: "paintpalette.fill",
                        tone: .orange,
                        title: String(localized: "Appearance & Effects", bundle: .module),
                        value: appearance.title
                    )
                }
                .accessibilityIdentifier("settings-appearance")

                if let onOpenStickers = config.onOpenStickers {
                    Button(action: onOpenStickers) {
                        SettingsHubRow(
                            systemImage: "sparkles.rectangle.stack.fill",
                            tone: .violet,
                            title: String(localized: "Sticker library", bundle: .module),
                            showsDisclosureChevron: true
                        )
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("settings-sticker-library")
                } else if let stickerPacks {
                    NavigationLink {
                        StickerPackSettingsView(actions: stickerPacks)
                    } label: {
                        SettingsHubRow(
                            systemImage: "face.smiling",
                            tone: .violet,
                            title: String(localized: "Sticker packs", bundle: .module)
                        )
                    }
                }
            }

            Section {
                NavigationLink {
                    PrivacySettingsView(
                        preferences: preferences,
                        inviteBlocking: config.inviteBlocking.map(InviteBlockingModel.init),
                        onPrivateReceiptsChange: onPrivateReceiptsChange,
                        privateReceipts: $privateReceipts,
                        sendTypingNotices: $sendTypingNotices,
                        privacyBlur: $privacyBlur,
                        chatsInSystemSearch: $chatsInSystemSearch,
                        linkPreviews: $linkPreviews,
                        linkPreviewsInEncryptedChats: $linkPreviewsInEncryptedChats
                    )
                } label: {
                    SettingsHubRow(
                        systemImage: "hand.raised.fill",
                        tone: .indigo,
                        title: String(localized: "Privacy", bundle: .module)
                    )
                }
                .accessibilityIdentifier("settings-privacy")

                if hasSecuritySection {
                    NavigationLink {
                        SecuritySettingsView(
                            security: security,
                            appLock: appLock,
                            verifyDevice: verifyDevice,
                            setUpRecovery: setUpRecovery,
                            replaceRecovery: replaceRecovery,
                            resetIdentity: resetIdentity,
                            devices: devices,
                            changePassword: changePassword,
                            canChangePassword: canChangePassword,
                            deactivateAccount: deactivateAccount,
                            canDeactivateInApp: canDeactivateInApp,
                            onVerifyTap: { verifying = true },
                            onSetUpRecovery: startRecoverySetup,
                            onChangeRecoveryKey: { confirmingNewRecoveryKey = true },
                            onLostRecoveryKey: { resettingIdentity = true },
                            settingUpRecovery: settingUpRecovery,
                            changingRecoveryKey: changingRecoveryKey,
                            accountPage: config.accountPage.map { AccountPageModel(page: .profile, actions: $0) }
                        )
                    } label: {
                        SettingsHubRow(
                            systemImage: "lock.shield.fill",
                            tone: .green,
                            title: String(localized: "Security", bundle: .module),
                            value: securitySummary
                        )
                    }
                    .accessibilityIdentifier("settings-security")
                }

                if let devices {
                    NavigationLink {
                        DevicesSettingsView(actions: devices)
                    } label: {
                        SettingsHubRow(
                            systemImage: "laptopcomputer.and.iphone",
                            tone: .blue,
                            title: String(localized: "Devices", bundle: .module),
                            value: sessionCountSummary
                        )
                    }
                    .accessibilityIdentifier("sessions")
                }
            }

            Section {
                if hasStorageSection {
                    NavigationLink {
                        StorageAndSearchSettingsView(
                            storage: config.storage,
                            searchIndex: config.searchIndex,
                            preferences: preferences
                        )
                    } label: {
                        SettingsHubRow(
                            systemImage: "internaldrive.fill",
                            tone: .amber,
                            title: String(localized: "Storage & Search", bundle: .module),
                            value: storageSummary
                        )
                    }
                    .accessibilityIdentifier("settings-storage")
                }

                if let diagnostics {
                    NavigationLink {
                        DiagnosticsView(report: diagnostics, exportZip: exportDiagnosticsZip, reconcile: reconcile)
                    } label: {
                        SettingsHubRow(
                            systemImage: "stethoscope",
                            tone: .blue,
                            title: String(localized: "Diagnostics", bundle: .module)
                        )
                    }
                    .accessibilityIdentifier("diagnostics")
                }

                NavigationLink {
                    AboutSettingsView(
                        version: version,
                        build: build,
                        onWhatsNew: { showingWhatsNew = true },
                        onFeedback: { showingFeedback = true }
                    )
                } label: {
                    SettingsHubRow(
                        systemImage: "info.circle.fill",
                        tone: .violet,
                        title: String(localized: "About & Feedback", bundle: .module),
                        value: version
                    )
                }
                .accessibilityIdentifier("settings-about")
            }

            // Last and on its own, away from everyday settings, so it isn't tapped by accident (it still asks first).
            Section {
                Button(String(localized: "Sign out", bundle: .module), role: .destructive) { confirmingSignOut = true }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("sign-out")
            } footer: {
                Text("Halo \(version) (\(build))", bundle: .module)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, HaloSpacing.xs)
            }
        }
        .contentMargins(.horizontal, horizontalMargin, for: .scrollContent)
        }
        .modifier(AccessibilityStackedLabels())
        .haloTopFade(.grouped)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Settings", bundle: .module)
                    .haloToolbarTitle()
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task {
            await refreshHubSummaries()
            hasLoadedOnce = true
        }
        .onAppear {
            guard hasLoadedOnce else { return }
            Task { await refreshHubSummaries() }
        }
        .sheet(isPresented: $verifying) { verifyDevice?.makeView() }
        .alert(String(localized: "Recovery key", bundle: .module), isPresented: Binding(get: { recoveryFailure != nil }, set: { if !$0 { recoveryFailure = nil } })) {
            if recoveryFailure?.offersReplace == true, let replaceRecovery {
                Button(String(localized: "Replace backup", bundle: .module), role: .destructive) {
                    Task {
                        switch await replaceRecovery() {
                        case .success(let key): newRecoveryKey = key
                        case .failure(let message): recoveryFailure = SettingsMessage(message.text)
                        }
                    }
                }
            }
            Button(recoveryFailure?.offersReplace == true ? String(localized: "Cancel", bundle: .module) : String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: { Text(recoveryFailure?.text ?? "") }
        .sheet(item: Binding(get: { newRecoveryKey.map(RecoveryKeyItem.init) }, set: { if $0 == nil { newRecoveryKey = nil } })) { item in
            RecoveryKeySheet(key: item.key) { newRecoveryKey = nil }
        }
        .sheet(isPresented: $resettingIdentity) {
            if let resetIdentity {
                IdentityResetSheet(actions: resetIdentity) { key in
                    resettingIdentity = false
                    newRecoveryKey = key
                }
            }
        }
        .alert(String(localized: "Change the recovery key?", bundle: .module), isPresented: $confirmingNewRecoveryKey) {
            Button(String(localized: "Create a new key", bundle: .module), role: .destructive) {
                guard let replaceRecovery else { return }
                changingRecoveryKey = true
                Task {
                    switch await replaceRecovery() {
                    case .success(let key): newRecoveryKey = key
                    case .failure(let message): recoveryFailure = SettingsMessage(message.text)
                    }
                    changingRecoveryKey = false
                }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Your current key will stop working, and messages only in the old backup can't be restored with the new key. Save the new key as soon as it appears.", bundle: .module)
        }
        .alert(String(localized: "Sign out of Halo?", bundle: .module), isPresented: $confirmingSignOut) {
            Button(String(localized: "Sign out", bundle: .module), role: .destructive, action: onSignOut)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            let scheduled = config.scheduledMessages()
            if scheduled > 0 {
                Text("Synced data on this device will be removed. You can sign back in anytime.", bundle: .module)
                    + Text(verbatim: "\n\n")
                    + Text("\(scheduled) scheduled messages will be cancelled. If your server can't be reached now, it will still send them.", bundle: .module)
            } else {
                Text("Synced data on this device will be removed. You can sign back in anytime.", bundle: .module)
            }
        }
        .sheet(isPresented: $showingFeedback) {
            FeedbackSheetView(version: version, build: build, supportAddress: config.supportAddress, exportDiagnosticsZip: exportDiagnosticsZip)
        }
        .sheet(isPresented: $showingWhatsNew) {
            WhatsNewView(version: version) { showingWhatsNew = false }
        }
    }

    private func startRecoverySetup() {
        guard let setUpRecovery else { return }
        settingUpRecovery = true
        Task {
            switch await setUpRecovery() {
            case .success(let key): newRecoveryKey = key
            case .failure(let message): recoveryFailure = message
            }
            settingUpRecovery = false
        }
    }

    private func refreshHubSummaries() async {
        if let loadProfileSummary = config.loadProfileSummary {
            profileSummary = await loadProfileSummary()
        }
        if let changePassword {
            canChangePassword = await changePassword.isAvailable()
        }
        if let deactivateAccount {
            canDeactivateInApp = await deactivateAccount.isAvailable()
        }
        if let notificationStatus {
            notifications = await notificationStatus()
        }
        if let loadMediaPreviews, !mediaPreviewsLoaded {
            mediaPreviews = await loadMediaPreviews()
            mediaPreviewsLoaded = true
        }
        if let devices, let list = await devices.load() {
            sessionCount = list.count
        }
        if let storage = config.storage, let breakdown = try? await storage.loadSizes() {  // best-effort: root summary stays hidden if sizes cannot be read
            totalStorageBytes = breakdown.mediaCacheBytes
                + breakdown.messagesBytes
                + breakdown.cryptoKeysBytes
                + breakdown.haloDatabaseBytes
        }
    }
}

/// A user-facing failure text passed from the app into Settings.
public struct SettingsMessage: Error, Sendable, Equatable {
    public let text: String
    /// Offer "Replace" after this message (an existing key backup would be lost).
    public let offersReplace: Bool
    public init(_ text: String, offersReplace: Bool = false) { self.text = text; self.offersReplace = offersReplace }
}

private struct RecoveryKeyItem: Identifiable { let key: String; var id: String { key } }

/// Shows a new recovery key once. It lives only in this sheet's state; closing the sheet drops it.
private struct RecoveryKeySheet: View {
    let key: String
    let done: () -> Void
    @State private var copied = false
    @State private var hasSavedAction = false
    @State private var confirmingUncopiedClose = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    Text("Your recovery key", bundle: .module)
                        .font(HaloTypography.title)
                        .foregroundStyle(HaloColor.textPrimary)
                    Text("Keep this key somewhere safe, like a password manager. It is the only way to read your encrypted history on a new device. Halo can't show it again.", bundle: .module)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                    Text(key)
                        .font(HaloTypography.code)
                        .foregroundStyle(HaloColor.textPrimary)
                        .textSelection(.enabled)
                        .padding(HaloSpacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .haloContrastBorder(cornerRadius: HaloRadius.medium)
                        .accessibilityIdentifier("recovery-key")
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: HaloSpacing.s) { keyActions }
                    } else {
                        HStack(spacing: HaloSpacing.s) { keyActions }
                    }
                }
                .padding(HaloSpacing.l)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Divider()
                    Button {
                        if hasSavedAction {
                            done()
                        } else {
                            confirmingUncopiedClose = true
                        }
                    } label: {
                        Text("I've saved it", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloPrimary)
                    .padding(HaloSpacing.l)
                }
                .background(HaloColor.bgElevated)
            }
        }
        .interactiveDismissDisabled()
        .haloFeedback(.success, trigger: copied)
        .alert(String(localized: "Close without copying?", bundle: .module), isPresented: $confirmingUncopiedClose) {
            Button(String(localized: "Close anyway", bundle: .module), role: .destructive) { done() }
            Button(String(localized: "Go back", bundle: .module), role: .cancel) {}
        } message: {
            Text("Halo can't show this recovery key again. Make sure you saved it somewhere safe.", bundle: .module)
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    @ViewBuilder private var keyActions: some View {
        #if canImport(UIKit)
        Button {
            SensitivePasteboard.copy(key)
            copied = true
            hasSavedAction = true
            AccessibilityNotification.Announcement(String(localized: "Recovery key copied", bundle: .module)).post()
        } label: {
            Label(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy key", bundle: .module), systemImage: copied ? "checkmark" : "doc.on.doc")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary)
        #endif
        ShareLink(item: key) {
            Label(String(localized: "Share", bundle: .module), systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary)
        .simultaneousGesture(TapGesture().onEnded { hasSavedAction = true })
    }
}

/// One name/value line of Settings → Storage or Security.
public struct StorageSize: Sendable, Identifiable, Equatable {
    public let name: String
    public let text: String
    /// Set on the recovery key's row only: the actions under it follow this state, never the wording.
    public let recoveryKey: RecoveryState?
    public var id: String { name }
    public init(name: String, bytes: Int64) { self.init(name: name, text: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) }
    public init(name: String, text: String, recoveryKey: RecoveryState? = nil) {
        self.name = name
        self.text = text
        self.recoveryKey = recoveryKey
    }
    public var formatted: String { text }
}

/// Which recovery-key actions Settings → Security offers.
struct RecoveryKeyActions: Equatable {
    let offersSetUp: Bool
    let offersChange: Bool
    /// Only a device that holds the key can replace it.
    let deviceHasKey: Bool

    init(_ rows: [StorageSize]) {
        let state = rows.lazy.compactMap(\.recoveryKey).first
        offersSetUp = state == .disabled
        offersChange = state == .enabled || state == .incomplete
        deviceHasKey = state == .enabled
    }
}

/// A plain-text status report (versions, device, read-state audit counts) to read or share, plus manual unread reconciliation
/// and `.zip` diagnostics archive export.
public struct DiagnosticsView: View {
    private let report: @Sendable () async -> String
    private let exportZip: (@Sendable () async -> URL?)?
    private let reconcile: (@Sendable () async -> Void)?
    @State private var text = ""
    @State private var zipURL: URL?
    @State private var preparingZip = false
    @State private var zipFailed = false
    @State private var reconciling = false
    @State private var reconciled = false
    @State private var copyFeedback = HaloCopyFeedback()

    public init(
        report: @escaping @Sendable () async -> String,
        exportZip: (@Sendable () async -> URL?)? = nil,
        reconcile: (@Sendable () async -> Void)? = nil
    ) {
        self.report = report
        self.exportZip = exportZip
        self.reconcile = reconcile
    }

    public var body: some View {
        List {
            Section {
                Text(text.isEmpty ? String(localized: "Collecting…", bundle: .module) : text)
                    .font(HaloTypography.codeFootnote)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("diagnostics-report")
                #if canImport(UIKit)
                Button {
                    copyFeedback.copy(text)
                } label: {
                    Label(copyFeedback.isCopied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy report", bundle: .module), systemImage: copyFeedback.isCopied ? "checkmark" : "doc.on.doc")
                }
                .disabled(text.isEmpty)
                #endif
                if let zipURL {
                    ShareLink(item: zipURL) {
                        Label(String(localized: "Export diagnostics (.zip)", bundle: .module), systemImage: "archivebox")
                    }
                    .accessibilityIdentifier("export-diagnostics-zip")
                } else if let exportZip {
                    Button {
                        preparingZip = true
                        zipFailed = false
                        Task {
                            let url = await exportZip()
                            preparingZip = false
                            if let url { zipURL = url } else { zipFailed = true }
                        }
                    } label: {
                        HStack {
                            Label(String(localized: "Prepare diagnostics (.zip)", bundle: .module), systemImage: "archivebox")
                            Spacer()
                            if preparingZip { ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(preparingZip)
                    .accessibilityIdentifier("export-diagnostics-zip")
                    if zipFailed {
                        Text("Couldn't prepare diagnostics archive.", bundle: .module)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.danger)
                    }
                }
            } header: {
                Text("Report", bundle: .module)
            } footer: {
                Text("A short report you can share when something looks wrong. It includes device and crash diagnostics but holds no messages, names or account IDs.", bundle: .module)
            }
            if let reconcile {
                Section {
                    Button {
                        reconciling = true
                        reconciled = false
                        Task {
                            await reconcile()
                            text = await report()
                            zipURL = nil
                            reconciling = false
                            reconciled = true
                        }
                    } label: {
                        Label(reconciling ? String(localized: "Refreshing…", bundle: .module) : String(localized: "Refresh unread counts & badge", bundle: .module), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(reconciling)
                    .accessibilityIdentifier("reconcile-now")
                } footer: {
                    Text(reconciled ? String(localized: "Unread counts and badge refreshed.", bundle: .module) : String(localized: "Sends pending read receipts and refreshes unread counts and the app badge.", bundle: .module))
                }
            }
        }
        .haloFeedback(.success, trigger: copyFeedback.triggerCount)
        .settingsSubpageChrome(title: String(localized: "Diagnostics", bundle: .module))
        .task {
            text = await report()
        }
    }
}

/// The open-source components Halo ships and their licences, searchable.
public struct AcknowledgementsView: View {
    @State private var query = ""
    @State private var rustCrates: [Acknowledgement] = []

    public init() {}

    public var body: some View {
        let filteredSwift = Acknowledgements.filter(Acknowledgements.swiftPackages, query: query)
        let filteredRust = Acknowledgements.filter(rustCrates, query: query)
        let hasMatches = !filteredSwift.isEmpty || !filteredRust.isEmpty
        List {
            if hasMatches || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section {
                    Text("Halo is built on the Matrix Rust SDK, GRDB and the open-source components below.", bundle: .module).font(.footnote).foregroundStyle(.secondary)
                }
                if !filteredSwift.isEmpty {
                    Section(String(localized: "Swift packages (\(filteredSwift.count))", bundle: .module)) {
                        ForEach(filteredSwift) { row($0) }
                    }
                }
                if !filteredRust.isEmpty || rustCrates.isEmpty {
                    Section(String(localized: "Rust crates (\(filteredRust.count))", bundle: .module)) {
                        ForEach(filteredRust) { row($0) }
                    }
                }
            }
        }
        .haloTopFade(.grouped)
        .overlay {
            if !rustCrates.isEmpty, !hasMatches { ContentUnavailableView.search(text: query) }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Acknowledgements", bundle: .module)
                    .haloToolbarTitle()
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .searchable(text: $query)
        .task { if rustCrates.isEmpty { rustCrates = Acknowledgements.bundled() } }
    }

    private func row(_ entry: Acknowledgement) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(entry.name) \(entry.version)")
            Text(entry.license).font(.caption).foregroundStyle(.secondary)
        }
    }
}
#endif
