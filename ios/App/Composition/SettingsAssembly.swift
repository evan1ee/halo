import FeatureOnboarding
import FeatureProfile
import FeatureSettings
import FeatureStickers
import FeatureTimeline
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPlatform
import SwiftUI
import UIKit

/// Settings model factory, diagnostics export, storage, and account-action adapters.
extension AppRoot {
    func makeSettingsConfiguration(
        onOpenStickers: @escaping @MainActor () -> Void,
        onOpenAccounts: (@MainActor () -> Void)? = nil
    ) -> SettingsConfiguration {
        SettingsConfiguration(
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?",
            supportAddress: Bundle.main.object(forInfoDictionaryKey: "HaloSupportAddress") as? String,
            preferences: preferences,
            onPrivateReceiptsChange: { [weak self] value in
                guard let self else { return }
                Task { await self.receipts.setPrivateReceipts(value) }
            },
            loadMediaPreviews: { [weak self] in
                guard let self else { return .always }
                return await self.mediaPreviewChoice()
            },
            saveMediaPreviews: { [weak self] choice in
                guard let self else { return false }
                return await self.setMediaPreviewChoice(choice)
            },
            initialProfile: cachedProfileSummary(),
            loadProfileSummary: { [weak self] in
                guard let self else { return SettingsProfileSummary() }
                return await self.settingsProfileSummary()
            },
            makeProfileView: { [weak self] in
                guard let self else { return AnyView(EmptyView()) }
                return AnyView(ProfileSettingsView(actions: self.profileSettings()))
            },
            onOpenAccounts: onOpenAccounts,
            stickerPacks: stickerPackSettings(),
            onOpenStickers: onOpenStickers,
            devices: deviceSettings(),
            accountPage: accountPageActions(),
            changePassword: changePasswordActions(),
            deactivateAccount: deactivateAccountActions(),
            inviteBlocking: inviteBlockingPort,
            verifyDevice: VerifyDeviceAction(
                isNeeded: { [weak self] in self?.recovery.needsRecovery ?? false },
                makeView: { [weak self] in
                    guard let self else { return AnyView(EmptyView()) }
                    return AnyView(RecoveryView(model: self.recovery))
                }
            ),
            diagnostics: { [weak self] in
                guard let self else { return "" }
                return await self.diagnosticsReport()
            },
            exportDiagnosticsZip: { [weak self] in
                guard let self else { return nil }
                return await self.exportDiagnosticsZip()
            },
            reconcile: { [weak self] in
                await self?.reconcileNow()
            },
            storage: storageSettings(),
            searchIndex: SearchIndexSettingsActions(
                status: { [search] in await search.settingsStatus() },
                isPaused: { [preferences] in preferences.searchHistoryPaused },
                setPaused: { [preferences, search] value in
                    preferences.searchHistoryPaused = value
                    search.conditionsChanged()
                },
                usesMobileData: { [preferences] in preferences.searchHistoryOnMobileData },
                setUsesMobileData: { [preferences, search] value in
                    preferences.searchHistoryOnMobileData = value
                    search.conditionsChanged()
                },
                rebuild: { [search] in await search.rebuild() }
            ),
            security: { [weak self] in
                guard let self else { return [] }
                return [
                    StorageSize(name: String(localized: "This device"), text: self.recovery.deviceStatus),
                    StorageSize(name: String(localized: "Recovery key"), text: self.recovery.recoveryStatus, recoveryKey: self.recovery.recoveryState),
                    StorageSize(name: String(localized: "Message key backup"), text: self.recovery.backupStatus),
                ]
            },
            appLock: appLock,
            appIcon: appIconActions(),
            roomBackgrounds: roomBackgrounds,
            setUpRecovery: { [weak self] in
                guard let self else { return .failure(SettingsMessage(String(localized: "Unavailable"))) }
                switch await self.recovery.setUpRecovery() {
                case .success(let key): return .success(key)
                case .failure(let failure): return .failure(SettingsMessage(failure.text, offersReplace: failure.backupExists))
                }
            },
            replaceRecovery: { [weak self] in
                guard let self else { return .failure(SettingsMessage(String(localized: "Unavailable"))) }
                switch await self.recovery.replaceRecovery() {
                case .success(let key): return .success(key)
                case .failure(let failure): return .failure(SettingsMessage(failure.text))
                }
            },
            resetIdentity: IdentityResetActions(
                prepare: { [weak self] in
                    guard let self else { return .failure(SettingsMessage(String(localized: "Unavailable"))) }
                    switch await self.recovery.prepareIdentityReset() {
                    case .success(.nothingToReset): return .success(.nothing)
                    case .success(.password): return .success(.password)
                    case .success(.approveInBrowser(let url)):
                        guard let url = URL(string: url) else { return .failure(SettingsMessage(String(localized: "The approval page couldn't be opened."))) }
                        return .success(.browser(url))
                    case .failure(let failure): return .failure(SettingsMessage(failure.text))
                    }
                },
                reset: { [weak self] password in
                    guard let self else { return .failure(SettingsMessage(String(localized: "Unavailable"))) }
                    switch await self.recovery.resetIdentity(password: password) {
                    case .success(let key): return .success(key)
                    case .failure(let failure): return .failure(SettingsMessage(failure.text))
                    }
                },
                cancel: { [weak self] in await self?.recovery.cancelIdentityReset() }
            ),
            notificationDefaults: notificationDefaults(),
            notificationKeywords: notificationKeywordsPort,
            notificationStatus: { [weak self] in
                guard let self else { return String(localized: "Unknown") }
                return await self.notificationStatus()
            },
            openSystemSettings: {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            },
            scheduledMessages: { [scheduledSend] in scheduledSend.messages.count(where: \.isWaiting) },
            onSignOut: { [weak self] in
                guard let self else { return }
                Task { await self.auth.signOut() }
            }
        )
    }

    /// iOS keeps the chosen icon and shows its own notice when it changes.
    func appIconActions() -> AppIconActions {
        AppIconActions(
            isSupported: { UIApplication.shared.supportsAlternateIcons },
            currentName: { UIApplication.shared.alternateIconName },
            setName: { name in
                do { try await UIApplication.shared.setAlternateIconName(name) } catch { return false }
                return true
            }
        )
    }

    func diagnosticsReport() async -> String {
        let info = Bundle.main.infoDictionary
        var lines = [
            "Halo \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))",  // l10n:exempt: diagnostics report stays English
            "iOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
        ]
        if let auditPort {
            let events = (try? await auditPort.all().count).map(String.init) ?? "unavailable"  // best-effort: the closure's nil or false is the failure the Settings screen shows
            let unexplained = (try? await auditPort.unexplainedCount()).map(String.init) ?? "unavailable"  // best-effort: the closure's nil or false is the failure the Settings screen shows
            lines.append("Read-state audit: \(events) events, \(unexplained) unexplained")  // l10n:exempt: diagnostics report stays English
        } else {
            #if DEBUG
            lines.append("Read-state audit: off in this build")  // l10n:exempt: diagnostics report stays English
            #endif
        }
        let reports = await storedMetricPayloads()
        lines.append("Crash and performance reports from iOS: \(reports.count)")  // l10n:exempt: diagnostics report stays English
        return lines.joined(separator: "\n")
    }

    private func storedMetricPayloads() async -> [MetricPayloadStore.Stored] {
        let store = metricPayloads
        return await Task(priority: .userInitiated) { @concurrent in store.all() }.value
    }

    func exportDiagnosticsZip() async -> URL? {
        let reportText = await diagnosticsReport()
        let logLines = ringLog.snapshot().joined(separator: "\n") + "\n"
        var auditLines: [String] = []
        if let events = try? await auditPort?.all() {  // best-effort: the closure's nil or false is the failure the Settings screen shows
            let formatter = ISO8601DateFormatter()
            for event in events {
                auditLines.append(
                    "{\"at\":\"\(formatter.string(from: event.at))\",\"room_hash\":\"\(event.roomHash)\",\"kind\":\"\(event.finding.kind.rawValue)\",\"reason\":\"\(event.finding.reason)\",\"app_version\":\"\(event.appVersion)\",\"inputs\":\(event.inputsJSON)}"
                )
            }
        }
        let auditJSONL = auditLines.isEmpty ? "" : (auditLines.joined(separator: "\n") + "\n")

        let log = self.log
        let rooms = await roomCoordinator.rooms
        var currentStates: [RoomID: RoomReadState] = [:]
        for await snapshot in await readState.states() {
            currentStates = snapshot
            break
        }
        var roomLines: [String] = []
        for summary in rooms {
            let roomHash = log.id(summary.id)
            let state = currentStates[summary.id]
            let c = summary.read
            let mode = switch c.mode { case .allMessages: "all"; case .mentionsAndKeywords: "mentions"; case .mute: "mute" }
            let reasons = (state?.reasons.map { $0.rawValue } ?? []).joined(separator: ",")
            roomLines.append(
                "{\"room_hash\":\"\(roomHash)\",\"membership\":\"\(summary.membership)\",\"enc\":\(summary.isEncrypted),\"mode\":\"\(mode)\",\"marked\":\(c.isMarkedUnread),\"server\":[\(c.server.notification),\(c.server.highlight)],\"sdk\":[\(c.sdk.unreadMessages),\(c.sdk.unreadNotifications),\(c.sdk.unreadMentions)],\"attention\":\(state?.attention ?? false),\"unread\":\(state?.hasUnread ?? false),\"badge\":\(state?.badgeCount ?? 0),\"reasons\":\"\(reasons)\"}"
            )
        }
        let roomsJSONL = roomLines.isEmpty ? "" : (roomLines.joined(separator: "\n") + "\n")

        let archive = DiagnosticsZipArchive.build([
            .init(filename: "report.txt", text: reportText + "\n"),
            .init(filename: "app-logs.txt", text: logLines),
            .init(filename: "audit-events.jsonl", text: auditJSONL),
            .init(filename: "room-snapshots.jsonl", text: roomsJSONL),
        ] + (await storedMetricPayloads()).map { .init(filename: "metrickit/\($0.filename)", data: $0.data) })
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("halo-diagnostics.zip")
        do {
            try archive.write(to: out, options: .atomic)
            return out
        } catch {
            return nil
        }
    }

    func storageSettings() -> StorageSettingsActions {
        let storage = self.storage
        return StorageSettingsActions(
            loadSizes: { () async throws(HaloError) in try await storage.sizes() },
            clearMediaCache: { () async throws(HaloError) in try await storage.clearMediaCache() },
            applyRetention: { retention throws(HaloError) in try await storage.applyRetention(retention) }
        )
    }

    func reconcileNow() async {
        await receipts.flush()
        await readState.reconcile()
    }

    func mediaPreviewChoice() async -> MediaPreviewChoice {
        switch await previewPolicy.setting() {
        case .always: .always
        case .privateRoomsOnly: .privateRoomsOnly
        case .never: .never
        }
    }

    func setMediaPreviewChoice(_ choice: MediaPreviewChoice) async -> Bool {
        let setting: MediaPreviewSetting = switch choice {
        case .always: .always
        case .privateRoomsOnly: .privateRoomsOnly
        case .never: .never
        }
        do { try await previewPolicy.setSetting(setting); return true } catch { return false }
    }

    func notificationDefaults() -> NotificationDefaultsActions {
        let port = notificationDefaultsPort
        @Sendable func kind(_ target: NotificationDefaultTarget) -> NotificationDefaultKind { target == .directChats ? .directChats : .groupChats }
        return NotificationDefaultsActions(
            load: { target in
                switch try? await port.mode(for: kind(target)) {  // best-effort: the closure's nil or false is the failure the Settings screen shows
                case .allMessages: .allMessages
                case .mentionsAndKeywords: .mentionsAndKeywords
                case .mute, nil: nil
                }
            },
            save: { target, choice in
                do { try await port.setMode(choice == .allMessages ? .allMessages : .mentionsAndKeywords, for: kind(target)) } catch { return false }
                return true
            },
            loadMention: { target in try? await port.isMentionEnabled(target == .user ? .user : .room) },  // best-effort: the closure's nil or false is the failure the Settings screen shows
            saveMention: { target, enabled in
                do { try await port.setMention(target == .user ? .user : .room, enabled: enabled) } catch { return false }
                return true
            }
        )
    }

    func changePasswordActions() -> ChangePasswordActions {
        let port = passwordPort
        return ChangePasswordActions(
            isAvailable: { await port.canChangePassword() },
            submit: { current, new in
                do throws(HaloError) { try await port.changePassword(current: current, new: new) } catch {
                    switch error {
                    case .invalidInput("CURRENT_PASSWORD"): return .wrongCurrent
                    case .invalidInput("NEW_PASSWORD"): return .refusedNew
                    default: return .failed
                    }
                }
                return .changed
            }
        )
    }

    func deactivateAccountActions() -> DeactivateAccountActions {
        let port = deactivationPort
        let session = sessionCoordinator
        let userID = signedInUser?.rawValue
        return DeactivateAccountActions(
            userID: userID,
            isAvailable: { await port.canDeactivateInApp() },
            deactivate: { password, erase in
                do throws(HaloError) {
                    try await port.deactivate(password: password, erase: erase)
                } catch {
                    if error == .unauthorized(soft: false) {
                        await session.completeDeactivation()
                        return .deactivated
                    }
                    if error == .invalidInput("CURRENT_PASSWORD") {
                        return .wrongPassword
                    }
                    return .failed(HaloErrorCopy.message(for: error, during: .deactivateAccount))
                }
                await session.completeDeactivation()
                return .deactivated
            }
        )
    }

    func deviceSettings() -> DevicesSettingsActions {
        let coordinator = DevicesCoordinator(port: devicesPort)
        return DevicesSettingsActions(load: {
            guard let devices = try? await coordinator.devices() else { return nil }  // best-effort: the closure's nil or false is the failure the Settings screen shows
            return devices.map {
                .init(id: $0.id, name: $0.displayName ?? $0.id, lastSeen: $0.lastSeen, isCurrent: $0.isCurrent, trust: $0.trust)
            }
        }, canSignOut: { await coordinator.canSignOutOthers() }, signOut: { ids, password in
            do throws(HaloError) { try await coordinator.signOut(devices: ids, password: password) } catch {
                return error == .invalidInput("CURRENT_PASSWORD") ? .wrongPassword : .failed
            }
            return nil
        }, rename: { id, name in
            do throws(HaloError) { try await coordinator.rename(device: id, displayName: name) } catch {
                switch error {
                case .invalidInput: return .invalidName
                case .forbidden, .unsupported: return .forbidden
                default: return .failed
                }
            }
            return nil
        }, accountPage: accountPageActions(), makeVerifyView: { [weak self] in
            guard let self else { return AnyView(EmptyView()) }
            return AnyView(RecoveryView(model: self.recovery))
        }, startOtherDeviceVerification: { [weak self] in
            await self?.recovery.requestDeviceVerification()
        }, canLink: { [deviceLink] in await deviceLink.isSupported() }, makeLinkView: { [deviceLink, webAuth] in
            // Like the account page, it never calls back: `authenticate` returns when the person closes it.
            AnyView(QRLinkView(model: QRLinkViewModel(linking: deviceLink, camera: SystemCameraAuthorizer(), openPage: { url in
                _ = await webAuth.authenticate(url: url, callbackScheme: "one.mbm.halo")
            })))
        })
    }

    /// Shown like the sign-in page, in the same browser session, so a person who signed in there usually needn't do it again.
    /// The account page never calls back: the sheet ends when it is closed.
    func accountPageActions() -> AccountPageActions {
        let webAuth = webAuth
        return AccountPageActions(port: accountPagePort, show: { url in _ = await webAuth.authenticate(url: url, callbackScheme: "one.mbm.halo") })
    }

    /// Whether this build may talk plain `http` to a development server: only Info-Debug.plist says so (`scripts/check-tls.sh`).
    static var allowsLocalNetworking: Bool {
        let transport = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        return transport?["NSAllowsLocalNetworking"] as? Bool == true
    }

    func makeStickerLibrary() -> StickerLibraryViewModel {
        let creator = StickerPackCreator(
            port: MatrixStickerPackCreationPort(session: matrixSession),
            preparer: ImagePreparer(maximumDimension: 512)
        )
        return StickerLibraryViewModel(
            library: stickers,
            manager: stickerPackManager,
            media: media,
            newPack: { done in NewPackViewModel(creator: creator, onCreated: done) }
        )
    }

    func stickerPackSettings() -> StickerPackSettingsActions {
        let library = stickers
        let separator = "\u{1F}"
        return StickerPackSettingsActions(
            load: {
                await library.load(currentRoom: nil)
                guard let snapshot = await library.snapshots().first(where: { _ in true }) else { return [] }
                return snapshot.packs.filter { $0.source == .userEnabled }.map { pack in
                    .init(
                        id: pack.ref.room.rawValue + separator + pack.ref.stateKey, name: pack.displayName,
                        detail: String(localized: "\(pack.stickers.count) stickers")
                    )
                }
            },
            remove: { id in
                let parts = id.components(separatedBy: separator)
                guard parts.count == 2, let room = try? RoomID(parts[0]) else { return false }
                return await library.disablePack(PackRef(room: room, stateKey: parts[1]))
            }
        )
    }

    private func cachedProfileSummary() -> SettingsProfileSummary {
        let userID = signedInUser?.rawValue
        let cached = OwnProfileCache.load(user: userID)
        return SettingsProfileSummary(displayName: cached?.name, userID: userID, avatarData: cached?.avatar)
    }

    func settingsProfileSummary() async -> SettingsProfileSummary {
        let userID = signedInUser?.rawValue
        let name: String?
        do { name = try await profilePort.ownDisplayName() } catch { name = OwnProfileCache.load(user: userID)?.name }  // best-effort: the name last seen
        return SettingsProfileSummary(displayName: name, userID: userID, avatarData: await Self.ownPhoto(profilePort, media, user: userID))
    }

    /// The account's photo, also kept on the device. A failure keeps the one it has; only the server saying there is none removes it.
    nonisolated private static func ownPhoto(_ port: MatrixProfilePort, _ media: MediaLoader, user: String?) async -> Data? {
        let ref: MediaRef?
        do { ref = try await port.ownAvatar() } catch { return OwnProfileCache.load(user: user)?.avatar }  // best-effort: the photo last seen
        guard let ref else {
            OwnProfileCache.update(user: user) { $0.avatar = nil }
            return nil
        }
        guard let data = try? await media.thumbnail(ref, width: 256, height: 256) else { return OwnProfileCache.load(user: user)?.avatar }  // best-effort: the photo last seen
        OwnProfileCache.update(user: user) { $0.avatar = data }
        return data
    }

    func profileSettings() -> ProfileSettingsActions {
        let port = profilePort
        let media = media
        let rooms = roomCoordinator
        let search = search
        let user = signedInUser?.rawValue
        var actions = ProfileSettingsActions(
            loadName: {
                guard let name = try? await port.ownDisplayName() else { return nil }  // best-effort: nil is the failure the Settings screen shows
                OwnProfileCache.update(user: user) { $0.name = name }
                return name
            },
            saveName: { name in
                guard (try? await port.setOwnDisplayName(name)) != nil else { return false }  // best-effort: false is the failure the Settings screen shows
                OwnProfileCache.update(user: user) { $0.name = name }
                return true
            },
            loadIgnored: { (try? await port.ignoredUsers())?.map(\.rawValue) },  // best-effort: the closure's nil or false is the failure the Settings screen shows
            unignore: { raw in
                guard let user = try? UserID(raw), (try? await port.unignore(user)) != nil else { return false }  // best-effort: the closure's nil or false is the failure the Settings screen shows
                await rooms.refreshIgnoredUsers()
                await search.refreshIgnoredUsers()
                return true
            },
            loadAvatar: { await Self.ownPhoto(port, media, user: user) },
            setAvatar: { data in
                guard let image = try? ImagePreparer(maximumDimension: 512).prepare(data: data, filename: "avatar") else { return false }
                guard (try? await port.setOwnAvatar(mimeType: image.mimeType, data: image.data)) != nil else { return false }  // best-effort: false is the failure the Settings screen shows
                OwnProfileCache.update(user: user) { $0.avatar = image.data }
                return true
            },
            removeAvatar: {
                guard (try? await port.removeOwnAvatar()) != nil else { return false }  // best-effort: false is the failure the Settings screen shows
                OwnProfileCache.update(user: user) { $0.avatar = nil }
                return true
            },
            userID: signedInUser?.rawValue
        )
        let cached = OwnProfileCache.load(user: user)
        let status: ProfileStatusActions.Current? = cached?.offersStatus == true ? .status(cached?.status, until: cached?.statusEnd) : nil
        actions.cached = CachedProfile(name: cached?.name, avatar: cached?.avatar, status: status)
        let remember: @Sendable (String?, Date?) -> Void = { emoji, end in
            OwnProfileCache.update(user: user) {
                $0.offersStatus = true
                $0.status = emoji
                $0.statusEnd = end
            }
        }
        let emojiStatuses = emojiStatusDirectory
        actions.status = ProfileStatusActions(
            load: {
                guard await port.isEmojiStatusSupported() else { return .unsupported }
                do {
                    let status = try await port.ownEmojiStatus()
                    // An ended status, or one outside the catalog, shows as none.
                    let shown = status?.shownEmoji(at: Date())
                    remember(shown, shown == nil ? nil : status?.expiresAt)
                    return .status(shown, until: shown == nil ? nil : status?.expiresAt)
                } catch { return .unsupported }
            },
            save: { emoji, end in
                guard (try? await port.setOwnEmojiStatus(emoji.map { EmojiStatus(emoji: $0, expiresAt: end) })) != nil else { return false }  // best-effort: false is the failure the Settings screen shows
                remember(emoji, end)
                Task { await emojiStatuses.reconcileOwn() }  // starts the timer for the new end
                return true
            })
        return actions
    }
}
