import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import HaloPlatform
import UserNotifications
import WidgetKit

/// Notification service extension.
/// Thin wiring over `HaloApplication.NotificationProcessor`: fetches the event through the SDK, records it in
/// `halo.sqlite` (`notification_record`), and evaluates any badge fallback via `ReadStatePolicy`.
/// Never sets `aps.badge` from a payload and never creates attention from a payload.
///
/// `@unchecked Sendable` justification: subclasses non-Sendable Objective-C
/// `UNNotificationServiceExtension`. `handler`, `original` and `signpost` are assigned once in `didReceive` before the
/// async task starts, and `delivered` / completion delivery are serialized by `lock` (`NSLock`).
final class NotificationService: UNNotificationServiceExtension, @unchecked Sendable {
    private struct SessionKey: Hashable, Sendable {
        let userID: UserID
        let deviceID: DeviceID
    }

    private struct CachedRuntime: Sendable {
        let session: MatrixSessionPort
        let database: HaloDatabase
        let records: NotificationRecordStore
    }

    /// Reuses one restored SDK `Client` + GRDB handle across pushes in the same extension process,
    /// coalescing concurrent pushes so two clients never race on the same store.
    private static let runtimeCache = SingleFlightCache<SessionKey, CachedRuntime>()

    private var handler: ((UNNotificationContent) -> Void)?
    private var original: UNNotificationContent?
    private var signpost: HaloSignpost.Running?
    private let lock = NSLock()
    private var delivered = false

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        signpost = HaloSignpost.begin(.notificationService)
        handler = contentHandler
        original = request.content
        let info = request.content.userInfo
        guard let roomRaw = info["room_id"] as? String, let eventRaw = info["event_id"] as? String,
              let room = try? RoomID(roomRaw), let event = try? EventID(eventRaw) else {
            deliver(silentSuppressedContent(), outcome: "no-event", metrics: NSEMetrics())  // PUSH_NO_EVENT
            return
        }
        // UserNotifications types aren't Sendable; the request is only read by `run`, which delivers exactly once.
        nonisolated(unsafe) let request = request
        let tag = info[PushPayloadKey.account] as? String  // the account the pusher was registered for
        Task { await self.run(room: room, event: event, tag: tag, request: request) }
    }

    /// iOS is about to kill the extension: deliver the generic content (no message text, no badge) now.
    override func serviceExtensionTimeWillExpire() {
        if let original { deliver(genericWithoutBadge(original), outcome: "timeout", metrics: NSEMetrics()) }
    }

    private func run(room: RoomID, event: EventID, tag: String?, request: UNNotificationRequest) async {
        var metrics = NSEMetrics()
        let content = genericWithoutBadge(request.content)
        let suite = "group.\(HaloShared.namespace())"
        do {
            let appLock = AppLockSharedFlag(suiteName: suite)
            let keychain = HaloShared.keychain()
            let sessionKeychain = SessionKeychain(keychain: keychain)
            let registry = AccountRegistryStore(suiteName: suite).load()
            guard let account = ExtensionAccount.resolve(tag: tag, registry: registry, keychain: sessionKeychain) else {
                return deliver(content, outcome: "no-session", metrics: metrics)
            }
            let stored = account.session
            // Each account's counts and foreground flag are its own; the icon adds up every account's.
            let attention = AttentionCache(suiteName: suite, account: AccountHash.of(stored.userID))
            // Only a notification for an account not shown in the app names it, and never while App Lock is on.
            let accountName = registry.profiles.count > 1 && registry.activeID != stored.userID
                ? account.profile?.displayName ?? stored.userID.rawValue : nil
            if !appLock.isEnabled, let accountName { content.subtitle = accountName }
            metrics.step("keychain")
            let key = SessionKey(userID: stored.userID, deviceID: stored.deviceID)
            let runtime = try await Self.runtimeCache.value(for: key) {
                let directory = ExtensionAccount.databaseDirectory(for: account.profile)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let database = try HaloDatabase(path: directory.appendingPathComponent("halo.sqlite").path)
                let signal = DarwinSignal()
                let records = NotificationRecordStore(database: database, account: stored.userID, onChange: { signal.post() })
                let session = MatrixSessionPort(
                    baseDirectory: HaloShared.storeDirectory(),
                    holderName: "nse",
                    sendsMessages: false,
                    lightweightRuntime: true,
                    enablesSlidingSync: true,
                    readStoredSession: { user in sessionKeychain.read(user) },
                    persistRefreshedSession: { refreshed in sessionKeychain.persistRefreshed(refreshed) })
                try await session.restore(stored)
                return CachedRuntime(session: session, database: database, records: records)
            }
            metrics.step("restore")
            let processor = NotificationProcessor(
                fetcher: MatrixNotificationPort(session: runtime.session),
                records: runtime.records,
                attention: { attention.baseline() },
                storeDisplayed: { attention.storeDisplayed($0) },
                isAppForeground: { attention.isForeground() })
            let decision = await processor.process(room: room, event: event)
            metrics.step("fetch")
            switch decision {
            case .deliver(let title, let body, _, let badge, let outcome, let attentionCounts, let message):
                content.userInfo[PushPayloadKey.account] = AccountHash.of(stored.userID)  // a tap opens this account
                // This account's count was just stored; the icon shows every account's.
                content.badge = badge.map { _ in NSNumber(value: AttentionCache(suiteName: suite).combinedTotal()) }
                if attentionCounts != nil { WidgetCenter.shared.reloadAllTimelines() }
                let avatars = NotificationAvatarStore(
                    root: NotificationAvatarStore.defaultRoot(), account: AccountHash.of(stored.userID), isLocked: { appLock.isEnabled })
                let builder = MessageNotificationContent(
                    account: stored.userID, accountName: accountName, room: room, photo: { avatars.photo(for: $0) })
                // Read last: App Lock may have been turned on while the message was fetched.
                let locked = appLock.isEnabled ? MessageNotificationContent.Plain(title: String(localized: "Halo"), body: String(localized: "New message")) : nil
                let final = builder.content(from: content, plain: .init(title: title, body: body), message: message, locked: locked)
                metrics.step("content")
                deliver(final, outcome: outcome, metrics: metrics)
            case .suppressed(let outcome):
                // Empty, silent, passive content: suppresses delivery completely once Apple's
                // com.apple.developer.usernotifications.filtering entitlement is granted.
                deliver(silentSuppressedContent(), outcome: outcome, metrics: metrics)
            case .fallback(let outcome):
                deliver(content, outcome: outcome, metrics: metrics)
            }
        } catch {
            deliver(content, outcome: "error", metrics: metrics)
        }
    }

    private func genericWithoutBadge(_ base: UNNotificationContent) -> UNMutableNotificationContent {
        let copy = (base.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        copy.badge = nil  // the badge is never taken from a push payload
        return copy
    }

    private func silentSuppressedContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = ""
        content.subtitle = ""
        content.body = ""
        content.sound = nil
        content.badge = nil
        content.interruptionLevel = .passive
        content.relevanceScore = 0
        return content
    }

    private func deliver(_ content: UNNotificationContent, outcome: String, metrics: NSEMetrics) {
        lock.lock()
        let already = delivered
        delivered = true
        lock.unlock()
        guard !already else { return }
        signpost?.end()
        metrics.write(outcome: outcome, appGroup: "group.\(HaloShared.namespace())")
        handler?(content)
    }
}
