import Foundation

/// Device-level appearance choice.
public enum AppAppearance: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .system: coreString("System")
        case .light: coreString("Light")
        case .dark: coreString("Dark")
        }
    }
}

/// Device-level user preferences persisted outside Matrix sync state.
public struct PreferencesSnapshot: Sendable, Equatable, Codable {
    /// `true`: send read receipts as `m.read.private`. Default `false` (public `m.read`).
    public var privateReceipts: Bool
    /// `true` (default): send outgoing typing notices.
    public var sendTypingNotices: Bool
    /// `true` (default): hide screen content in app switcher when inactive.
    public var privacyBlur: Bool
    public var appearance: AppAppearance
    /// The message bubble colours, by their name in the design system's catalogue; empty is Halo's own.
    public var bubbleTheme: String
    /// Last marketing version (`CFBundleShortVersionString`) for which What's New was shown.
    public var lastSeenWhatsNewVersion: String?
    /// `true`: joined chat names are offered to Siri, Shortcuts and Spotlight. Default `false`: opt-in, names leave the app.
    public var chatsInSystemSearch: Bool
    /// `true`: the Today widget shows what the person's to-dos say. Default `false`: opt-in, the words leave the encrypted index.
    public var todosInWidgets: Bool
    /// `true`: a Focus's Halo filter (Settings → Focus → Halo) narrows the chat list while that Focus is on.
    /// Default `false`: the chat list always shows every chat.
    public var followFocusFilter: Bool
    /// `true` (default): the chat list includes the "Services" row.
    public var showsCollections: Bool
    /// When the user last opened Services (used alongside waiting cards and due items to sort the row).
    public var lastOpenedServicesAt: Date?
    /// `true` (default): a to-do of the person's is reminded of at 9:00 on the day it is due.
    public var remindsOfDueTodos: Bool
    /// `true` (default): voice messages get a transcript, made on this device.
    public var transcribesVoiceMessages: Bool
    /// `true`: reading older messages for search is paused. Messages that arrive are still added.
    public var searchHistoryPaused: Bool
    /// `true`: older messages are also read on mobile data. Default `false`.
    public var searchHistoryOnMobileData: Bool
    /// SDK media cache retention policy (defaults to 1 GB / 30 days).
    public var mediaCacheRetention: MediaCacheRetention
    /// `true`: the homeserver fetches a preview of the first web link of a message. Default `false`: opt-in, links leave the app.
    public var linkPreviews: Bool
    /// `true`: also for end-to-end encrypted chats, so the homeserver sees those links. Default `false`; only used while `linkPreviews` is on.
    public var linkPreviewsInEncryptedChats: Bool
    /// Emoji picked most recently in the composer and reaction picker, newest first, at most `recentEmojiLimit`.
    public var recentEmoji: [String]
    /// `true`: Halo asks for Face ID, Touch ID or the device passcode when it opens. Default `false`.
    public var appLockEnabled: Bool
    /// How long Halo may stay in the background before App Lock asks again. Default one minute.
    public var appLockDelay: AppLockDelay

    /// `true` (default): celebration effects play their sound (still following the Ring/Silent switch).
    public var effectSound: Bool
    /// `true` (default): celebration effects play their haptics.
    public var effectHaptics: Bool
    /// `true`: effects use their Reduce Motion form (a still that dissolves in and out) even when the system setting is off.
    public var effectReduceMotion: Bool
    /// Effect sound volume 0…1 (default 1), on top of the system volume.
    public var effectVolume: Double
    /// Effect haptic intensity 0…1 (default 1).
    public var effectHapticIntensity: Double
    /// How much of an effect's picture plays (default `.full`).
    public var effectVisualLevel: EffectVisualLevel
    /// `true`: effects use their efficient quality even where the device could do more. Default `false`.
    public var effectEfficientQuality: Bool
    /// Effects the person starred in the effect picker (`EffectID` raw values), in the order they were starred.
    public var favoriteEffects: [String]
    /// Effects sent most recently, newest first, at most `recentEffectLimit`.
    public var recentEffects: [String]

    public static let recentEmojiLimit = 16
    public static let recentEffectLimit = 8

    /// The two link-preview switches as one value.
    public var linkPreviewSettings: LinkPreviewSettings { LinkPreviewSettings(enabled: linkPreviews, inEncryptedChats: linkPreviewsInEncryptedChats) }

    public init(
        privateReceipts: Bool = false,
        sendTypingNotices: Bool = true,
        privacyBlur: Bool = true,
        appearance: AppAppearance = .system,
        bubbleTheme: String = "",
        lastSeenWhatsNewVersion: String? = nil,
        chatsInSystemSearch: Bool = false,
        todosInWidgets: Bool = false,
        followFocusFilter: Bool = false,
        showsCollections: Bool = true,
        lastOpenedServicesAt: Date? = nil,
        remindsOfDueTodos: Bool = true,
        transcribesVoiceMessages: Bool = true,
        searchHistoryPaused: Bool = false,
        searchHistoryOnMobileData: Bool = false,
        mediaCacheRetention: MediaCacheRetention = .defaultPolicy,
        recentEmoji: [String] = [],
        linkPreviews: Bool = false,
        linkPreviewsInEncryptedChats: Bool = false,
        appLockEnabled: Bool = false,
        appLockDelay: AppLockDelay = .default,
        effectSound: Bool = true,
        effectHaptics: Bool = true,
        effectReduceMotion: Bool = false,
        effectVolume: Double = 1,
        effectHapticIntensity: Double = 1,
        effectVisualLevel: EffectVisualLevel = .full,
        effectEfficientQuality: Bool = false,
        favoriteEffects: [String] = [],
        recentEffects: [String] = []
    ) {
        self.effectSound = effectSound
        self.effectHaptics = effectHaptics
        self.effectReduceMotion = effectReduceMotion
        self.effectVolume = effectVolume
        self.effectHapticIntensity = effectHapticIntensity
        self.effectVisualLevel = effectVisualLevel
        self.effectEfficientQuality = effectEfficientQuality
        self.favoriteEffects = favoriteEffects
        self.recentEffects = recentEffects
        self.linkPreviews = linkPreviews
        self.linkPreviewsInEncryptedChats = linkPreviewsInEncryptedChats
        self.appLockEnabled = appLockEnabled
        self.appLockDelay = appLockDelay
        self.recentEmoji = recentEmoji
        self.searchHistoryPaused = searchHistoryPaused
        self.searchHistoryOnMobileData = searchHistoryOnMobileData
        self.privateReceipts = privateReceipts
        self.sendTypingNotices = sendTypingNotices
        self.privacyBlur = privacyBlur
        self.appearance = appearance
        self.bubbleTheme = bubbleTheme
        self.lastSeenWhatsNewVersion = lastSeenWhatsNewVersion
        self.chatsInSystemSearch = chatsInSystemSearch
        self.todosInWidgets = todosInWidgets
        self.followFocusFilter = followFocusFilter
        self.showsCollections = showsCollections
        self.lastOpenedServicesAt = lastOpenedServicesAt
        self.remindsOfDueTodos = remindsOfDueTodos
        self.transcribesVoiceMessages = transcribesVoiceMessages
        self.mediaCacheRetention = mediaCacheRetention
    }
}

/// How much of a celebration effect's picture plays: fewer small particles, same timing, sound and identity.
public enum EffectVisualLevel: String, Sendable, CaseIterable, Equatable, Codable {
    case subtle, balanced, full
}

/// Port for reading and persisting device-level preferences.
/// Implemented by `HaloPlatform.UserDefaultsPreferencesStore`; faked in `HaloTestSupport`.
public protocol PreferencesPort: Sendable {
    func load() -> PreferencesSnapshot
    func save(_ snapshot: PreferencesSnapshot)
}
