import Foundation
import HaloDomain
import Observation

/// Observable store over `PreferencesPort`: the app's only reader and writer of device preferences.
///
/// Settings, the root view and every coordinator share one instance, so a change (appearance, privacy blur,
/// receipt privacy) reaches the whole UI at once (no second store over the same keys).
@MainActor @Observable
public final class PreferencesStore {
    private let port: any PreferencesPort
    public private(set) var snapshot: PreferencesSnapshot

    public init(port: any PreferencesPort) {
        self.port = port
        self.snapshot = port.load()
    }

    public var privateReceipts: Bool {
        get { snapshot.privateReceipts }
        set { update { $0.privateReceipts = newValue } }
    }

    public var sendTypingNotices: Bool {
        get { snapshot.sendTypingNotices }
        set { update { $0.sendTypingNotices = newValue } }
    }

    public var privacyBlur: Bool {
        get { snapshot.privacyBlur }
        set { update { $0.privacyBlur = newValue } }
    }

    public var appearance: AppAppearance {
        get { snapshot.appearance }
        set { update { $0.appearance = newValue } }
    }

    public var bubbleTheme: String {
        get { snapshot.bubbleTheme }
        set { update { $0.bubbleTheme = newValue } }
    }

    public var lastSeenWhatsNewVersion: String? {
        get { snapshot.lastSeenWhatsNewVersion }
        set { update { $0.lastSeenWhatsNewVersion = newValue } }
    }

    public var chatsInSystemSearch: Bool {
        get { snapshot.chatsInSystemSearch }
        set { update { $0.chatsInSystemSearch = newValue } }
    }

    public var todosInWidgets: Bool {
        get { snapshot.todosInWidgets }
        set { update { $0.todosInWidgets = newValue } }
    }

    public var followFocusFilter: Bool {
        get { snapshot.followFocusFilter }
        set { update { $0.followFocusFilter = newValue } }
    }

    public var showsCollections: Bool {
        get { snapshot.showsCollections }
        set { update { $0.showsCollections = newValue } }
    }

    public var lastOpenedServicesAt: Date? {
        get { snapshot.lastOpenedServicesAt }
        set { update { $0.lastOpenedServicesAt = newValue } }
    }

    public var remindsOfDueTodos: Bool {
        get { snapshot.remindsOfDueTodos }
        set { update { $0.remindsOfDueTodos = newValue } }
    }

    public var transcribesVoiceMessages: Bool {
        get { snapshot.transcribesVoiceMessages }
        set { update { $0.transcribesVoiceMessages = newValue } }
    }

    public var searchHistoryPaused: Bool {
        get { snapshot.searchHistoryPaused }
        set { update { $0.searchHistoryPaused = newValue } }
    }

    public var searchHistoryOnMobileData: Bool {
        get { snapshot.searchHistoryOnMobileData }
        set { update { $0.searchHistoryOnMobileData = newValue } }
    }

    public var mediaCacheRetention: MediaCacheRetention {
        get { snapshot.mediaCacheRetention }
        set { update { $0.mediaCacheRetention = newValue } }
    }

    public var linkPreviews: Bool {
        get { snapshot.linkPreviews }
        set { update { $0.linkPreviews = newValue } }
    }

    public var linkPreviewsInEncryptedChats: Bool {
        get { snapshot.linkPreviewsInEncryptedChats }
        set { update { $0.linkPreviewsInEncryptedChats = newValue } }
    }

    public var linkPreviewSettings: LinkPreviewSettings { snapshot.linkPreviewSettings }

    public var recentEmoji: [String] {
        get { snapshot.recentEmoji }
        set { update { $0.recentEmoji = newValue } }
    }

    public var appLockEnabled: Bool {
        get { snapshot.appLockEnabled }
        set { update { $0.appLockEnabled = newValue } }
    }

    public var appLockDelay: AppLockDelay {
        get { snapshot.appLockDelay }
        set { update { $0.appLockDelay = newValue } }
    }

    public var effectSound: Bool {
        get { snapshot.effectSound }
        set { update { $0.effectSound = newValue } }
    }

    public var effectHaptics: Bool {
        get { snapshot.effectHaptics }
        set { update { $0.effectHaptics = newValue } }
    }

    public var effectReduceMotion: Bool {
        get { snapshot.effectReduceMotion }
        set { update { $0.effectReduceMotion = newValue } }
    }

    public var effectVolume: Double {
        get { snapshot.effectVolume }
        set { update { $0.effectVolume = min(max(newValue, 0), 1) } }
    }

    public var effectHapticIntensity: Double {
        get { snapshot.effectHapticIntensity }
        set { update { $0.effectHapticIntensity = min(max(newValue, 0), 1) } }
    }

    public var effectVisualLevel: EffectVisualLevel {
        get { snapshot.effectVisualLevel }
        set { update { $0.effectVisualLevel = newValue } }
    }

    public var effectEfficientQuality: Bool {
        get { snapshot.effectEfficientQuality }
        set { update { $0.effectEfficientQuality = newValue } }
    }

    public var favoriteEffects: [String] {
        get { snapshot.favoriteEffects }
        set { update { $0.favoriteEffects = newValue } }
    }

    public var recentEffects: [String] {
        get { snapshot.recentEffects }
        set { update { $0.recentEffects = newValue } }
    }

    public func setFavoriteEffect(_ effect: String, _ favorite: Bool) {
        var next = favoriteEffects.filter { $0 != effect }
        if favorite { next.append(effect) }
        favoriteEffects = next
    }

    /// Moves `effect` to the front of the effect recents, keeping at most `PreferencesSnapshot.recentEffectLimit`.
    public func recordRecentEffect(_ effect: String) {
        var next = recentEffects.filter { $0 != effect }
        next.insert(effect, at: 0)
        recentEffects = Array(next.prefix(PreferencesSnapshot.recentEffectLimit))
    }

    /// Moves `emoji` to the front of the recents (added if new), keeping at most `PreferencesSnapshot.recentEmojiLimit`.
    public func recordRecentEmoji(_ emoji: String) {
        recentEmoji = Self.recents(recentEmoji, adding: emoji)
    }

    /// `list` with `emoji` (trimmed) first and no duplicate, cut to the limit; `list` unchanged for a blank `emoji`.
    nonisolated public static func recents(_ list: [String], adding emoji: String) -> [String] {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return list }
        var next = list.filter { $0 != trimmed }
        next.insert(trimmed, at: 0)
        return Array(next.prefix(PreferencesSnapshot.recentEmojiLimit))
    }

    private func update(_ mutate: (inout PreferencesSnapshot) -> Void) {
        var next = snapshot
        mutate(&next)
        guard next != snapshot else { return }
        snapshot = next
        port.save(next)
    }
}
