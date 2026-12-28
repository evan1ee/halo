import Foundation
import HaloDomain

/// `UserDefaults`-backed `PreferencesPort` implementation.
///
/// Uses the established `halo.*` keys so existing user settings migrate without data loss.
public struct UserDefaultsPreferencesStore: PreferencesPort, Sendable {
    /// `@unchecked Sendable` justification: `UserDefaults` is documented by Apple as thread-safe.
    private struct Box: @unchecked Sendable { let defaults: UserDefaults }
    private let box: Box

    public static let privateReceiptsKey = "halo.privateReadReceipts"
    public static let sendTypingNoticesKey = "halo.sendTypingNotices"
    public static let privacyBlurKey = "halo.privacyBlur"
    public static let appearanceKey = "halo.appearance"
    public static let bubbleThemeKey = "halo.bubbleTheme"
    public static let lastSeenWhatsNewVersionKey = "halo.lastSeenWhatsNewVersion"
    public static let chatsInSystemSearchKey = "halo.chatsInSystemSearch"
    public static let todosInWidgetsKey = "halo.widgets.todos"
    public static let followFocusFilterKey = "halo.followFocusFilter"
    public static let showsCollectionsKey = "halo.chatList.showsCollections"
    public static let lastOpenedServicesAtKey = "halo.chatList.lastOpenedServicesAt"
    public static let remindsOfDueTodosKey = "halo.reminders.dueTodos"
    public static let transcribesVoiceMessagesKey = "halo.voice.transcribes"
    public static let searchHistoryPausedKey = "halo.search.historyPaused"
    public static let searchHistoryOnMobileDataKey = "halo.search.onMobileData"
    public static let mediaCacheMaxSizeKey = "halo.mediaCache.maxSize"
    public static let mediaCacheExpiryKey = "halo.mediaCache.expiry"
    public static let recentEmojiKey = "halo.emoji.recents"
    public static let linkPreviewsKey = "halo.linkPreviews"
    public static let linkPreviewsInEncryptedChatsKey = "halo.linkPreviews.encrypted"
    public static let appLockEnabledKey = "halo.appLock.enabled"
    public static let appLockDelayKey = "halo.appLock.delay"
    public static let effectSoundKey = "halo.effects.sound"
    public static let effectHapticsKey = "halo.effects.haptics"
    public static let effectReduceMotionKey = "halo.effects.reduceMotion"
    public static let effectVolumeKey = "halo.effects.volume"
    public static let effectHapticIntensityKey = "halo.effects.hapticIntensity"
    public static let effectVisualLevelKey = "halo.effects.visualLevel"
    public static let effectEfficientQualityKey = "halo.effects.efficientQuality"
    public static let favoriteEffectsKey = "halo.effects.favorites"
    public static let recentEffectsKey = "halo.effects.recents"

    public init(defaults: UserDefaults = .standard) {
        box = Box(defaults: defaults)
        Self.removeBotLists(from: defaults)
    }

    /// Earlier builds kept the allowlisted bot IDs here; nothing reads them now, so they must not outlive an account.
    private static func removeBotLists(from defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key == "halo.botSenders" || key.hasPrefix("botSenders.v1.") {
            defaults.removeObject(forKey: key)
        }
    }

    public func load() -> PreferencesSnapshot {
        let d = box.defaults
        let maxSize = MediaCacheSizeLimit(rawValue: d.string(forKey: Self.mediaCacheMaxSizeKey) ?? "") ?? MediaCacheRetention.defaultPolicy.maxSize
        let expiry = MediaCacheExpiry(rawValue: d.string(forKey: Self.mediaCacheExpiryKey) ?? "") ?? MediaCacheRetention.defaultPolicy.expiry
        return PreferencesSnapshot(
            privateReceipts: d.bool(forKey: Self.privateReceiptsKey),
            sendTypingNotices: d.object(forKey: Self.sendTypingNoticesKey) as? Bool ?? true,
            privacyBlur: d.object(forKey: Self.privacyBlurKey) as? Bool ?? true,
            appearance: AppAppearance(rawValue: d.string(forKey: Self.appearanceKey) ?? "") ?? .system,
            bubbleTheme: d.string(forKey: Self.bubbleThemeKey) ?? "",
            lastSeenWhatsNewVersion: d.string(forKey: Self.lastSeenWhatsNewVersionKey),
            chatsInSystemSearch: d.bool(forKey: Self.chatsInSystemSearchKey),
            todosInWidgets: d.bool(forKey: Self.todosInWidgetsKey),
            followFocusFilter: d.bool(forKey: Self.followFocusFilterKey),
            showsCollections: d.object(forKey: Self.showsCollectionsKey) as? Bool ?? true,
            lastOpenedServicesAt: d.object(forKey: Self.lastOpenedServicesAtKey) as? Date,
            remindsOfDueTodos: d.object(forKey: Self.remindsOfDueTodosKey) as? Bool ?? true,
            transcribesVoiceMessages: d.object(forKey: Self.transcribesVoiceMessagesKey) as? Bool ?? true,
            searchHistoryPaused: d.bool(forKey: Self.searchHistoryPausedKey),
            searchHistoryOnMobileData: d.bool(forKey: Self.searchHistoryOnMobileDataKey),
            mediaCacheRetention: MediaCacheRetention(maxSize: maxSize, expiry: expiry),
            recentEmoji: d.stringArray(forKey: Self.recentEmojiKey) ?? [],
            linkPreviews: d.bool(forKey: Self.linkPreviewsKey),
            linkPreviewsInEncryptedChats: d.bool(forKey: Self.linkPreviewsInEncryptedChatsKey),
            appLockEnabled: d.bool(forKey: Self.appLockEnabledKey),
            appLockDelay: AppLockDelay(rawValue: d.string(forKey: Self.appLockDelayKey) ?? "") ?? .default,
            effectSound: d.object(forKey: Self.effectSoundKey) as? Bool ?? true,
            effectHaptics: d.object(forKey: Self.effectHapticsKey) as? Bool ?? true,
            effectReduceMotion: d.bool(forKey: Self.effectReduceMotionKey),
            effectVolume: d.object(forKey: Self.effectVolumeKey) as? Double ?? 1,
            effectHapticIntensity: d.object(forKey: Self.effectHapticIntensityKey) as? Double ?? 1,
            effectVisualLevel: EffectVisualLevel(rawValue: d.string(forKey: Self.effectVisualLevelKey) ?? "") ?? .full,
            effectEfficientQuality: d.bool(forKey: Self.effectEfficientQualityKey),
            favoriteEffects: d.stringArray(forKey: Self.favoriteEffectsKey) ?? [],
            recentEffects: d.stringArray(forKey: Self.recentEffectsKey) ?? []
        )
    }

    public func save(_ snapshot: PreferencesSnapshot) {
        let d = box.defaults
        d.set(snapshot.privateReceipts, forKey: Self.privateReceiptsKey)
        d.set(snapshot.sendTypingNotices, forKey: Self.sendTypingNoticesKey)
        d.set(snapshot.privacyBlur, forKey: Self.privacyBlurKey)
        d.set(snapshot.appearance.rawValue, forKey: Self.appearanceKey)
        d.set(snapshot.bubbleTheme, forKey: Self.bubbleThemeKey)
        d.set(snapshot.lastSeenWhatsNewVersion, forKey: Self.lastSeenWhatsNewVersionKey)
        d.set(snapshot.chatsInSystemSearch, forKey: Self.chatsInSystemSearchKey)
        d.set(snapshot.todosInWidgets, forKey: Self.todosInWidgetsKey)
        d.set(snapshot.followFocusFilter, forKey: Self.followFocusFilterKey)
        d.set(snapshot.showsCollections, forKey: Self.showsCollectionsKey)
        d.set(snapshot.lastOpenedServicesAt, forKey: Self.lastOpenedServicesAtKey)
        d.set(snapshot.remindsOfDueTodos, forKey: Self.remindsOfDueTodosKey)
        d.set(snapshot.transcribesVoiceMessages, forKey: Self.transcribesVoiceMessagesKey)
        d.set(snapshot.searchHistoryPaused, forKey: Self.searchHistoryPausedKey)
        d.set(snapshot.searchHistoryOnMobileData, forKey: Self.searchHistoryOnMobileDataKey)
        d.set(snapshot.mediaCacheRetention.maxSize.rawValue, forKey: Self.mediaCacheMaxSizeKey)
        d.set(snapshot.mediaCacheRetention.expiry.rawValue, forKey: Self.mediaCacheExpiryKey)
        d.set(snapshot.recentEmoji, forKey: Self.recentEmojiKey)
        d.set(snapshot.linkPreviews, forKey: Self.linkPreviewsKey)
        d.set(snapshot.linkPreviewsInEncryptedChats, forKey: Self.linkPreviewsInEncryptedChatsKey)
        d.set(snapshot.appLockEnabled, forKey: Self.appLockEnabledKey)
        d.set(snapshot.appLockDelay.rawValue, forKey: Self.appLockDelayKey)
        d.set(snapshot.effectSound, forKey: Self.effectSoundKey)
        d.set(snapshot.effectHaptics, forKey: Self.effectHapticsKey)
        d.set(snapshot.effectReduceMotion, forKey: Self.effectReduceMotionKey)
        d.set(snapshot.effectVolume, forKey: Self.effectVolumeKey)
        d.set(snapshot.effectHapticIntensity, forKey: Self.effectHapticIntensityKey)
        d.set(snapshot.effectVisualLevel.rawValue, forKey: Self.effectVisualLevelKey)
        d.set(snapshot.effectEfficientQuality, forKey: Self.effectEfficientQualityKey)
        d.set(snapshot.favoriteEffects, forKey: Self.favoriteEffectsKey)
        d.set(snapshot.recentEffects, forKey: Self.recentEffectsKey)
    }
}
