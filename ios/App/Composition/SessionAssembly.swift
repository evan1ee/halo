import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloPersistence
import HaloPlatform
import UIKit

/// Account session lifecycle, GRDB attachment, foreground transitions, and debug exports.
extension AppRoot {
    /// Opens Halo's database for each signed-in account and restores the read intents and drafts it holds. When the
    /// account changes or signs out, everything kept in memory for the previous one is dropped first.
    func followReadIntents() async {
        var current: UserID?
        for await state in await sessionCoordinator.states() {
            switch state {
            case .ready(let user):
                guard user != current else { continue }
                if current != nil { await resetAccountState() }
                current = user
                signedInUser = user
                accountHash.value = AccountHash.of(user)
                roomBackgrounds.attach(FileRoomBackgroundStore(directory: FileRoomBackgroundStore.directory(for: user)))
                let profile = await recordReadyAccount(user)
                let fieldCipher: FieldCipher?
                do {
                    fieldCipher = try await FieldCipher.loadOrCreate(keychain: HaloShared.keychain(), account: user)
                } catch {
                    log.error("Failed to load or create database field cipher")
                    fieldCipher = nil
                }
                var accountDatabase: HaloDatabase?
                do {
                    let directory = Self.databaseDirectory(for: profile)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let dbPath = directory.appendingPathComponent("halo.sqlite").path
                    let (database, opened) = try HaloDatabase.openRecovering(path: dbPath)
                    accountDatabase = database
                    if case .recovered = opened {
                        // Kept as halo.sqlite.damaged; drafts and unsent read receipts were in it.
                        log.error("halo.sqlite was damaged and was rebuilt; the old file is kept")
                    }
                    let signal = DarwinSignal()
                    let recordStore = NotificationRecordStore(
                        database: database, account: user,
                        onChange: { signal.post() }, externalChanges: { signal.observe() }
                    )
                    #if DEBUG
                    Self.exportDeviceDiagnostics(databasePath: dbPath, database: database, recordCount: recordStore.all().count)
                    #endif
                    activeRecords.current = recordStore
                    await readState.attach(records: recordStore)
                    await receipts.restore(from: ReadIntentStore(database: database, account: user))
                    await drafts.attach(DraftStore(database: database, account: user, cipher: fieldCipher))
                    await attachScheduledSend(database: database, account: user, cipher: fieldCipher)
                    await attachReminders(database: database, account: user, cipher: fieldCipher)
                    attachLifeShare(database: database, account: user)
                    attachHaloBadges(database: database, account: user, cipher: fieldCipher)
                    await klipy.attach(KlipyShelfStore(account: user))
                    #if DEBUG
                    let log = log
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                    auditPort = AuditEventStore(database: database, account: user)
                    await readState.setAudit(.init(port: AuditEventStore(database: database, account: user), roomHash: { log.id($0) }, appVersion: version))
                    #else
                    if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
                        let log = log
                        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                        auditPort = AuditEventStore(database: database, account: user)
                        await readState.setAudit(.init(port: AuditEventStore(database: database, account: user), roomHash: { log.id($0) }, appVersion: version))
                    }
                    #endif
                } catch {
                    // Without a database, receipts and drafts still work from memory; there is nothing to restore.
                }
                AccountDataEraser.excludeFromBackup(.standard())
                let lock = searchLock
                let searchIndex = SearchIndexStore(directory: HaloShared.searchDirectory(for: user), cipher: fieldCipher, isReadable: { lock?.isReadable ?? true })
                // Without a database it refuses every points entry of this device; reading ledgers still works.
                let coinOutbox = CoinOutboxStore(database: accountDatabase, account: user, cipher: fieldCipher, movingFrom: searchIndex)
                // Before anything can clear the index. While the phone is locked this fails; the first use tries again.
                do { try await coinOutbox.moveFromSearchIndex() } catch { log.info("coin: the outbox isn't available yet", error: error) }
                await identityWatch.attach(store: accountDatabase.map { IdentityChangeStore(database: $0, account: user) })
                await search.attach(user, coinOutbox: coinOutbox) { searchIndex }
                attachCards(index: searchIndex)
                await shell?.scopeReady(self, user: user)
                // Last: iOS may take a while to say which languages it has.
                if let accountDatabase {
                    await voiceTranscripts.attach(store: VoiceTranscriptStore(database: accountDatabase, account: user, cipher: fieldCipher))
                }
            case .signedOut:
                guard !isAddingAccount else { continue }  // the "Add account" sheet: nothing of another account is touched
                guard let user = current else {
                    // Signed out while the app wasn't running, killed while signing out, or restored from a backup (its Keychain
                    // items stayed behind): nothing of that account may stay. Its profile goes;
                    // the other accounts' files stay, also when their session can't be read right now.
                    var registry = accountRegistry.load()
                    let gone = await sessionCoordinator.account
                    if let gone {
                        registry.remove(gone)
                        AttentionCache(suiteName: services.suite).removeAccount(AccountHash.of(gone))
                    }
                    accountRegistry.save(registry)
                    // Files first, and nothing here waits for a system service: the sign-in screen is already up, and the account
                    // signed in next gets its database only after this, in the folders this empties.
                    await eraseAccountData(for: gone, keeping: registry.profiles)
                    if gone != nil || registry.isEmpty { await services.reminderScheduler.removeAll(account: gone.map { AccountHash.of($0) }) }
                    continue
                }
                current = nil
                signedInUser = nil
                await resetAccountState()
                AttentionCache(suiteName: services.suite).removeAccount(AccountHash.of(user))  // its rooms leave the icon
                accountHash.value = nil
                await services.reminderScheduler.removeAll(account: AccountHash.of(user))  // after the hash is gone: nothing schedules for it again
                var registry = accountRegistry.load()
                let removed = registry.profile(user)
                registry.remove(user)
                accountRegistry.save(registry)
                if !registry.isEmpty, removed?.database != .own {
                    await deleteSharedRows(of: user)
                }
                await eraseAccountData(for: user, keeping: registry.profiles)
                await shell?.scopeSignedOut(self, user: user)
            default:
                continue
            }
        }
    }

    /// Removes an account whose session couldn't be signed out here: the same erase as a sign-out, without the server.
    func eraseLocally(_ user: UserID) async {
        followTask?.cancel()
        followTask = nil
        await resetAccountState()
        AttentionCache(suiteName: services.suite).removeAccount(AccountHash.of(user))
        accountHash.value = nil
        await services.reminderScheduler.removeAll(account: AccountHash.of(user))
        var registry = accountRegistry.load()
        let removed = registry.profile(user)
        registry.remove(user)
        accountRegistry.save(registry)
        if !registry.isEmpty, removed?.database != .own { await deleteSharedRows(of: user) }
        await matrixSession.close()
        await eraseAccountData(for: user, keeping: registry.profiles)
        try? await services.keychain.delete(.accountSession(user))  // best-effort: the item names nothing once the store is gone
        await shell?.scopeSignedOut(self, user: user)
    }

    /// Removes what the account left on the device: stores, staged shares, search index, shortcuts, database key. With other
    /// accounts kept, only what is this account's.
    func eraseAccountData(for user: UserID?, keeping others: [AccountProfile] = []) async {
        let shortcuts = SystemChatShortcutStore(file: SystemChatShortcutStore.defaultFile())
        // A kept account whose store isn't known yet keeps a placeholder name: no SDK store folder is called that.
        let kept = others.map { KeptAccount(userID: $0.id, storeID: $0.storeID ?? "-") }
        await AccountDataEraser.erase(.standard(), account: user, keeping: kept, keychain: HaloShared.keychain(), shortcuts: shortcuts)
        TodayWidgetStore(directory: TodayWidgetStore.defaultDirectory()).reload()  // what it drew must not outlive the account
    }

    /// Records the account that became ready in the registry. The first account becomes the active one; after that
    /// the shell decides which is active.
    func recordReadyAccount(_ user: UserID) async -> AccountProfile {
        var registry = accountRegistry.load()
        var profile = registry.profile(user)
            ?? AccountProfile(id: user, database: registry.databaseForNewAccount(), addedAt: Date())
        profile.storeID = await matrixSession.activeStoreID() ?? profile.storeID
        profile.homeserver = user.serverName
        profile.needsSignIn = false
        registry.upsert(profile)
        accountRegistry.save(registry)
        return registry.profile(user) ?? profile
    }

    /// Where the account's `halo.sqlite` lives: the shared file, or a folder of its own.
    static func databaseDirectory(for profile: AccountProfile) -> URL { ExtensionAccount.databaseDirectory(for: profile) }

    /// Deletes a removed account's rows from the shared `halo.sqlite`, which the remaining accounts keep using.
    func deleteSharedRows(of user: UserID) async {
        let path = HaloShared.storeDirectory().appendingPathComponent("halo", isDirectory: true).appendingPathComponent("halo.sqlite").path
        guard FileManager.default.fileExists(atPath: path) else { return }
        do {
            try await HaloDatabase(path: path).deleteAccount(user)
        } catch {
            log.error("Failed to delete a removed account's rows", error: error)
        }
    }

    func resetAccountState() async {
        roomBackgrounds.detach()
        identityWatch.detach()
        await receipts.reset()
        await readState.setAudit(nil)
        auditPort = nil
        await readState.reset()
        await readState.attach(records: nil)
        activeRecords.current = nil
        await drafts.reset()
        reminders.detach()
        voiceTranscripts.detach()
        scheduledSend.detach()
        detachLifeShare()
        detachHaloBadges()
        detachCards()
        await stickers.reset()
        await klipy.reset()
        linkPreviews.reset()
        preparedTimelines.dropAll()
        coveredTimelines.dropAll()
        media.clearCache()  // synchronous (readers read without awaiting): another account's pictures must not paint
        roomListPort.clearEventTimeCache()
        await timelinePort.dropWarm()
        await search.detach(deletingIndex: true)
    }

    /// Updates foreground state for sync, read-state auditing, and the shared App Group flag checked by the NSE.
    func setForeground(_ active: Bool) async {
        // Only the account on screen is "in the foreground": a scope's late renewal after a switch would otherwise leave the
        // parked account marked foreground for up to a lease, and the extension would leave its pushes off the badge.
        attentionCache.setForeground(active && isOnScreen)
        await sync.setForeground(active)
        await search.setForeground(active)
        await readState.setForeground(active)
    }

    /// Catches up without a window (a silent push or iOS's app refresh): the badge and the widgets have the
    /// new counts when this returns. `true` when a sync succeeded.
    func refreshInBackground() async -> Bool {
        // The sync loop of the account on screen delivers it; an account parked behind it has no running loop.
        guard UIApplication.shared.applicationState != .active || (shell != nil && shell?.active !== self) else { return false }
        coldStart = nil  // launched without a window: not the start a person waits for
        HaloDatabase.resumeAll()
        await begin()
        let refreshed = await BackgroundRefresh(session: sessionCoordinator, sync: sync, rooms: roomCoordinator, readState: readState).run()
        await runLifeShareAutomation()  // opt-in only; iOS decides when this runs
        await refreshReminders()
        await scheduledSend.refresh()
        // iOS suspends the app next: hold no SQLite lock in the App Group, unless a window came to the front meanwhile.
        if UIApplication.shared.applicationState == .background { HaloDatabase.suspendAll() }
        return refreshed
    }

    /// A processing task on the charger: reads more history for search. `true` when there is more to do.
    func processSearchInBackground() async -> Bool {
        coldStart = nil
        HaloDatabase.resumeAll()
        await begin()
        guard await sessionIsReady() else { return true }
        let more = await search.process()
        if UIApplication.shared.applicationState == .background { HaloDatabase.suspendAll() }
        return more
    }

    /// Whether a session is there within a few seconds of a background launch (`attempts` × 250 ms).
    func sessionIsReady(attempts: Int = 20) async -> Bool {
        for _ in 0..<attempts {
            if case .ready = await sessionCoordinator.state { return true }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return false }
        }
        return false
    }

    /// This scope is the account on screen (or the only one, before the shell links it).
    var isOnScreen: Bool { shell.map { $0.active === self } ?? true }

    /// Keeps the shared foreground flag alive while the app is in front (it ends by itself, so a crash can't leave it set).
    func renewForeground() async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(AttentionCache.foregroundRenewal)) } catch { return }
            guard isOnScreen else { return attentionCache.setForeground(false) }
            attentionCache.setForeground(true)
        }
    }

    #if DEBUG
    static func exportNSEMetrics(namespace: String) {
        let fileManager = FileManager.default
        guard let group = fileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.\(namespace)") else { return }
        let source = group.appendingPathComponent("nse-metrics.jsonl")
        let target = URL.documentsDirectory.appendingPathComponent("nse-metrics.jsonl")
        try? fileManager.removeItem(at: target)
        try? fileManager.copyItem(at: source, to: target)
    }

    static func exportDeviceDiagnostics(databasePath: String, database: HaloDatabase, recordCount: Int) {
        let fm = FileManager.default
        let dir = (databasePath as NSString).deletingLastPathComponent
        func protection(_ path: String) -> String {
            guard fm.fileExists(atPath: path) else { return "missing" }
            let attrs = try? fm.attributesOfItem(atPath: path)
            return (attrs?[.protectionKey] as? FileProtectionType)?.rawValue ?? "none"
        }
        let lines = [
            "at=\(ISO8601DateFormatter().string(from: Date()))",
            "sqliteVersion=\((try? database.sqliteVersion()) ?? "error")",
            "dirProtection=\(protection(dir))",
            "dbProtection=\(protection(databasePath))",
            "walProtection=\(protection(databasePath + "-wal"))",
            "shmProtection=\(protection(databasePath + "-shm"))",
            "notificationRecordsAtLaunch=\(recordCount)",
        ]
        let out = URL.documentsDirectory.appendingPathComponent("device-diagnostics.txt")
        try? (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
    }
    #endif

    static var minimumLogLevel: LogLevel {
        #if DEBUG
        .debug
        #else
        .info
        #endif
    }

    /// A random per-install value for hashing identifiers in logs.
    static func installSalt() -> UInt64 {
        let key = "logSalt"
        if let stored = UserDefaults.standard.object(forKey: key) as? UInt64 { return stored }
        let salt = UInt64.random(in: .min ... .max)
        UserDefaults.standard.set(salt, forKey: key)
        return salt
    }
}
