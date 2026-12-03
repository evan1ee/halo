import AppIntents
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloPlatform
import UIKit

/// What the whole process shares, whichever account is active (ADR-0031): preferences, App Lock, logging, MetricKit, the
/// Keychain, the account registry, the badge's attention cache, and the hooks Siri, Shortcuts and Focus call. Built once at
/// launch; each account's `AppRoot` reads it.
@MainActor
final class AppServices {
    let suite: String
    let preferencesPort: any PreferencesPort
    let preferences: PreferencesStore
    /// App Lock (M20-15, D147): one lock for every account.
    let appLock: AppLockCoordinator
    /// Chats offered to Siri, Shortcuts and Spotlight while the person allows it (M16, D88).
    let chatShortcuts = ChatShortcutPublisher(port: SystemChatShortcutStore(file: SystemChatShortcutStore.defaultFile()))
    /// An outside request (Siri, Shortcuts, Spotlight) to open a chat; the root view consumes it.
    let openChat = OpenChatRequest()
    /// The chats the active Focus allows (M16, D90).
    let focus = FocusFilterState()
    /// Siri's "send a message", pointed at the active account's session.
    let siriSend = SiriSendCoordinatorBox()
    let log: HaloLog
    let ringLog: RingLogSink
    /// Apple's own crash, hang and performance reports, on this device only (D114); exported with the diagnostics.
    let metricPayloads = MetricPayloadStore(directory: MetricPayloadStore.standardDirectory())
    private let metricKit: MetricKitRecorder
    let webAuth = WebAuthSessionPresenter()
    /// Shared with the extensions: the Keychain access group.
    let keychain: KeychainStore
    let attentionCache: AttentionCache
    /// The accounts on this device and the active one (ADR-0031), in the App Group for the extensions.
    let accountRegistry: any AccountRegistryPort

    init() {
        let suite = "group.\(HaloShared.namespace())"
        self.suite = suite
        let appLockFlag = AppLockSharedFlag(suiteName: suite)
        #if DEBUG
        ScriptedAuthenticationPort.resetIfRequested(sharedFlag: appLockFlag)  // before anything reads the preferences
        #endif
        let preferencesPort = UserDefaultsPreferencesStore()
        self.preferencesPort = preferencesPort
        let preferences = PreferencesStore(port: preferencesPort)
        self.preferences = preferences
        let authentication: any AuthenticationPort
        #if DEBUG
        authentication = ScriptedAuthenticationPort() ?? LocalAuthenticationPort()  // UI tests script the device's check
        #else
        authentication = LocalAuthenticationPort()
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

/// The process: its shared services and the account scope on screen (ADR-0031). One scope for now; several, and switching
/// between them, arrive with `AccountManager` (M26-4).
@MainActor
final class AppShell {
    let services: AppServices
    private(set) var active: AppRoot

    init() {
        let services = AppServices()
        self.services = services
        active = AppRoot(services: services, account: services.accountRegistry.load().activeID)
    }
}
