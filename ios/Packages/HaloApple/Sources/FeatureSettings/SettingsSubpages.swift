#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Lightweight summary of the signed-in account displayed in the Settings Profile Hero card.
public struct SettingsProfileSummary: Sendable, Equatable {
    public let displayName: String?
    public let userID: String?
    public let avatarData: Data?

    public init(displayName: String? = nil, userID: String? = nil, avatarData: Data? = nil) {
        self.displayName = displayName
        self.userID = userID
        self.avatarData = avatarData
    }

    /// Best human-readable primary title: display name if present, else Matrix user ID, else nil (caller supplies localized fallback).
    var primaryName: String? {
        if let displayName {
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        if let userID {
            let trimmed = userID.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    /// Matrix user ID shown beneath the display name when distinct from the primary title.
    var secondaryHandle: String? {
        guard let userID else { return nil }
        let trimmed = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != primaryName else { return nil }
        return trimmed
    }
}

// MARK: - Shared Hub & Sub-Page Chrome

/// Applies Halo's inline navigation bar chrome and AX5 stacked label rule to every Settings sub-page.
struct SettingsSubpageChrome: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .haloReadableListColumn()
            .modifier(AccessibilityStackedLabels())
            .haloTopFade(.grouped)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .haloToolbarTitle()
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}

extension View {
    func settingsSubpageChrome(title: String) -> some View {
        modifier(SettingsSubpageChrome(title: title))
    }
}

/// Standard Settings hub row: `28×28` semantic `FeatureIconBadge` + title + optional trailing status value.
struct SettingsHubRow: View {
    let systemImage: String
    let tone: FeatureIconTone
    let title: String
    var value: String?
    var showsDisclosureChevron: Bool = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                FeatureIconBadge(systemName: systemImage, tone: tone, size: 28)
                Text(title)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                trailingContent
            }
            .padding(.vertical, HaloSpacing.xxs)
        } else {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: systemImage, tone: tone, size: 28)
                Text(title)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: HaloSpacing.s)
                trailingContent
            }
        }
    }

    @ViewBuilder
    private var trailingContent: some View {
        if value?.isEmpty == false || showsDisclosureChevron {
            HStack(spacing: HaloSpacing.xs) {
                if let value, !value.isEmpty {
                    Text(value)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                if showsDisclosureChevron {
                    Image(systemName: "chevron.right")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textSecondary.opacity(0.45))
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

/// Profile Hero card at the top of Settings: avatar, display name, `@handle`, and a pill once this device is verified.
struct SettingsProfileHeroCard: View {
    let summary: SettingsProfileSummary
    /// Whether to say this device is verified; nothing is said when it isn't.
    let isVerified: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var resolvedTitle: String {
        summary.primaryName ?? String(localized: "Profile", bundle: .module)
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.m))

        layout {
            AvatarCircle(name: resolvedTitle, imageData: summary.avatarData, size: 56)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(resolvedTitle)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let handle = summary.secondaryHandle {
                    Text(handle)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if isVerified {
                    verifiedPill
                        .padding(.top, HaloSpacing.xxs)
                }
            }
        }
        .padding(.vertical, HaloSpacing.xs)
    }

    private var verifiedPill: some View {
        HaloStatusPill(
            String(localized: "Verified device", bundle: .module),
            systemImage: "checkmark.shield.fill",
            tone: .teal
        )
    }
}

/// Conditional callout shown directly beneath the Profile Hero when this device still needs the recovery key.
struct SettingsVerifyDeviceBanner: View {
    let onVerify: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let bannerTone: FeatureIconTone = .orange
        let tintBackground = bannerTone.backgroundColor(dark: dark)
        let tintForeground = bannerTone.foregroundColor(dark: dark, highContrast: highContrast)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.m))

        Button(action: onVerify) {
            layout {
                FeatureIconBadge(systemName: "lock.shield", tone: .orange, size: 34)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text("Verify this device", bundle: .module)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Verify with another device or your recovery key to read encrypted history.", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(tintForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: HaloSpacing.xs)
                }
                Text("Verify", bundle: .module)
                    .font(HaloTypography.meta.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
                    .padding(.horizontal, HaloSpacing.m)
                    .padding(.vertical, HaloSpacing.xs)
                    .background(HaloColor.bgElevated.opacity(dark ? 0.80 : 0.92), in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(tintForeground.opacity(highContrast ? 0.45 : 0.18), lineWidth: 1)
                    )
            }
            .padding(.vertical, HaloSpacing.xs)
        }
        .buttonStyle(.haloPressRow)
        .listRowBackground(tintBackground.opacity(dark ? 0.72 : 0.85))
        .accessibilityIdentifier("verify-device")
    }
}

// MARK: - Sub-Page 1: Appearance & Effects

struct AppearanceAndEffectsSettingsView: View {
    let preferences: PreferencesStore
    let appIcon: AppIconActions?
    let roomBackgrounds: RoomBackgroundStore?
    @Binding var appearance: AppAppearance
    @Binding var effectSound: Bool
    @Binding var effectHaptics: Bool
    @Binding var followFocusFilter: Bool
    @State private var effectVolume: Double
    @State private var effectHapticIntensity: Double
    @State private var effectVisualLevel: EffectVisualLevel
    @State private var effectReduceMotion: Bool
    @State private var effectEfficientQuality: Bool

    init(preferences: PreferencesStore, appIcon: AppIconActions?, roomBackgrounds: RoomBackgroundStore? = nil, appearance: Binding<AppAppearance>, effectSound: Binding<Bool>, effectHaptics: Binding<Bool>,
         followFocusFilter: Binding<Bool>) {
        self.preferences = preferences
        self.appIcon = appIcon
        self.roomBackgrounds = roomBackgrounds
        _appearance = appearance
        _effectSound = effectSound
        _effectHaptics = effectHaptics
        _followFocusFilter = followFocusFilter
        _effectVolume = State(initialValue: preferences.effectVolume)
        _effectHapticIntensity = State(initialValue: preferences.effectHapticIntensity)
        _effectVisualLevel = State(initialValue: preferences.effectVisualLevel)
        _effectReduceMotion = State(initialValue: preferences.effectReduceMotion)
        _effectEfficientQuality = State(initialValue: preferences.effectEfficientQuality)
    }

    var body: some View {
        HaloGroupedList {
            Section {
                Picker(String(localized: "Theme", bundle: .module), selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("appearance")
                .onChange(of: appearance) { _, value in preferences.appearance = value }
                NavigationLink {
                    MessageColorsSettingsView(preferences: preferences)
                } label: {
                    LabeledContent(String(localized: "Message colors", bundle: .module), value: preferences.messageColors.title)
                }
                .accessibilityIdentifier("message-colors")
                if let roomBackgrounds {
                    NavigationLink {
                        ChatBackgroundSettingsView(store: roomBackgrounds, preferences: preferences)
                    } label: {
                        LabeledContent(
                            String(localized: "Chat background", bundle: .module),
                            value: ChatBackgroundSettingsView.name(of: roomBackgrounds.defaultBackground)
                        )
                    }
                    .accessibilityIdentifier("chat-background")
                }
            if let appIcon {
                NavigationLink {
                    AppIconSettingsView(actions: appIcon)
                } label: {
                    LabeledContent(
                        String(localized: "App icon", bundle: .module),
                        value: AppIconViewModel.choice(named: appIcon.currentName())?.title ?? ""
                    )
                }
                .accessibilityIdentifier("app-icon")
            }
            } header: {
                Text("Appearance", bundle: .module)
            } footer: {
                Text("Text size follows Dynamic Type.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Effect sounds", bundle: .module), isOn: $effectSound)
                    .accessibilityIdentifier("effect-sound")
                    .onChange(of: effectSound) { _, value in preferences.effectSound = value }
                if effectSound {
                    LabeledContent(String(localized: "Sound volume", bundle: .module)) {
                        Slider(value: $effectVolume, in: 0.1...1)
                            .accessibilityLabel(Text("Sound volume", bundle: .module))
                    }
                    .accessibilityIdentifier("effect-volume")
                    .onChange(of: effectVolume) { _, value in preferences.effectVolume = value }
                }
                Toggle(String(localized: "Effect haptics", bundle: .module), isOn: $effectHaptics)
                    .accessibilityIdentifier("effect-haptics")
                    .onChange(of: effectHaptics) { _, value in preferences.effectHaptics = value }
                if effectHaptics {
                    LabeledContent(String(localized: "Haptic strength", bundle: .module)) {
                        Slider(value: $effectHapticIntensity, in: 0.2...1)
                            .accessibilityLabel(Text("Haptic strength", bundle: .module))
                    }
                    .accessibilityIdentifier("effect-haptic-intensity")
                    .onChange(of: effectHapticIntensity) { _, value in preferences.effectHapticIntensity = value }
                }
                Picker(String(localized: "Effect detail", bundle: .module), selection: $effectVisualLevel) {
                    Text("Subtle", bundle: .module).tag(EffectVisualLevel.subtle)
                    Text("Balanced", bundle: .module).tag(EffectVisualLevel.balanced)
                    Text("Full", bundle: .module).tag(EffectVisualLevel.full)
                }
                .accessibilityIdentifier("effect-visual-level")
                .onChange(of: effectVisualLevel) { _, value in preferences.effectVisualLevel = value }
                Toggle(String(localized: "Reduce effect motion", bundle: .module), isOn: $effectReduceMotion)
                    .accessibilityIdentifier("effect-reduce-motion")
                    .onChange(of: effectReduceMotion) { _, value in preferences.effectReduceMotion = value }
                Toggle(String(localized: "Save battery", bundle: .module), isOn: $effectEfficientQuality)
                    .accessibilityIdentifier("effect-efficient-quality")
                    .onChange(of: effectEfficientQuality) { _, value in preferences.effectEfficientQuality = value }
            } header: {
                Text("Effects", bundle: .module)
            } footer: {
                Text("Fireworks, hugs and other effects people send play once when you see them. Sound, haptics and the picture are separate: turning one off leaves the others on. Sounds follow the Ring/Silent switch and stay quiet while other audio plays. With Reduce Motion on, here or in Accessibility settings, an effect shows as a still picture that fades in and out. Save battery uses simpler effects.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Follow Focus filters", bundle: .module), isOn: $followFocusFilter)
                    .accessibilityIdentifier("follow-focus-filter")
                    .onChange(of: followFocusFilter) { _, value in preferences.followFocusFilter = value }
            } header: {
                Text("Focus", bundle: .module)
            } footer: {
                Text("When on, a Focus with a Halo filter (Settings → Focus → Halo) shows only the chats it picks while that Focus is on. When off, Halo always shows every chat.", bundle: .module)
            }
        }
        .settingsSubpageChrome(title: String(localized: "Appearance & Effects", bundle: .module))
    }
}

// MARK: - Sub-Page 2: Notifications

struct NotificationsSettingsView: View {
    let notificationStatus: (@Sendable () async -> String)?
    let openSystemSettings: (() -> Void)?
    let notificationDefaults: NotificationDefaultsActions?
    let notificationKeywords: (any NotificationKeywordsPort)?
    let preferences: PreferencesStore
    @Binding var statusText: String

    var body: some View {
        HaloGroupedList {
            if let notificationStatus {
                Section {
                    LabeledContent(String(localized: "Notifications", bundle: .module), value: statusText)
                    if let openSystemSettings {
                        Button(String(localized: "Open iOS Settings", bundle: .module), action: openSystemSettings)
                    }
                } header: {
                    Text("Permission", bundle: .module)
                } footer: {
                    Text("Alerts, sounds and the badge are allowed or turned off in iOS Settings.", bundle: .module)
                }
                .task { statusText = await notificationStatus() }
            }

            Section {
                Toggle(String(localized: "To-dos due today", bundle: .module), isOn: Binding(get: { preferences.remindsOfDueTodos }, set: { preferences.remindsOfDueTodos = $0 }))
                    .accessibilityIdentifier("reminds-of-due-todos")
            } header: {
                Text("Reminders", bundle: .module)
            } footer: {
                Text("This device reminds you at 9:00 on the day a to-do of yours is due.", bundle: .module)
            }

            if let notificationDefaults {
                NotificationDefaultsSection(actions: notificationDefaults)
            }

            if let notificationKeywords {
                Section {
                    NavigationLink {
                        NotificationKeywordsView(port: notificationKeywords)
                    } label: {
                        SettingsHubRow(
                            systemImage: "text.badge.star",
                            tone: .rose,
                            title: String(localized: "Keywords", bundle: .module)
                        )
                    }
                    .accessibilityIdentifier("notification-keywords")
                } footer: {
                    Text("Get a notification when a message contains a word you choose.", bundle: .module)
                }
            }
        }
        .settingsSubpageChrome(title: String(localized: "Notifications", bundle: .module))
    }
}

// MARK: - Sub-Page 3: Privacy & Link Previews

struct PrivacySettingsView: View {
    let preferences: PreferencesStore
    @State var inviteBlocking: InviteBlockingModel?
    let onPrivateReceiptsChange: (Bool) -> Void
    @Binding var privateReceipts: Bool
    @Binding var sendTypingNotices: Bool
    @Binding var privacyBlur: Bool
    @Binding var chatsInSystemSearch: Bool
    @Binding var linkPreviews: Bool
    @Binding var linkPreviewsInEncryptedChats: Bool

    var body: some View {
        HaloGroupedList {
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

            if let inviteBlocking {
                InviteBlockingSection(model: inviteBlocking)
            }

            Section {
                Toggle(String(localized: "To-dos in widgets", bundle: .module), isOn: Binding(get: { preferences.todosInWidgets }, set: { preferences.todosInWidgets = $0 }))
                    .accessibilityIdentifier("todos-in-widgets")
            } header: {
                Text("Widgets", bundle: .module)
            } footer: {
                Text("The Today widget shows what your to-dos say, so anyone who sees your Home Screen can read them. When this is off, or App Lock is on, it shows only how many are due.", bundle: .module)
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
        }
        .settingsSubpageChrome(title: String(localized: "Privacy", bundle: .module))
        .task { await inviteBlocking?.follow() }
    }
}

// MARK: - Sub-Page 4: Security & App Lock

struct SecuritySettingsView: View {
    let security: (@MainActor () -> [StorageSize])?
    let appLock: AppLockCoordinator?
    let verifyDevice: VerifyDeviceAction?
    let setUpRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    let replaceRecovery: (@MainActor () async -> Result<String, SettingsMessage>)?
    let resetIdentity: IdentityResetActions?
    let devices: DevicesSettingsActions?
    let changePassword: ChangePasswordActions?
    let canChangePassword: Bool
    let deactivateAccount: DeactivateAccountActions?
    let canDeactivateInApp: Bool
    let onVerifyTap: () -> Void
    let onSetUpRecovery: () -> Void
    let onChangeRecoveryKey: () -> Void
    let onLostRecoveryKey: () -> Void
    let settingUpRecovery: Bool
    let changingRecoveryKey: Bool
    @State var accountPage: AccountPageModel?

    var body: some View {
        HaloGroupedList {
            if let verifyDevice, verifyDevice.isNeeded() {
                Section {
                    SettingsVerifyDeviceBanner(onVerify: onVerifyTap)
                }
            }

            if let appLock {
                AppLockSettingsRows(appLock: appLock)
            }

            if let security {
                let rows = security()
                let actions = RecoveryKeyActions(rows)
                Section {
                    ForEach(rows) { LabeledContent($0.name, value: $0.text) }
                    if setUpRecovery != nil, actions.offersSetUp {
                        Button(
                            settingUpRecovery
                                ? String(localized: "Setting up…", bundle: .module)
                                : String(localized: "Set up recovery key", bundle: .module),
                            action: onSetUpRecovery
                        )
                        .disabled(settingUpRecovery)
                        .accessibilityIdentifier("set-up-recovery")
                    }
                    if replaceRecovery != nil, actions.offersChange {
                        Button(action: onChangeRecoveryKey) {
                            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                                Text(
                                    changingRecoveryKey
                                        ? String(localized: "Creating a new key…", bundle: .module)
                                        : String(localized: "Change recovery key", bundle: .module)
                                )
                                if !actions.deviceHasKey {
                                    Text("Verify this device first: only a verified device can replace the key.", bundle: .module)
                                        .font(HaloTypography.caption)
                                        .foregroundStyle(HaloColor.textSecondary)
                                }
                            }
                        }
                        .disabled(!actions.deviceHasKey || changingRecoveryKey)
                        .accessibilityIdentifier("change-recovery-key")
                    }
                    if resetIdentity != nil, actions.offersChange {
                        Button(String(localized: "Lost your recovery key?", bundle: .module), action: onLostRecoveryKey)
                            .accessibilityIdentifier("lost-recovery-key")
                    }
                } header: {
                    Text("Encryption & backup", bundle: .module)
                } footer: {
                    Text("A verified device can read your encrypted history. The recovery key restores it on a new device.", bundle: .module)
                }
            }

            if changePassword != nil && canChangePassword {
                Section(String(localized: "Access", bundle: .module)) {
                    if let changePassword, canChangePassword {
                        NavigationLink {
                            ChangePasswordView(actions: changePassword)
                        } label: {
                            SettingsHubRow(
                                systemImage: "key.fill",
                                tone: .amber,
                                title: String(localized: "Change password", bundle: .module)
                            )
                        }
                        .accessibilityIdentifier("change-password")
                    }
                }
            }

            Section {
                if let accountPage, accountPage.isAvailable {
                    AccountPageButton(title: String(localized: "Manage account", bundle: .module), model: accountPage) {
                        await accountPage.open()
                    }
                    .accessibilityIdentifier("manage-account")
                    AccountPageButton(title: String(localized: "Deactivate account", bundle: .module), model: accountPage) {
                        await accountPage.open(.deactivate, fallback: .profile)
                    }
                    .foregroundStyle(HaloColor.danger)
                    .accessibilityIdentifier("deactivate-account-oidc")
                } else if let deactivateAccount, canDeactivateInApp {
                    NavigationLink {
                        DeactivateAccountView(actions: deactivateAccount)
                    } label: {
                        SettingsHubRow(
                            systemImage: "person.crop.circle.badge.xmark",
                            tone: .rose,
                            title: String(localized: "Deactivate account", bundle: .module)
                        )
                    }
                    .accessibilityIdentifier("deactivate-account")
                } else {
                    Text("To manage or delete your account, visit your Matrix server provider's website.", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            } header: {
                Text("Account management", bundle: .module)
            } footer: {
                if accountPage?.isAvailable == true {
                    Text("Opens your server provider's website, where you change or delete your account.", bundle: .module)
                }
            }
        }
        .settingsSubpageChrome(title: String(localized: "Security", bundle: .module))
        .task { await accountPage?.load() }
    }
}

// MARK: - Sub-Page 5: Chats & Media

struct ChatsMediaSettingsView: View {
    let preferences: PreferencesStore
    let loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)?
    let saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)?
    @Binding var mediaPreviews: MediaPreviewChoice
    @Binding var mediaPreviewsLoaded: Bool
    @State private var mediaPreviewsFailed = false
    @State private var showsCollections: Bool

    init(
        preferences: PreferencesStore,
        loadMediaPreviews: (@Sendable () async -> MediaPreviewChoice)?, saveMediaPreviews: (@Sendable (MediaPreviewChoice) async -> Bool)?,
        mediaPreviews: Binding<MediaPreviewChoice>, mediaPreviewsLoaded: Binding<Bool>
    ) {
        self.preferences = preferences
        self.loadMediaPreviews = loadMediaPreviews
        self.saveMediaPreviews = saveMediaPreviews
        _mediaPreviews = mediaPreviews
        _mediaPreviewsLoaded = mediaPreviewsLoaded
        _showsCollections = State(initialValue: preferences.showsCollections)
    }

    var body: some View {
        HaloGroupedList {
            Section {
                Toggle(String(localized: "Show Services", bundle: .module), isOn: $showsCollections)
                    .accessibilityIdentifier("show-collections")
                    .onChange(of: showsCollections) { _, value in preferences.showsCollections = value }
            } header: {
                Text("Chat list", bundle: .module)
            } footer: {
                Text("The row in your chat list that opens Media Gallery, Daylog, Cards, To-dos, Expenses and Badges. When it's hidden, search the chat list for their names to open them.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Transcribe voice messages", bundle: .module), isOn: Binding(get: { preferences.transcribesVoiceMessages }, set: { preferences.transcribesVoiceMessages = $0 }))
                    .accessibilityIdentifier("transcribe-voice-messages")
            } header: {
                Text("Voice messages", bundle: .module)
            } footer: {
                Text("Shows what voice messages say, in the languages set on this device. This device does the work and keeps the text encrypted; nobody else gets it. iOS may download a language first. Not every device can do this. Turning it off deletes all transcripts here.", bundle: .module)
            }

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
                            if await saveMediaPreviews(new) {
                                mediaPreviewsFailed = false
                            } else {
                                mediaPreviewsFailed = true
                                mediaPreviewsLoaded = false
                                mediaPreviews = old
                                mediaPreviewsLoaded = true
                            }
                        }
                    }
                } header: {
                    Text("Media", bundle: .module)
                } footer: {
                    Text(
                        mediaPreviewsFailed
                            ? String(localized: "That couldn't be saved. Check your connection and try again.", bundle: .module)
                            : String(localized: "Photos that aren't shown wait for a tap. Applies to chats you open from now on, on all your devices.", bundle: .module)
                    )
                }
                .task {
                    guard let loadMediaPreviews, !mediaPreviewsLoaded else { return }
                    mediaPreviews = await loadMediaPreviews()
                    mediaPreviewsLoaded = true
                }
            }
        }
        .settingsSubpageChrome(title: String(localized: "Chats & Media", bundle: .module))
    }
}

// MARK: - Sub-Page 6: Storage & Search

struct StorageAndSearchSettingsView: View {
    let storage: StorageSettingsActions?
    let searchIndex: SearchIndexSettingsActions?
    let preferences: PreferencesStore

    var body: some View {
        HaloGroupedList {
            if let storage {
                StorageSettingsSection(actions: storage, preferences: preferences)
            }
            if let searchIndex {
                SearchIndexSettingsSection(actions: searchIndex)
            }
        }
        .settingsSubpageChrome(title: String(localized: "Storage & Search", bundle: .module))
    }
}

// MARK: - Sub-Page 7: About & Feedback

struct AboutSettingsView: View {
    let version: String
    let build: String
    let onWhatsNew: () -> Void
    let onFeedback: () -> Void

    var body: some View {
        HaloGroupedList {
            Section(String(localized: "About", bundle: .module)) {
                LabeledContent(String(localized: "Version", bundle: .module), value: "\(version) (\(build))")
                Button(action: onWhatsNew) {
                    SettingsHubRow(
                        systemImage: "sparkles",
                        tone: .violet,
                        title: String(localized: "What's New", bundle: .module)
                    )
                }
                .buttonStyle(.haloPressRow)
                .accessibilityIdentifier("whats-new")

                Button(action: onFeedback) {
                    SettingsHubRow(
                        systemImage: "envelope.fill",
                        tone: .blue,
                        title: String(localized: "Send feedback", bundle: .module)
                    )
                }
                .buttonStyle(.haloPressRow)
                .accessibilityIdentifier("send-feedback")

                if let privacyURL = URL(string: "https://halo.mbm.one/privacy") {
                    Link(destination: privacyURL) {
                        HStack {
                            SettingsHubRow(
                                systemImage: "hand.raised.fill",
                                tone: .teal,
                                title: String(localized: "Privacy policy", bundle: .module)
                            )
                            Image(systemName: "arrow.up.right")
                                .font(HaloTypography.captionEmphasis)
                                .foregroundStyle(HaloColor.textSecondary.opacity(0.6))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                }
                if let supportURL = URL(string: "https://halo.mbm.one/support") {
                    Link(destination: supportURL) {
                        HStack {
                            SettingsHubRow(
                                systemImage: "questionmark.circle.fill",
                                tone: .indigo,
                                title: String(localized: "Support", bundle: .module)
                            )
                            Image(systemName: "arrow.up.right")
                                .font(HaloTypography.captionEmphasis)
                                .foregroundStyle(HaloColor.textSecondary.opacity(0.6))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                }
                NavigationLink {
                    AcknowledgementsView()
                } label: {
                    SettingsHubRow(
                        systemImage: "doc.text.fill",
                        tone: .amber,
                        title: String(localized: "Acknowledgements", bundle: .module)
                    )
                }
                .accessibilityIdentifier("acknowledgements")
            }
        }
        .settingsSubpageChrome(title: String(localized: "About & Feedback", bundle: .module))
    }
}
#endif
