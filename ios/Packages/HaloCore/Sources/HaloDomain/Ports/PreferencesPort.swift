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
    /// Local cache of allowlisted bot user IDs (`one.mbm.halo.bot_allowlist`).
    public var botSenders: [String]
    /// System / Light / Dark theme preference.
    public var appearance: AppAppearance
    /// Last marketing version (`CFBundleShortVersionString`) for which What's New was shown.
    public var lastSeenWhatsNewVersion: String?
    /// `true`: joined chat names are offered to Siri, Shortcuts and Spotlight. Default `false`: opt-in, names leave the app.
    public var chatsInSystemSearch: Bool
    /// `true`: a Focus's Halo filter (Settings → Focus → Halo) narrows the chat list while that Focus is on.
    /// Default `false`: the chat list always shows every chat.
    public var followFocusFilter: Bool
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
        botSenders: [String] = [],
        appearance: AppAppearance = .system,
        lastSeenWhatsNewVersion: String? = nil,
        chatsInSystemSearch: Bool = false,
        followFocusFilter: Bool = false,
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
        favoriteEffects: [String] = [],
        recentEffects: [String] = []
    ) {
        self.effectSound = effectSound
        self.effectHaptics = effectHaptics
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
        self.botSenders = botSenders
        self.appearance = appearance
        self.lastSeenWhatsNewVersion = lastSeenWhatsNewVersion
        self.chatsInSystemSearch = chatsInSystemSearch
        self.followFocusFilter = followFocusFilter
        self.mediaCacheRetention = mediaCacheRetention
    }
}

/// Port for reading and persisting device-level preferences.
/// Implemented by `HaloPlatform.UserDefaultsPreferencesStore`; faked in `HaloTestSupport`.
public protocol PreferencesPort: Sendable {
    func load() -> PreferencesSnapshot
    func save(_ snapshot: PreferencesSnapshot)
}
