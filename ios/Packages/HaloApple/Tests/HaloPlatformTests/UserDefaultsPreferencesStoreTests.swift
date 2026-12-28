import Foundation
import HaloDomain
import HaloPlatform
import Testing

@Suite("UserDefaultsPreferencesStore (TD-02)")
struct UserDefaultsPreferencesStoreTests {
    @Test("Round-trips all preference fields using the established halo.* UserDefaults keys")
    func roundTripsAllFields() throws {
        let suiteName = "one.mbm.halo.tests.prefs.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        let initial = store.load()
        #expect(initial == PreferencesSnapshot())

        let openedAt = Date(timeIntervalSince1970: 1_798_000_000)
        let updated = PreferencesSnapshot(
            privateReceipts: true,
            sendTypingNotices: false,
            privacyBlur: false,
            appearance: .dark,
            bubbleTheme: "ocean",
            chatsInSystemSearch: true,
            todosInWidgets: true,
            followFocusFilter: true,
            showsCollections: false,
            lastOpenedServicesAt: openedAt,
            remindsOfDueTodos: false,
            transcribesVoiceMessages: false,
            mediaCacheRetention: MediaCacheRetention(maxSize: .mb500, expiry: .days7),
            recentEmoji: ["🚀", "🎉"],
            linkPreviews: true,
            linkPreviewsInEncryptedChats: true,
            appLockEnabled: true,
            appLockDelay: .fifteenMinutes,
            effectSound: false,
            effectHaptics: false,
            favoriteEffects: ["snow", "hug"],
            recentEffects: ["fireworks"]
        )
        store.save(updated)
        #expect(store.load() == updated)
        #expect(defaults.bool(forKey: UserDefaultsPreferencesStore.linkPreviewsKey))
        #expect(defaults.bool(forKey: UserDefaultsPreferencesStore.linkPreviewsInEncryptedChatsKey))
        #expect(defaults.string(forKey: UserDefaultsPreferencesStore.appearanceKey) == "dark")
        #expect(defaults.string(forKey: UserDefaultsPreferencesStore.mediaCacheMaxSizeKey) == "mb500")
        #expect(defaults.string(forKey: UserDefaultsPreferencesStore.mediaCacheExpiryKey) == "days7")
        #expect(defaults.object(forKey: UserDefaultsPreferencesStore.effectSoundKey) as? Bool == false)
        #expect(defaults.stringArray(forKey: UserDefaultsPreferencesStore.favoriteEffectsKey) == ["snow", "hug"])
        #expect(defaults.object(forKey: UserDefaultsPreferencesStore.lastOpenedServicesAtKey) as? Date == openedAt)
    }

    @Test("defaults for a new install, and values the Settings screen stored under the same keys read back (F-05: one store)")
    func defaultsAndStoredValues() throws {
        let suiteName = "one.mbm.halo.tests.prefs.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsPreferencesStore(defaults: defaults)

        // New install: receipts public (AC-SET-2), typing notices on (SETTINGS §3), app-switcher blur on (D61),
        // appearance follows the system, Siri/Spotlight off (D88), Focus filters off (D104), media cache 1 GB / 30 days (D55).
        let fresh = store.load()
        #expect(!fresh.privateReceipts && fresh.sendTypingNotices && fresh.privacyBlur)
        #expect(!fresh.appLockEnabled && fresh.appLockDelay == .oneMinute, "App Lock is off by default, with a one-minute delay (D147)")
        #expect(fresh.appearance == .system)
        #expect(!fresh.chatsInSystemSearch && !fresh.todosInWidgets && !fresh.followFocusFilter && fresh.showsCollections && fresh.lastOpenedServicesAt == nil && fresh.remindsOfDueTodos && fresh.transcribesVoiceMessages)
        #expect(fresh.mediaCacheRetention == .defaultPolicy)
        // Link previews: both switches off, so no link ever leaves the app until the person opts in (D148).
        #expect(!fresh.linkPreviews && !fresh.linkPreviewsInEncryptedChats)
        #expect(!fresh.linkPreviewSettings.allows(roomIsEncrypted: false))

        // Values written by earlier builds under the `halo.*` keys stay readable; unknown enum values fall back to defaults.
        defaults.set(true, forKey: "halo.privateReadReceipts")
        defaults.set(false, forKey: "halo.sendTypingNotices")
        defaults.set("sepia", forKey: "halo.appearance")
        defaults.set("10tb", forKey: UserDefaultsPreferencesStore.mediaCacheMaxSizeKey)
        defaults.set("forever", forKey: UserDefaultsPreferencesStore.mediaCacheExpiryKey)
        defaults.set(["👍", "❤️"], forKey: "halo.emoji.recents")
        let stored = store.load()
        #expect(stored.recentEmoji == ["👍", "❤️"])
        #expect(stored.privateReceipts && !stored.sendTypingNotices)
        #expect(stored.appearance == .system)
        #expect(stored.mediaCacheRetention == .defaultPolicy)
    }

    @Test("the bot lists earlier builds stored are removed, other keys stay")
    func removesBotLists() throws {
        let suiteName = "one.mbm.halo.tests.prefs.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["@bot:x.org"], forKey: "halo.botSenders")
        defaults.set(["@bot:x.org"], forKey: "botSenders.v1.abc")
        defaults.set(true, forKey: "halo.privateReadReceipts")

        _ = UserDefaultsPreferencesStore(defaults: defaults)

        #expect(defaults.object(forKey: "halo.botSenders") == nil)
        #expect(defaults.object(forKey: "botSenders.v1.abc") == nil)
        #expect(defaults.bool(forKey: "halo.privateReadReceipts"))
    }
}
