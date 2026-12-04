import Foundation
import HaloDomain
import HaloFoundation
import UserNotifications
import WidgetKit

/// `BadgePort` over the system badge, plus a small cache of per-room unread badge counts in the App Group so the
/// notification extension can recompute the badge without evaluating every room (UNREAD_STATE §8: only a fallback
/// value; the app's recomputation always overwrites it, D9, D82).
public struct SystemBadge: BadgePort {
    private let suite: String
    private let account: @Sendable () -> String?

    /// The badge of one account (ADR-0031): its counts are stored under its own keys (`account` gives its `AccountHash`,
    /// nil before it signed in); the icon shows every account's.
    public init(suiteName: String, account: @escaping @Sendable () -> String?) {
        suite = suiteName
        self.account = account
    }

    /// This account's cache; before it signed in, the combined view, which is only read.
    private var attention: AttentionCache {
        account().map { AttentionCache(suiteName: suite, account: $0) } ?? AttentionCache(suiteName: suite)
    }

    public func lastAttention() async -> [RoomID: Int] { attention.roomCounts() }

    public func reset() async {
        guard let account = account() else { return }
        let attention = AttentionCache(suiteName: suite, account: account)
        attention.store(BadgeSnapshot(attentionCounts: [:], evaluatedAt: Date()))
        WidgetCenter.shared.reloadAllTimelines()
        try? await UNUserNotificationCenter.current().setBadgeCount(attention.combinedTotal())  // best-effort: system index or badge; a miss is repaired by the next update
    }

    public func update(_ snapshot: BadgeSnapshot) async {
        guard let account = account() else { return }
        let attention = AttentionCache(suiteName: suite, account: account)
        let changed = attention.roomCounts() != snapshot.attentionCounts || attention.updatedAt() == nil
        attention.store(snapshot)
        // The widgets show these counts (D89). Asked for when a widget shows something else, not on every write: iOS gives
        // widgets a daily reload budget, and one spent on an unchanged count is missing for the next message.
        if changed {
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            for kind in attention.staleWidgets() { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        }
        let center = UNUserNotificationCenter.current()
        // The icon first: reading Notification Center below takes a while, and iOS may suspend the app meanwhile.
        var failure: String?
        let total = attention.combinedTotal()  // every account's (ADR-0031); this account's is `snapshot.total`
        do { try await center.setBadgeCount(total) } catch { failure = "\(error)" }
        // Notifications of rooms that no longer need attention are removed from Notification Center (read here, PUSH §5).
        // Another account's rooms keep theirs: only rooms no account counts are cleared.
        let keep = Set(AttentionCache(suiteName: suite).counts().keys).union(snapshot.attentionCounts.keys.map(\.rawValue))
        let stale = await center.deliveredNotifications().map(\.request).filter { !$0.content.threadIdentifier.isEmpty && !keep.contains($0.content.threadIdentifier) }
        if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale.map(\.identifier)) }
        #if DEBUG
        // Debug aid: what the app computed and what iOS said, readable with `devicectl … copy from Documents/badge-debug.txt`.
        guard changed || failure != nil else { return }
        let settings = await center.notificationSettings()
        let text = "at=\(Date()) badge=\(total) rooms=\(snapshot.attentionCounts.count) badgeSetting=\(settings.badgeSetting.rawValue) auth=\(settings.authorizationStatus.rawValue) setBadgeError=\(failure ?? "none")\n"
        let file = URL.documentsDirectory.appendingPathComponent("badge-debug.txt")
        if let handle = try? FileHandle(forWritingTo: file) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: Data(text.utf8)); try? handle.close() } else { try? text.write(to: file, atomically: true, encoding: .utf8) }
        #endif
    }
}

/// What the app, the notification extension and the widgets share through the App Group (D82): the unread counts shown now
/// (widgets, and the icon), and the app's last evaluation, which the extension adds the pushes since to.
///
/// With several accounts (ADR-0031) each account's values live under keys of their own, suffixed by its `AccountHash`: one
/// account's evaluation never overwrites another's. A cache made without an account is the combined view the icon and the
/// widgets show: every account's counts added up. Writing goes through an account's cache.
public struct AttentionCache: Sendable {
    private let suiteName: String
    /// The account's `AccountHash`; nil for the combined view (and, before any account wrote, the keys of one account).
    public let account: String?
    private static let legacyStorageName = "attentionRooms.v1"
    private static let countsStorageName = "attentionCounts.v2"
    private static let updatedAtName = "attentionCountsUpdatedAt.v2"
    private static let baselineName = "attentionBaseline.v3"
    private static let renderedName = "widgetRendered.v1"
    private static let legacyForegroundName = "appForeground.v1"
    private static let foregroundUntilName = "appForegroundUntil.v2"
    /// The accounts that stored counts under keys of their own.
    private static let accountsName = "attentionAccounts.v1"

    /// How long "the app is in the foreground" holds without being renewed. A crash, a kill by iOS or a debugger stop in the
    /// foreground never reports "background"; without an end the extension would then leave the badge alone forever.
    public static let foregroundLease: TimeInterval = 45
    public static let foregroundRenewal: TimeInterval = 15

    private struct Baseline: Codable {
        let counts: [String: Int]
        let evaluatedAt: Date
        let syncedThrough: [String: Date]
        /// Low-priority rooms at that evaluation (M20-18); absent in a baseline written by an older build.
        let lowPriority: [String]?
    }

    /// The combined view: every account's counts.
    public init(suiteName: String) {
        self.suiteName = suiteName
        account = nil
    }

    /// One account's values. The first account to get keys of its own takes over the values written before there were
    /// several accounts: there was only one account then (MIGRATIONS §4).
    public init(suiteName: String, account: String) {
        self.suiteName = suiteName
        self.account = account
        adoptLegacyIfFirst()
    }

    private var defaults: UserDefaults? { UserDefaults(suiteName: suiteName) }

    private func key(_ name: String) -> String { account.map { "\(name).\($0)" } ?? name }

    /// The accounts with values of their own, in the order they first stored.
    public func accounts() -> [String] { defaults?.stringArray(forKey: Self.accountsName) ?? [] }

    /// Another account's values, without the takeover `init(suiteName:account:)` does.
    private func scoped(_ hash: String) -> AttentionCache { AttentionCache(suiteName: suiteName, reading: hash) }

    private init(suiteName: String, reading account: String) {
        self.suiteName = suiteName
        self.account = account
    }

    /// The counts shown now, by raw room ID. The combined view adds up the accounts' counts of a room both are in.
    public func counts() -> [String: Int] {
        if account == nil {
            let all = accounts()
            if !all.isEmpty {
                return all.reduce(into: [String: Int]()) { sum, hash in
                    sum.merge(scoped(hash).counts(), uniquingKeysWith: +)
                }
            }
        }
        if let stored = defaults?.dictionary(forKey: key(Self.countsStorageName)) as? [String: Int] {
            return stored.filter { $0.value > 0 }
        }
        guard account == nil else { return [:] }
        // Seamless upgrade from v1 (attentionRooms.v1): treat each previously stored room as 1 until next sync.
        let legacy = defaults?.stringArray(forKey: Self.legacyStorageName) ?? []
        return Dictionary(uniqueKeysWithValues: legacy.map { ($0, 1) })
    }

    public func roomCounts() -> [RoomID: Int] { Self.typed(counts().filter { $0.value > 0 }) }

    /// What the icon shows: every account's count added up.
    public func combinedTotal() -> Int { BadgeCalculator.total(AttentionCache(suiteName: suiteName).counts()) }

    /// What one account adds to the icon, for its row in the account switcher.
    public func attentionCount(account hash: String) -> Int { BadgeCalculator.total(scoped(hash).counts()) }

    public func updatedAt() -> Date? {
        if account == nil, !accounts().isEmpty {
            return accounts().compactMap { scoped($0).updatedAt() }.max()
        }
        guard let seconds = defaults?.object(forKey: key(Self.updatedAtName)) as? Double else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    public func rooms() -> Set<String> { Set(counts().keys) }

    public func roomIDs() -> Set<RoomID> { Set(roomCounts().keys) }

    /// The app's evaluation: becomes both what is shown and what the extension starts from.
    public func store(_ snapshot: BadgeSnapshot) {
        // A push can only be late by so much; older rooms don't need their position.
        let recent = snapshot.evaluatedAt.addingTimeInterval(-2 * 24 * 3600)
        let baseline = Baseline(
            counts: Self.raw(snapshot.attentionCounts), evaluatedAt: snapshot.evaluatedAt,
            syncedThrough: Dictionary(uniqueKeysWithValues: snapshot.syncedThrough.filter { $0.value > recent }.map { ($0.key.rawValue, $0.value) }),
            lowPriority: snapshot.lowPriority.map(\.rawValue).sorted())
        if let data = try? JSONEncoder().encode(baseline) { defaults?.set(data, forKey: key(Self.baselineName)) }
        storeDisplayed(snapshot.attentionCounts, at: snapshot.evaluatedAt)
    }

    /// The extension's fallback: only what is shown; the app's evaluation stays the base for the next push.
    public func storeDisplayed(_ roomCounts: [RoomID: Int], at date: Date = Date()) {
        defaults?.set(Self.raw(roomCounts), forKey: key(Self.countsStorageName))
        defaults?.set(date.timeIntervalSince1970, forKey: key(Self.updatedAtName))
        defaults?.removeObject(forKey: Self.legacyStorageName)
        registerAccount()
    }

    /// Forgets a removed account's values (ADR-0031): its rooms no longer count on the icon or in the widgets.
    public func removeAccount(_ hash: String) {
        for name in [Self.countsStorageName, Self.updatedAtName, Self.baselineName, Self.foregroundUntilName] {
            defaults?.removeObject(forKey: "\(name).\(hash)")
        }
        defaults?.set(accounts().filter { $0 != hash }, forKey: Self.accountsName)
    }

    private func registerAccount() {
        guard let account, !accounts().contains(account) else { return }
        defaults?.set(accounts() + [account], forKey: Self.accountsName)
    }

    private func adoptLegacyIfFirst() {
        guard let account, let defaults, accounts().isEmpty else { return }
        var moved = false
        for name in [Self.countsStorageName, Self.updatedAtName, Self.baselineName] {
            guard let value = defaults.object(forKey: name) else { continue }
            if defaults.object(forKey: "\(name).\(account)") == nil { defaults.set(value, forKey: "\(name).\(account)") }
            defaults.removeObject(forKey: name)
            moved = true
        }
        if let legacy = defaults.stringArray(forKey: Self.legacyStorageName), defaults.object(forKey: "\(Self.countsStorageName).\(account)") == nil {
            defaults.set(Dictionary(uniqueKeysWithValues: legacy.map { ($0, 1) }), forKey: "\(Self.countsStorageName).\(account)")
            defaults.removeObject(forKey: Self.legacyStorageName)
            moved = true
        }
        if moved { registerAccount() }
    }

    /// A widget calls this with the counts its new timeline shows. The app and the extension can store counts iOS never
    /// rendered (it may ignore a reload asked for in the background), so stored and rendered must be told apart.
    public func markRendered(_ counts: [String: Int], widget kind: String) {
        var all = defaults?.dictionary(forKey: Self.renderedName) ?? [:]
        all[kind] = counts
        all["\(kind).at"] = Date().timeIntervalSince1970
        defaults?.set(all, forKey: Self.renderedName)
    }

    /// The kinds of widget that have rendered before and show other counts than the current ones (the combined counts).
    public func staleWidgets() -> [String] {
        let current = AttentionCache(suiteName: suiteName).counts()
        return (defaults?.dictionary(forKey: Self.renderedName) ?? [:]).compactMap { kind, value in
            guard let shown = value as? [String: Int], shown != current else { return nil }
            return kind
        }.sorted()
    }

    public func baseline() -> AttentionBaseline {
        let displayed = roomCounts()
        guard let data = defaults?.data(forKey: key(Self.baselineName)), let stored = try? JSONDecoder().decode(Baseline.self, from: data) else {
            return AttentionBaseline(counts: displayed, evaluatedAt: updatedAt())
        }
        return AttentionBaseline(
            counts: Self.typed(stored.counts), displayed: displayed, evaluatedAt: stored.evaluatedAt, syncedThrough: Self.typed(stored.syncedThrough),
            lowPriority: Set((stored.lowPriority ?? []).compactMap { try? RoomID($0) }))
    }

    /// Records whether the app shows this account in the foreground, so the extension leaves its badge to the app (R-08).
    /// Renewed every `foregroundRenewal` while it is; ends by itself after `foregroundLease`. An account parked behind
    /// another is not in the foreground: the extension counts its pushes.
    public func setForeground(_ active: Bool, at date: Date = Date()) {
        defaults?.removeObject(forKey: Self.legacyForegroundName)
        if active {
            defaults?.set(date.addingTimeInterval(Self.foregroundLease).timeIntervalSince1970, forKey: key(Self.foregroundUntilName))
        } else {
            defaults?.removeObject(forKey: key(Self.foregroundUntilName))
        }
    }

    public func isForeground(at date: Date = Date()) -> Bool {
        guard let until = defaults?.object(forKey: key(Self.foregroundUntilName)) as? Double else { return false }
        return date.timeIntervalSince1970 < until
    }

    private static func raw(_ counts: [RoomID: Int]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: counts.filter { $0.value > 0 }.map { ($0.key.rawValue, $0.value) })
    }

    private static func typed<Value>(_ values: [String: Value]) -> [RoomID: Value] {
        values.reduce(into: [:]) { result, pair in
            if let id = try? RoomID(pair.key) { result[id] = pair.value }
        }
    }
}
