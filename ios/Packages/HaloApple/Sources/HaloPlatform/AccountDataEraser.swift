import Foundation
import HaloDomain
import HaloFoundation

/// Where the app keeps one account's data on disk outside the Keychain.
public struct AccountDataLocations: Sendable {
    /// The SDK's stores and `halo/halo.sqlite` (records, drafts, read intents, audit).
    public let stores: URL
    /// Items the share extension staged for the app.
    public let shareInbox: URL
    /// The message search index and its holding file.
    public let search: URL
    /// The chats offered to Siri, Shortcuts, Spotlight and the widgets.
    public let chatShortcuts: URL
    /// What the Today widget shows; optional for test fixtures that construct custom locations.
    public let todayWidget: URL?
    /// The senders' photos for the notification extension, a folder per account; optional for test fixtures that construct custom locations.
    public let notificationAvatars: URL?
    /// Derived receipt event-time cache; optional for test fixtures that construct custom locations.
    public let eventTimeCache: URL?

    public init(stores: URL, shareInbox: URL, search: URL, chatShortcuts: URL, todayWidget: URL? = nil, notificationAvatars: URL? = nil, eventTimeCache: URL? = nil) {
        self.stores = stores
        self.shareInbox = shareInbox
        self.search = search
        self.chatShortcuts = chatShortcuts
        self.todayWidget = todayWidget
        self.notificationAvatars = notificationAvatars
        self.eventTimeCache = eventTimeCache
    }

    public static func standard(bundle: Bundle = .main) -> AccountDataLocations {
        AccountDataLocations(
            stores: HaloShared.storeDirectory(bundle: bundle),
            shareInbox: HaloShared.shareInboxDirectory(bundle: bundle),
            search: HaloShared.searchDirectory(),
            chatShortcuts: SystemChatShortcutStore.defaultFile(bundle: bundle),
            todayWidget: TodayWidgetStore.defaultDirectory(bundle: bundle),
            notificationAvatars: NotificationAvatarStore.defaultRoot(bundle: bundle),
            eventTimeCache: HaloShared.eventTimeCacheFile())
    }

    var all: [URL] { [stores, shareInbox, search, chatShortcuts] + [todayWidget, notificationAvatars, eventTimeCache].compactMap(\.self) }
}

/// An account that stays on the device while another is erased (ADR-0031): its user ID and its SDK store folder.
public struct KeptAccount: Sendable, Equatable {
    public let userID: UserID
    public let storeID: String

    public init(userID: UserID, storeID: String) {
        self.userID = userID
        self.storeID = storeID
    }
}

/// Removes what an account left on the device, and keeps it out of backups.
public enum AccountDataEraser {
    /// The places that still hold something.
    public static func leftovers(in locations: AccountDataLocations) -> [URL] {
        locations.all.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Deletes every per-account folder and file, the account's database key and its KLIPY shelf, and the chats offered to
    /// the system. Used on sign-out, and at launch when no session is stored but files are (a device restored from a backup,
    /// an app killed while signing out): the session's Keychain items never leave the device, so such files can't be opened.
    ///
    /// With other accounts still on the device (`keeping` not empty, ADR-0031) only what is `account`'s goes: SDK store folders
    /// that no kept account uses, `account`'s own folders under the stores and the search index, the shortcuts and the derived
    /// event-time cache (both rebuilt for the account that stays). The shared `halo.sqlite` and staged shares stay; the caller
    /// deletes `account`'s rows (`HaloDatabase.deleteAccount`). A kept account is never touched, also when its session item
    /// can't be read right now: the caller lists every account it knows, readable or not.
    ///
    /// Returns once the files and keys are gone, without waiting for Spotlight: its answer was measured at up to half a
    /// minute on a busy machine, and an account signed in meanwhile had no database until then. The returned task ends with it.
    @discardableResult
    public static func erase(
        _ locations: AccountDataLocations, account: UserID?, keeping: [KeptAccount] = [], keychain: any KeychainPort,
        shortcuts: (any ChatShortcutPort)? = nil, defaults: UserDefaults = .standard
    ) async -> Task<Void, Never>? {
        if keeping.isEmpty {
            for url in locations.all { try? FileManager.default.removeItem(at: url) }
        } else {
            for url in accountFiles(locations, keeping: keeping) { try? FileManager.default.removeItem(at: url) }
        }
        let systemIndex = shortcuts?.startClearing()
        if let account, !keeping.contains(where: { $0.userID == account }) {
            try? await keychain.delete(.haloDatabaseKey(account))  // best-effort: a key that is already gone is the goal; the rest of the erase must still run
            KlipyShelfStore(account: account, defaults: defaults).erase()
        }
        return systemIndex
    }

    /// What `erase` removes while other accounts stay: never a kept account's store, folders or search index.
    static func accountFiles(_ locations: AccountDataLocations, keeping: [KeptAccount]) -> [URL] {
        let fm = FileManager.default
        let keptStores = Set(keeping.map(\.storeID))
        let keptHashes = Set(keeping.map { AccountHash.of($0.userID) })
        var urls: [URL] = []
        let stores = (try? fm.contentsOfDirectory(at: locations.stores, includingPropertiesForKeys: nil)) ?? []
        for url in stores where url.lastPathComponent != haloFolder && !keptStores.contains(url.lastPathComponent) {
            urls.append(url)
        }
        // Per-account folders (databases under `halo/`, search indexes) of anyone not kept: `account`'s and orphans.
        let haloAccounts = (try? fm.contentsOfDirectory(
            at: locations.stores.appendingPathComponent(haloFolder, isDirectory: true), includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        for url in haloAccounts where url.hasDirectoryPath && !keptHashes.contains(url.lastPathComponent) { urls.append(url) }
        let searchAccounts = (try? fm.contentsOfDirectory(at: locations.search, includingPropertiesForKeys: nil)) ?? []
        for url in searchAccounts where !keptHashes.contains(url.lastPathComponent) { urls.append(url) }
        let avatarAccounts = locations.notificationAvatars.flatMap { try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        for url in avatarAccounts where !keptHashes.contains(url.lastPathComponent) { urls.append(url) }
        urls.append(locations.chatShortcuts)
        // The widget shows one account. A kept one's copy stays: nothing would write it again until something changes.
        if let widget = locations.todayWidget, !keptHashes.contains(TodayWidgetStore(directory: widget).record()?.account ?? "") { urls.append(widget) }
        if let cache = locations.eventTimeCache { urls.append(cache) }
        return urls
    }

    /// Halo's own folder inside the stores folder (`halo.sqlite`, per-account databases); never an SDK store.
    static let haloFolder = "halo"

    /// Keeps the stores and everything staged for the app out of iCloud and device backups. Call at launch: the folders are
    /// created by other code, so a folder that doesn't exist yet is skipped and flagged the next time.
    public static func excludeFromBackup(_ locations: AccountDataLocations) {
        for var url in locations.all where FileManager.default.fileExists(atPath: url.path) {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
    }

    /// Creates the folders that hold stores, flagged as excluded, so nothing is written to them before the flag is set.
    public static func prepareStoreFolders(_ locations: AccountDataLocations) {
        for url in [locations.stores, locations.shareInbox] {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        excludeFromBackup(locations)
    }
}
