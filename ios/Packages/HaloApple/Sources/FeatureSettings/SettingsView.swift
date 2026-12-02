#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The account's media preview setting as the Settings screen offers it (MEDIA_ATTACHMENTS FR-7).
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

/// Settings v1 (docs/features/SETTINGS.md): account, privacy, about and the acknowledgements. The other sections arrive with their features.
/// "Verify this device" in Settings → Security: shown while the device needs the recovery key; the app supplies the screen.
public struct VerifyDeviceAction {
    public let isNeeded: @MainActor () -> Bool
    public let makeView: @MainActor () -> AnyView

    public init(isNeeded: @escaping @MainActor () -> Bool, makeView: @escaping @MainActor () -> AnyView) {
        self.isNeeded = isNeeded
        self.makeView = makeView
    }
}

/// Configuration bundle for `SettingsView` (TD-10: replaces the 25-closure initializer with a model factory).
public struct SettingsConfiguration {
    public let version: String
    public let build: String
    /// The app's one preference store (`PreferencesPort`); every toggle here writes through it, so the rest of the app sees the change at once.
    public let preferences: PreferencesStore
    public let onPrivateReceiptsChange: (Bool) -> Void
    public let saveBotSenders: (@Sendable (_ old: [String], _ new: [String]) async -> [String]?)?
    public let loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)?
    public let saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)?
    public let makeProfileView: (@MainActor () -> AnyView)?
    public let stickerPacks: StickerPackSettingsActions?
    public let onOpenStickers: (@MainActor () -> Void)?
    public let devices: DevicesSettingsActions?
    public let changePassword: ChangePasswordActions?
    public let verifyDevice: VerifyDeviceAction?
    public let diagnostics: (@Sendable () async -> String)?
    public let exportDiagnosticsZip: (@Sendable () async -> URL?)?
    public let reconcile: (@Sendable () async -> Void)?
    public let unexplainedAuditCount: (@Sendable () async -> Int?)?
    public let storage: StorageSettingsActions?
    public let searchIndex: SearchIndexSettingsActions?
    public let security: (@MainActor () -> [StorageSize])?
    /// App Lock's switch and delay in Settings → Security (M20-15, D147); `nil` hides the rows.
    public let appLock: AppLockCoordinator?
    public let setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    public let replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    public let resetIdentity: IdentityResetActions?
    public let notificationDefaults: NotificationDefaultsActions?
    public let notificationKeywords: (any NotificationKeywordsPort)?
    public let notificationStatus: (@Sendable () async -> String)?
    public let openSystemSettings: (() -> Void)?
    public let onSignOut: () -> Void

    public init(
        version: String,
        build: String,
        preferences: PreferencesStore,
        onPrivateReceiptsChange: @escaping (Bool) -> Void = { _ in },
        saveBotSenders: (@Sendable (_ old: [String], _ new: [String]) async -> [String]?)? = nil,
        loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)? = nil,
        saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)? = nil,
        makeProfileView: (@MainActor () -> AnyView)? = nil,
        stickerPacks: StickerPackSettingsActions? = nil,
        onOpenStickers: (@MainActor () -> Void)? = nil,
        devices: DevicesSettingsActions? = nil,
        changePassword: ChangePasswordActions? = nil,
        verifyDevice: VerifyDeviceAction? = nil,
        diagnostics: (@Sendable () async -> String)? = nil,
        exportDiagnosticsZip: (@Sendable () async -> URL?)? = nil,
        reconcile: (@Sendable () async -> Void)? = nil,
        unexplainedAuditCount: (@Sendable () async -> Int?)? = nil,
        storage: StorageSettingsActions? = nil,
        searchIndex: SearchIndexSettingsActions? = nil,
        security: (@MainActor () -> [StorageSize])? = nil,
        appLock: AppLockCoordinator? = nil,
        setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? = nil,
        replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)? = nil,
        resetIdentity: IdentityResetActions? = nil,
        notificationDefaults: NotificationDefaultsActions? = nil,
        notificationKeywords: (any NotificationKeywordsPort)? = nil,
        notificationStatus: (@Sendable () async -> String)? = nil,
        openSystemSettings: (() -> Void)? = nil,
        onSignOut: @escaping () -> Void
    ) {
        self.version = version
        self.build = build
        self.preferences = preferences
        self.onPrivateReceiptsChange = onPrivateReceiptsChange
        self.saveBotSenders = saveBotSenders
        self.loadMediaPreviews = loadMediaPreviews
        self.saveMediaPreviews = saveMediaPreviews
        self.makeProfileView = makeProfileView
        self.stickerPacks = stickerPacks
        self.onOpenStickers = onOpenStickers
        self.devices = devices
        self.changePassword = changePassword
        self.verifyDevice = verifyDevice
        self.diagnostics = diagnostics
        self.exportDiagnosticsZip = exportDiagnosticsZip
        self.reconcile = reconcile
        self.unexplainedAuditCount = unexplainedAuditCount
        self.storage = storage
        self.searchIndex = searchIndex
        self.security = security
        self.appLock = appLock
        self.setUpRecovery = setUpRecovery
        self.replaceRecovery = replaceRecovery
        self.resetIdentity = resetIdentity
        self.notificationDefaults = notificationDefaults
        self.notificationKeywords = notificationKeywords
        self.notificationStatus = notificationStatus
        self.openSystemSettings = openSystemSettings
        self.onSignOut = onSignOut
    }
}

/// At accessibility text sizes a row's icon and title side by side leave the title a narrow column that breaks words
/// ("Ses-sions"); the icon moves above the title instead, as in Apple's own Settings (M21-5, AX5 audit).
private struct AccessibilityStackedLabels: ViewModifier {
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
    private var saveBotSenders: (@Sendable (_ old: [String], _ new: [String]) async -> [String]?)? { config.saveBotSenders }
    private var loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)? { config.loadMediaPreviews }
    private var saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)? { config.saveMediaPreviews }
    private var diagnostics: (@Sendable () async -> String)? { config.diagnostics }
    private var exportDiagnosticsZip: (@Sendable () async -> URL?)? { config.exportDiagnosticsZip }
    private var reconcile: (@Sendable () async -> Void)? { config.reconcile }
    private var unexplainedAuditCount: (@Sendable () async -> Int?)? { config.unexplainedAuditCount }
    @State private var unexplainedCount: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var makeProfileView: (@MainActor () -> AnyView)? { config.makeProfileView }
    private var stickerPacks: StickerPackSettingsActions? { config.stickerPacks }
    private var devices: DevicesSettingsActions? { config.devices }
    private var changePassword: ChangePasswordActions? { config.changePassword }
    @State private var canChangePassword = false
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
    @State private var mediaPreviewsFailed = false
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

    public var body: some View {
        List {
            if let makeProfileView {
                Section(String(localized: "Account", bundle: .module)) {
                    NavigationLink { makeProfileView() } label: { Label(String(localized: "Profile", bundle: .module), systemImage: "person.crop.circle") }
                        .accessibilityIdentifier("profile")
                    if let devices {
                        NavigationLink { DevicesSettingsView(actions: devices) } label: { Label(String(localized: "Sessions", bundle: .module), systemImage: "iphone.and.arrow.forward") }
                            .accessibilityIdentifier("sessions")
                    }
                    if let changePassword, canChangePassword {
                        NavigationLink { ChangePasswordView(actions: changePassword) } label: { Label(String(localized: "Change password", bundle: .module), systemImage: "key") }
                            .accessibilityIdentifier("change-password")
                    }
                }
            }
            if let onOpenStickers = config.onOpenStickers {
                Section(String(localized: "Stickers", bundle: .module)) {
                    Button(action: onOpenStickers) {
                        Label(String(localized: "Sticker library", bundle: .module), systemImage: "sparkles.rectangle.stack")
                    }
                    .accessibilityIdentifier("settings-sticker-library")
                }
            }
            Section {
                Toggle(String(localized: "Private read receipts", bundle: .module), isOn: $privateReceipts)
                    .accessibilityIdentifier("private-receipts")
                    .onChange(of: privateReceipts) { _, value in
                        preferences.privateReceipts = value
                        onPrivateReceiptsChange(value)
                    }
                Toggle(String(localized: "Typing notices", bundle: .module), isOn: $sendTypingNotices)
                    .accessibilityIdentifier("typing-notices")
                    .onChange(of: sendTypingNotices) { _, value in
                        preferences.sendTypingNotices = value
                    }
                Toggle(String(localized: "Hide content in app switcher", bundle: .module), isOn: $privacyBlur)
                    .accessibilityIdentifier("privacy-blur")
                    .onChange(of: privacyBlur) { _, value in
                        preferences.privacyBlur = value
                    }
                Toggle(String(localized: "Chats in Siri and Spotlight", bundle: .module), isOn: $chatsInSystemSearch)
                    .accessibilityIdentifier("chats-in-system-search")
                    .onChange(of: chatsInSystemSearch) { _, value in
                        preferences.chatsInSystemSearch = value
                    }
            } header: {
                Text("Privacy", bundle: .module)
            } footer: {
                Text("Private read receipts hide that you read messages from others while keeping your devices in sync (applies from now on). Typing notices let others see when you're writing. App-switcher blur hides your chats when switching apps. Chats in Siri and Spotlight lets you open a chat by name; the chat names (not messages) are shared with the system and removed when you turn it off or sign out.", bundle: .module)
            }
            Section {
                Toggle(String(localized: "Link previews", bundle: .module), isOn: $linkPreviews)
                    .accessibilityIdentifier("link-previews")
                    .onChange(of: linkPreviews) { _, value in
                        preferences.linkPreviews = value
                    }
                Toggle(String(localized: "In encrypted chats", bundle: .module), isOn: $linkPreviewsInEncryptedChats)
                    .accessibilityIdentifier("link-previews-encrypted")
                    .disabled(!linkPreviews)
                    .onChange(of: linkPreviewsInEncryptedChats) { _, value in
                        preferences.linkPreviewsInEncryptedChats = value
                    }
            } header: {
                Text("Link previews", bundle: .module)
            } footer: {
                Text("Shows a small card under a message with a picture and title of its first web link. Your homeserver fetches the page, so it sees the link; your phone never contacts the site. Off until you turn it on. Links in encrypted chats are left alone unless you also turn on In encrypted chats; your homeserver then sees those links too, which it otherwise can't read.", bundle: .module)
            }
            Section {
                Toggle(String(localized: "Follow Focus filters", bundle: .module), isOn: $followFocusFilter)
                    .accessibilityIdentifier("follow-focus-filter")
                    .onChange(of: followFocusFilter) { _, value in
                        preferences.followFocusFilter = value
                    }
            } header: {
                Text("Focus", bundle: .module)
            } footer: {
                Text("When on, a Focus with a Halo filter (Settings → Focus → Halo) shows only the chats it picks while that Focus is on. When off, Halo always shows every chat.", bundle: .module)
            }
            Section {
                Toggle(String(localized: "Effect sounds", bundle: .module), isOn: $effectSound)
                    .accessibilityIdentifier("effect-sound")
                    .onChange(of: effectSound) { _, value in preferences.effectSound = value }
                Toggle(String(localized: "Effect haptics", bundle: .module), isOn: $effectHaptics)
                    .accessibilityIdentifier("effect-haptics")
                    .onChange(of: effectHaptics) { _, value in preferences.effectHaptics = value }
            } header: {
                Text("Effects", bundle: .module)
            } footer: {
                Text("Fireworks, hugs and other effects people send play once when you see them. Sounds follow the Ring/Silent switch and stay quiet while other audio plays. With Reduce Motion on, effects don't play at all.", bundle: .module)
            }
            Section(String(localized: "Appearance", bundle: .module)) {
                Picker(String(localized: "Theme", bundle: .module), selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("appearance")
                .onChange(of: appearance) { _, value in preferences.appearance = value }
            }
            if config.onOpenStickers == nil, let stickerPacks {
                Section(String(localized: "Stickers", bundle: .module)) {
                    NavigationLink { StickerPackSettingsView(actions: stickerPacks) } label: { Label(String(localized: "Sticker packs", bundle: .module), systemImage: "face.smiling") }
                }
            }
            BotsSection(preferences: preferences, sync: saveBotSenders)
            if loadMediaPreviews != nil, saveMediaPreviews != nil {
                Section {
                    Picker(String(localized: "Show photos", bundle: .module), selection: $mediaPreviews) {
                        ForEach(MediaPreviewChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("media-previews")
                    .disabled(!mediaPreviewsLoaded)
                    .onChange(of: mediaPreviews) { old, new in
                        guard mediaPreviewsLoaded, old != new, let saveMediaPreviews else { return }
                        Task {
                            if await saveMediaPreviews(new) { mediaPreviewsFailed = false } else {
                                mediaPreviewsFailed = true
                                mediaPreviewsLoaded = false  // the revert below must not save again
                                mediaPreviews = old
                                mediaPreviewsLoaded = true
                            }
                        }
                    }
                } header: {
                    Text("Media", bundle: .module)
                } footer: {
                    Text(mediaPreviewsFailed ? String(localized: "That couldn't be saved. Check your connection and try again.", bundle: .module) : String(localized: "Photos that aren't shown wait for a tap. Applies to rooms you open from now on, on all your devices.", bundle: .module))
                }
                .task {
                    guard let loadMediaPreviews, !mediaPreviewsLoaded else { return }
                    mediaPreviews = await loadMediaPreviews()
                    mediaPreviewsLoaded = true
                }
            }
            if let security {
                Section {
                    if let verifyDevice, verifyDevice.isNeeded() {
                        Button { verifying = true } label: {
                            HStack {
                                Label(String(localized: "Verify this device", bundle: .module), systemImage: "lock.shield")
                                Spacer()
                                Circle().fill(HaloColor.warning).frame(width: 10, height: 10)
                            }
                        }
                        .accessibilityIdentifier("verify-device")
                    }
                    if let appLock { AppLockSettingsRows(appLock: appLock) }
                    ForEach(security()) { LabeledContent($0.name, value: $0.text) }
                    if let setUpRecovery, RecoveryKeyActions(security()).offersSetUp {
                        Button(settingUpRecovery ? String(localized: "Setting up…", bundle: .module) : String(localized: "Set up recovery key", bundle: .module)) {
                            settingUpRecovery = true
                            Task {
                                switch await setUpRecovery() {
                                case .success(let key): newRecoveryKey = key
                                case .failure(let message): recoveryFailure = message
                                }
                                settingUpRecovery = false
                            }
                        }
                        .disabled(settingUpRecovery)
                        .accessibilityIdentifier("set-up-recovery")
                    }
                    if replaceRecovery != nil, RecoveryKeyActions(security()).offersChange {
                        let deviceHasKey = RecoveryKeyActions(security()).deviceHasKey
                        Button { confirmingNewRecoveryKey = true } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(changingRecoveryKey ? String(localized: "Creating a new key…", bundle: .module) : String(localized: "Change recovery key", bundle: .module))
                                if !deviceHasKey {
                                    Text("Verify this device first: only a verified device can replace the key.", bundle: .module)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(!deviceHasKey || changingRecoveryKey)
                        .accessibilityIdentifier("change-recovery-key")
                    }
                    if resetIdentity != nil {
                        Button(String(localized: "Lost your recovery key?", bundle: .module)) { resettingIdentity = true }
                            .accessibilityIdentifier("lost-recovery-key")
                    }
                } header: {
                    Text("Security", bundle: .module)
                } footer: {
                    Text("A verified device can read your encrypted history. The recovery key restores it on a new device.", bundle: .module)
                }
            }
            if let notificationStatus {
                Section {
                    LabeledContent(String(localized: "Notifications", bundle: .module), value: notifications)
                    if let openSystemSettings { Button(String(localized: "Open iOS Settings", bundle: .module), action: openSystemSettings) }
                } header: {
                    Text("Notifications", bundle: .module)
                } footer: {
                    Text("Alerts, sounds and the badge are allowed or turned off in iOS Settings.", bundle: .module)
                }
                .task { notifications = await notificationStatus() }
            }
            if let notificationDefaults { NotificationDefaultsSection(actions: notificationDefaults) }
            if let keywords = config.notificationKeywords {
                Section {
                    NavigationLink { NotificationKeywordsView(port: keywords) } label: { Label(String(localized: "Keywords", bundle: .module), systemImage: "text.badge.star") }
                        .accessibilityIdentifier("notification-keywords")
                } footer: {
                    Text("Get a notification when a message contains a word you choose.", bundle: .module)
                }
            }
            if let storage = config.storage { StorageSettingsSection(actions: storage, preferences: preferences) }
            if let searchIndex = config.searchIndex { SearchIndexSettingsSection(actions: searchIndex) }
            if let diagnostics {
                Section {
                    NavigationLink { DiagnosticsView(report: diagnostics, exportZip: exportDiagnosticsZip, reconcile: reconcile) } label: {
                        // At accessibility sizes the count goes under the title: side by side the title was squeezed to a
                        // narrow column that broke "Diagnostics" mid-word.
                        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.xs)) : AnyLayout(HStackLayout())
                        layout {
                            Label(String(localized: "Diagnostics", bundle: .module), systemImage: "stethoscope")
                            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                            if let count = unexplainedCount {
                                if count > 0 {
                                    Text("\(count) unexplained", bundle: .module)
                                        .font(HaloTypography.captionEmphasis)
                                        .padding(.horizontal, 7).padding(.vertical, HaloSpacing.xxs)
                                        .background(HaloColor.attention, in: Capsule())
                                        .foregroundStyle(HaloColor.onAttention)
                                } else {
                                    Text("0 unexplained", bundle: .module).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("diagnostics")
                } footer: {
                    Text("A short report you can share when something looks wrong. It holds no messages, names or account IDs.", bundle: .module)
                }
                .task {
                    if let unexplainedAuditCount { unexplainedCount = await unexplainedAuditCount() }
                }
            }
            Section(String(localized: "About", bundle: .module)) {
                LabeledContent(String(localized: "Version", bundle: .module), value: "\(version) (\(build))")
                Button { showingWhatsNew = true } label: { Label(String(localized: "What's New", bundle: .module), systemImage: "sparkles") }
                    .accessibilityIdentifier("whats-new")
                Button { showingFeedback = true } label: { Label(String(localized: "Send feedback", bundle: .module), systemImage: "envelope") }
                    .accessibilityIdentifier("send-feedback")
                if let privacyURL = URL(string: "https://halo.mbm.one/privacy") {
                    Link(destination: privacyURL) { Label(String(localized: "Privacy policy", bundle: .module), systemImage: "hand.raised") }
                }
                if let supportURL = URL(string: "https://halo.mbm.one/support") {
                    Link(destination: supportURL) { Label(String(localized: "Support", bundle: .module), systemImage: "questionmark.circle") }
                }
                NavigationLink { AcknowledgementsView() } label: { Label(String(localized: "Acknowledgements", bundle: .module), systemImage: "doc.text") }
                    .accessibilityIdentifier("acknowledgements")
            }
            // Last and on its own, away from everyday settings, so it isn't tapped by accident (it still asks first).
            Section {
                Button(String(localized: "Sign out", bundle: .module), role: .destructive) { confirmingSignOut = true }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("sign-out")
            }
        }
        .modifier(AccessibilityStackedLabels())
        .scrollEdgeEffectHidden(true, for: .top)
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
        .task { if let changePassword { canChangePassword = await changePassword.isAvailable() } }
        .sheet(isPresented: $verifying) { verifyDevice?.makeView() }
        .onChange(of: verifyDevice?.isNeeded() ?? false) { _, needed in if !needed { verifying = false } }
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
            Text("Synced data on this device will be removed. You can sign back in anytime.", bundle: .module)
        }
        .sheet(isPresented: $showingFeedback) {
            FeedbackSheetView(version: version, build: build, exportDiagnosticsZip: exportDiagnosticsZip)
        }
        .sheet(isPresented: $showingWhatsNew) {
            WhatsNewView(version: version) { showingWhatsNew = false }
        }
    }
}

/// Settings → Bots: the accounts whose recognised messages show as cards (synced via `one.mbm.halo.bot_allowlist`).
private struct BotsSection: View {
    @State private var editor: BotListEditor
    @State private var newBot = ""

    init(preferences: PreferencesStore, sync: (@Sendable (_ old: [String], _ new: [String]) async -> [String]?)? = nil) {
        _editor = State(initialValue: BotListEditor(senders: preferences.botSenders, store: { preferences.botSenders = $0 }, sync: sync))
    }

    static func looksLikeUserID(_ text: String) -> Bool {
        text.hasPrefix("@") && text.contains(":") && !text.contains(" ") && text.count > 3 && !text.hasSuffix(":")
    }

    var body: some View {
        Section {
            ForEach(editor.senders, id: \.self) { Text($0).font(.callout) }
                .onDelete { editor.remove(atOffsets: $0) }
            HStack {
                field
                Button(String(localized: "Add", bundle: .module), action: add).buttonStyle(.borderless).disabled(!canAdd)
            }
        } header: {
            Text("Bots", bundle: .module)
        } footer: {
            Text(editor.syncFailed
                ? String(localized: "Saved on this device, but couldn't sync to your account. Check your connection and try again.", bundle: .module)
                : String(localized: "Messages from these accounts that Halo recognises are shown as cards, with the original one tap away. Synced across your Halo devices.", bundle: .module))
        }
    }

    private var trimmed: String { newBot.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool { Self.looksLikeUserID(trimmed) && !editor.senders.contains(trimmed) }

    @ViewBuilder private var field: some View {
        #if os(iOS)
        TextField(String(localized: "@bot:server.org", bundle: .module), text: $newBot)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit(add)
        #else
        TextField(String(localized: "@bot:server.org", bundle: .module), text: $newBot).onSubmit(add)
        #endif
    }

    private func add() {
        guard canAdd else { return }
        editor.add(trimmed)
        newBot = ""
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

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your recovery key", bundle: .module).font(.title2.bold())
                Text("Keep this key somewhere safe, like a password manager. It is the only way to read your encrypted history on a new device. Halo can't show it again.", bundle: .module)
                Text(key)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityIdentifier("recovery-key")
                HStack(spacing: 16) {
                    #if canImport(UIKit)
                    Button {
                        SensitivePasteboard.copy(key)
                        copied = true
                    } label: {
                        Label(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy key", bundle: .module), systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    #endif
                    ShareLink(String(localized: "Share", bundle: .module), item: key)
                }
                Spacer()
                Button { done() } label: { Text("I've saved it", bundle: .module).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding()
        }
        .interactiveDismissDisabled()
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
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
/// and `.zip` diagnostics archive export (ROOM_LIST FR-8, SETTINGS §3, LOGGING_AND_DIAGNOSTICS §3).
public struct DiagnosticsView: View {
    private let report: @Sendable () async -> String
    private let exportZip: (@Sendable () async -> URL?)?
    private let reconcile: (@Sendable () async -> Void)?
    @State private var text = ""
    @State private var zipURL: URL?
    @State private var reconciling = false
    @State private var reconciled = false
    @State private var copied = false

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
            Section(String(localized: "Report", bundle: .module)) {
                Text(text.isEmpty ? String(localized: "Collecting…", bundle: .module) : text)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("diagnostics-report")
                #if canImport(UIKit)
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                } label: {
                    Label(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy report", bundle: .module), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(text.isEmpty)
                #endif
                if let zipURL {
                    ShareLink(item: zipURL) {
                        Label(String(localized: "Export diagnostics (.zip)", bundle: .module), systemImage: "archivebox")
                    }
                    .accessibilityIdentifier("export-diagnostics-zip")
                }
            }
            if let reconcile {
                Section {
                    Button {
                        reconciling = true
                        reconciled = false
                        Task {
                            await reconcile()
                            text = await report()
                            if let exportZip { zipURL = await exportZip() }
                            reconciling = false
                            reconciled = true
                        }
                    } label: {
                        Label(reconciling ? String(localized: "Reconciling…", bundle: .module) : String(localized: "Reconcile now", bundle: .module), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(reconciling)
                    .accessibilityIdentifier("reconcile-now")
                } footer: {
                    Text(reconciled ? String(localized: "Unread state and badge reconciled.", bundle: .module) : String(localized: "Flushes pending read receipts and re-evaluates unread state and the app badge.", bundle: .module))
                }
            }
        }
        .navigationTitle(String(localized: "Diagnostics", bundle: .module))
        .toolbar {
            if let zipURL {
                ToolbarItem(placement: .primaryAction) { ShareLink(item: zipURL) }
            } else if !text.isEmpty {
                ToolbarItem(placement: .primaryAction) { ShareLink(item: text) }
            }
        }
        .task {
            text = await report()
            if let exportZip { zipURL = await exportZip() }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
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
        .scrollEdgeEffectHidden(true, for: .top)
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
