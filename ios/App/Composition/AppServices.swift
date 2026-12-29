import AppIntents
import FeatureProfile
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloPlatform
import UIKit

/// What the whole process shares, whichever account is active (see `docs/ARCHITECTURE_RATIONALE.md`, ADR-0031): preferences, App Lock, logging, MetricKit, the
/// Keychain, the account registry, the badge's attention cache, and the hooks Siri, Shortcuts and Focus call. Built once at
/// launch; each account's `AppRoot` reads it.
@MainActor
final class AppServices {
    let suite: String
    let preferencesPort: any PreferencesPort
    let preferences: PreferencesStore
    /// The person's own Halo Emoji, device-wide like their effect favourites.
    let customEffects: CustomEffectStore
    /// App Lock: one lock for every account.
    let appLock: AppLockCoordinator
    /// What the extensions read of it.
    let appLockFlag: AppLockSharedFlag
    /// Turns voice messages into words, on this device.
    let speech: any SpeechTranscriptionPort
    /// Translates messages, on this device.
    let translation: any MessageTranslationPort
    /// Chats offered to Siri, Shortcuts and Spotlight while the person allows it.
    let chatShortcuts: ChatShortcutPublisher
    /// The one store behind `chatShortcuts`; a sign-out clears it here too, in the same queue.
    let chatShortcutStore: SystemChatShortcutStore
    /// What the Today widget shows.
    let todayWidget = TodayWidgetPublisher(port: TodayWidgetStore(directory: TodayWidgetStore.defaultDirectory()))
    /// An outside request (Siri, Shortcuts, Spotlight, a widget) to open a chat or the Today page; the root view consumes it.
    let openChat = OpenChatRequest()
    /// The chats the active Focus allows.
    let focus = FocusFilterState()
    /// Siri's "send a message", pointed at the active account's session.
    let siriSend = SiriSendCoordinatorBox()
    let log: HaloLog
    let ringLog: RingLogSink
    /// Apple's own crash, hang and performance reports, on this device only; exported with the diagnostics.
    let metricPayloads = MetricPayloadStore(directory: MetricPayloadStore.standardDirectory())
    private let metricKit: MetricKitRecorder
    let webAuth = WebAuthSessionPresenter()
    /// Shared with the extensions: the Keychain access group.
    let keychain: KeychainStore
    let attentionCache: AttentionCache
    /// Every account's local reminders: iOS counts pending notifications per app, so one place schedules them.
    let reminderScheduler: ReminderScheduler
    /// The accounts on this device and the active one, in the App Group for the extensions.
    let accountRegistry: any AccountRegistryPort

    init() {
        let suite = "group.\(HaloShared.namespace())"
        self.suite = suite
        let chatShortcutStore = SystemChatShortcutStore(file: SystemChatShortcutStore.defaultFile())
        self.chatShortcutStore = chatShortcutStore
        chatShortcuts = ChatShortcutPublisher(port: chatShortcutStore)
        let appLockFlag = AppLockSharedFlag(suiteName: suite, notificationAvatars: NotificationAvatarStore.defaultRoot())
        self.appLockFlag = appLockFlag
        reminderScheduler = ReminderScheduler(hidesContent: { appLockFlag.isEnabled })
        #if DEBUG
        ScriptedAuthenticationPort.resetIfRequested(sharedFlag: appLockFlag)  // before anything reads the preferences
        #endif
        let preferencesPort = UserDefaultsPreferencesStore()
        self.preferencesPort = preferencesPort
        let preferences = PreferencesStore(port: preferencesPort)
        self.preferences = preferences
        customEffects = CustomEffectStore(port: FileCustomEffectStore())
        let authentication: any AuthenticationPort
        #if DEBUG
        authentication = ScriptedAuthenticationPort() ?? LocalAuthenticationPort()  // UI tests script the device's check
        speech = ScriptedSpeechTranscription() ?? SystemSpeechTranscription()
        translation = ScriptedMessageTranslation() ?? SystemMessageTranslation()
        #else
        authentication = LocalAuthenticationPort()
        speech = SystemSpeechTranscription()
        translation = SystemMessageTranslation()
        #endif
        appLock = AppLockCoordinator(
            preferences: preferences, authentication: authentication, clock: SystemAppLockClock(),
            state: UserDefaultsAppLockStateStore(), sharedFlag: appLockFlag)

        let namespace = Bundle.main.bundleIdentifier ?? "one.mbm.halo"
        let ringLog = RingLogSink(capacity: 500, forwarding: OSLogSink(subsystem: namespace))
        self.ringLog = ringLog
        metricKit = MetricKitRecorder(store: metricPayloads)
        metricKit.start()
        log = HaloLog(category: .session, sink: ringLog, minimum: AppRoot.minimumLogLevel, salt: AppRoot.installSalt())

        keychain = HaloShared.keychain()
        AccountDataEraser.prepareStoreFolders(.standard())  // stores stay out of backups from the first byte
        attentionCache = AttentionCache(suiteName: suite)
        UserDefaults(suiteName: suite)?.removeObject(forKey: "notificationRecords.v1")  // legacy storage
        accountRegistry = AccountRegistryStore(suiteName: suite)

        AppDependencyManager.shared.add(dependency: OpenChatRequestBox(self.openChat))
        AppDependencyManager.shared.add(dependency: FocusFilterStateBox(self.focus))
        AppDependencyManager.shared.add(dependency: self.siriSend)
        #if DEBUG
        AppRoot.exportNSEMetrics(namespace: namespace)
        #endif
        log.info("app launched")
    }
}

/// The process: its shared services and the accounts' scopes. The active scope is on screen; up to
/// `WarmAccounts.limit` signed-in accounts keep their client open so switching back is instant; another one is closed (its
/// files and session stay) and restored when chosen. "Add account" signs in in a scope of its own, shown as a sheet.
@MainActor
@Observable
final class AppShell {
    @ObservationIgnored let services: AppServices
    /// The account on screen.
    private(set) var active: AppRoot
    /// The scope of an "Add account" sign-in in progress; `nil` otherwise.
    private(set) var adding: AppRoot?
    /// The accounts on the device, for the switcher; refreshed on every change.
    private(set) var registry: AccountRegistry
    @ObservationIgnored private var scopes: [AccountID: AppRoot] = [:]
    @ObservationIgnored private var warm = WarmAccounts()
    /// The device's APNs token, handed to every account's pusher (each registers its own).
    @ObservationIgnored private var deviceToken: Data?

    init() {
        let services = AppServices()
        self.services = services
        let registry = services.accountRegistry.load()
        self.registry = registry
        let root = AppRoot(services: services, account: registry.activeID)
        active = root
        root.shell = self
        if let id = registry.activeID {
            scopes[id] = root
            _ = warm.use(id)
        }
        Task { [weak self] in await self?.refreshParkedAccounts() }
    }

    /// Changes whenever another scope comes on screen: the root view is rebuilt for it.
    var activeIdentity: ObjectIdentifier { ObjectIdentifier(active) }

    // MARK: Switching

    /// Shows `account`: its warm scope at once, or one restored from its stored session.
    func switchTo(_ account: AccountID) async {
        guard scopes[account] !== active, registry.profile(account) != nil else { return }
        let target = scopes[account] ?? makeScope(account)
        await activate(target, account: account)
    }

    private func makeScope(_ account: AccountID) -> AppRoot {
        let root = AppRoot(services: services, account: account)
        root.shell = self
        scopes[account] = root
        if let deviceToken { Task { await root.push?.deviceTokenReceived(deviceToken) } }
        return root
    }

    private func activate(_ root: AppRoot, account: AccountID) async {
        let previous = active
        if previous !== root { await previous.park() }
        active = root
        await root.becomeActive()
        var registry = services.accountRegistry.load()
        registry.activate(account, at: Date())
        services.accountRegistry.save(registry)
        self.registry = registry
        services.siriSend.coordinator = SiriSendCoordinator(session: root.sessionCoordinator, timelines: root.timelinePort)
        for closed in warm.use(account) where scopes[closed] !== root {
            await scopes[closed]?.close()
            scopes[closed] = nil
        }
    }

    // MARK: Adding

    /// Opens the "Add account" sign-in in a scope of its own; the current account stays as it is.
    func beginAddAccount() {
        refreshRegistry()
        guard adding == nil else { return }
        let root = AppRoot(services: services, account: nil, addingAccount: true)
        root.shell = self
        adding = root
        if let deviceToken { Task { await root.push?.deviceTokenReceived(deviceToken) } }
        Task { await root.begin() }
    }

    /// Closes the "Add account" sign-in; nothing of any account changes.
    func cancelAddAccount() async {
        // Only while it is still signing in: once its account is ready it is coming on screen (the sheet's dismissal calls this too).
        guard let root = adding, root.isAddingAccount, root !== active else { return }
        adding = nil
        await root.close()
    }

    // MARK: Removing

    /// Signs `account` out on its server and erases it from this device; the other accounts stay. An account that
    /// isn't open is restored first, since signing out needs its session.
    func remove(_ account: AccountID) async {
        guard registry.profile(account) != nil else { return }
        let root: AppRoot
        if let existing = scopes[account] {
            root = existing
        } else {
            root = makeScope(account)
            await root.begin()
        }
        let ready = await root.sessionIsReady(attempts: 80)  // a restore from disk can take longer than a background launch's wait
        // Its scheduled messages are cancelled first, which needs them read.
        for _ in 0..<20 where ready && !root.scheduledSend.isAttached {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        }
        if ready { await root.auth.signOut() }
        // The scope erases the account when its session reports signed out; the switcher reads the registry after that.
        for _ in 0..<150 where registry.profile(account) != nil {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            refreshRegistry()
        }
        guard registry.profile(account) != nil else { return }
        // Its session couldn't be restored or the sign-out didn't reach the scope: the person asked for the account to go, so
        // what it left on this device goes anyway (its server session ends when the server expires it, as after a lost phone).
        services.log.error("Account removal fell back to erasing locally")
        await root.eraseLocally(account)
        refreshRegistry()
    }

    // MARK: Notifications and background work

    /// A notification tap for another account: the room it opens once that account is on screen.
    @ObservationIgnored private var pendingOpen: NotificationTarget?

    /// The scope of the account a push or notification names by its `halo_account` tag: the active one when it
    /// names none (a pusher registered before multi-account support) or one no longer on this device.
    func scope(forTag tag: String?) -> AppRoot {
        refreshRegistry()
        guard let account = account(forTag: tag), account != registry.activeID else { return active }
        return scopes[account] ?? makeScope(account)
    }

    private func account(forTag tag: String?) -> AccountID? {
        guard let tag else { return nil }
        return registry.profiles.first { AccountHash.of($0.id) == tag }?.id
    }

    /// Lets go of a scope opened only for a push or a notification action, when its account isn't one kept open.
    func releaseIfCold(_ root: AppRoot) async {
        guard root !== active, root !== adding else { return }
        guard let entry = scopes.first(where: { $0.value === root }), !warm.contains(entry.key) else { return }
        scopes[entry.key] = nil
        await root.close()
    }

    /// A notification was tapped: its room opens in its account, which comes on screen first when it isn't.
    func openNotification(_ target: NotificationTarget, tag: String?) async {
        refreshRegistry()
        guard let account = account(forTag: tag), account != registry.activeID else {
            PushDelegate.onNotificationTap?(target)
            return
        }
        pendingOpen = target
        await switchTo(account)
    }

    /// The room a tap for this account asked for, once; the root view opens it when it appears.
    func takePendingOpen() -> NotificationTarget? {
        defer { pendingOpen = nil }
        return pendingOpen
    }

    /// Reply or Mark as read from a notification, in the account it came from.
    func perform(_ action: NotificationAction, tag: String?) async {
        let root = scope(forTag: tag)
        await root.perform(action)
        await releaseIfCold(root)
    }

    /// A silent push or a push the app is woken for: the account it is for catches up.
    func refreshForPush(tag: String?) async -> Bool {
        let root = scope(forTag: tag)
        let refreshed = await root.refreshInBackground()
        await releaseIfCold(root)
        return refreshed
    }

    /// iOS's app refresh: every open account catches up, the one on screen first.
    func refreshAllInBackground() async {
        for root in allScopes where root !== adding { _ = await root.refreshInBackground() }
    }

    /// Accounts kept open behind the active one catch up every `parkedRefresh` while Halo runs; their own pushes
    /// wake them in between.
    static let parkedRefresh: Duration = .seconds(5 * 60)

    private func refreshParkedAccounts() async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: Self.parkedRefresh) } catch { return }
            for root in scopes.values where root !== active { _ = await root.refreshInBackground() }
        }
    }

    // MARK: The switcher

    /// The switcher's rows: every account with its cached name and photo and its chats needing attention.
    /// Reads the observed `registry` without writing it, so a view that calls this in its body follows its changes.
    func switcherRows() -> [AccountSwitcherRow] {
        registry.profiles.map { profile in
            let cached = OwnProfileCache.load(user: profile.id.rawValue)
            return AccountSwitcherRow(
                id: profile.id, displayName: cached?.name ?? profile.displayName, homeserver: profile.homeserver ?? profile.id.serverName,
                avatar: cached?.avatar, unread: services.attentionCache.attentionCount(account: AccountHash.of(profile.id)),
                isActive: profile.id == registry.activeID, needsSignIn: profile.needsSignIn)
        }
    }

    // MARK: From the scopes

    /// A scope's session became ready: an added account comes on screen; a restored one takes its place.
    func scopeReady(_ root: AppRoot, user: UserID) async {
        refreshRegistry()
        if root === adding {
            root.isAddingAccount = false
            scopes[user] = root
            await activate(root, account: user)
            adding = nil  // the sheet closes once the added account is on screen, so nothing can act on the old one meanwhile
        } else {
            scopes[user] = root
            if root === active { await activate(root, account: user) }
        }
    }

    /// A scope's account was signed out (by the person or the server) and erased: another account comes on screen, or the
    /// sign-in screen when none is left.
    func scopeSignedOut(_ root: AppRoot, user: UserID) async {
        scopes[user] = nil
        warm.remove(user)
        refreshRegistry()
        guard root === active else {
            await root.close()
            return
        }
        guard let next = registry.activeID else { return }  // the last account: this scope shows sign-in, as before
        let target = scopes[next] ?? makeScope(next)
        await activate(target, account: next)
        await root.close()
    }

    /// The APNs token arrived or changed: every account registers its pusher with it.
    func deviceTokenReceived(_ token: Data) async {
        deviceToken = token
        for root in allScopes { await root.push?.deviceTokenReceived(token) }
    }

    /// Every scope there is, the active one and an "Add account" one included.
    var allScopes: [AppRoot] {
        var all: [AppRoot] = [active]
        for root in scopes.values where !all.contains(where: { $0 === root }) { all.append(root) }
        if let adding { all.append(adding) }
        return all
    }

    func refreshRegistry() { registry = services.accountRegistry.load() }
}
