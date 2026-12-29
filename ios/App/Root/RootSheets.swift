import FeatureOnboarding
import FeatureProfile
import FeatureRoomDetails
import FeatureRoomList
import FeatureSettings
import HaloApplication
import HaloDomain
import HaloFoundation
import SwiftUI
import UIKit
import UserNotifications

/// The sheets the window itself opens; screens have their own.
enum RootSheet: QueuedSheet {
    case newChat(NewChatViewModel)
    case createSpace(CreateSpaceViewModel)
    case roomPreview(RoomPreviewViewModel)
    case inactiveRooms
    case accounts
    case whatsNew
    case notificationPriming
    case deviceVerification

    enum Kind { case newChat, createSpace, roomPreview, inactiveRooms, accounts, whatsNew, notificationPriming, deviceVerification }

    var kind: Kind {
        switch self {
        case .newChat: .newChat
        case .createSpace: .createSpace
        case .roomPreview: .roomPreview
        case .inactiveRooms: .inactiveRooms
        case .accounts: .accounts
        case .whatsNew: .whatsNew
        case .notificationPriming: .notificationPriming
        case .deviceVerification: .deviceVerification
        }
    }

    /// Another model is another sheet, so its view starts afresh.
    var id: AnyHashable {
        switch self {
        case .newChat(let model): AnyHashable(ObjectIdentifier(model))
        case .createSpace(let model): AnyHashable(ObjectIdentifier(model))
        case .roomPreview(let model): AnyHashable(ObjectIdentifier(model))
        default: AnyHashable(kind)
        }
    }
}

/// Shows `RootSheet`s one at a time, and the two sheets that follow a model: sharing into Halo and adding an account.
struct RootSheetsModifier: ViewModifier {
    let root: AppRoot
    let shell: AppShell
    @Binding var sheets: SheetQueue<RootSheet>
    let openRoom: (RoomID, EventID?) -> Void
    let openOrPreviewRoom: (RoomID) -> Void
    @AppStorage("halo.onboarding.notificationPrimingShown") private var notificationPrimingShown = false

    func body(content: Content) -> some View {
        content
        .sheet(item: $sheets.current, onDismiss: { sheets.didDismiss() }) { view(for: $0) }
        // Notifications priming and What's New: decoupled so users with push enabled (or builds without a push gateway)
        // still see What's New on upgrades, and swipe-dismissing priming still marks it seen.
        .task(id: root.auth.screen) {
            guard case .signedIn = root.auth.screen else { return }
            var showedPriming = false
            if root.push != nil {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                switch settings.authorizationStatus {
                case .authorized, .provisional, .ephemeral:
                    UIApplication.shared.registerForRemoteNotifications()
                case .notDetermined where !notificationPrimingShown:
                    notificationPrimingShown = true
                    sheets.present(.notificationPriming)
                    showedPriming = true
                default:
                    break
                }
            }
            if !showedPriming {
                let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
                if root.preferences.lastSeenWhatsNewVersion != currentVersion {
                    sheets.present(.whatsNew)
                }
            }
        }
        // Incoming SAS verification request from another signed-in device.
        .onChange(of: root.recovery.verificationPhase) { _, phase in
            if case .incomingRequest = phase, case .signedIn = root.auth.screen {
                sheets.present(.deviceVerification)
            }
        }
        // The recovery key worked: the screen has nothing more to ask. Comparing emoji ends on its own "Device verified".
        .onChange(of: root.recovery.isUnlocked) { _, unlocked in
            if unlocked, root.recovery.verificationPhase == .idle { sheets.close(.deviceVerification) }
        }
        // Share extension: what another app shared waits in the App Group inbox until the person picks a chat.
        .task(id: root.auth.screen) {
            if case .signedIn = root.auth.screen { await root.shareHandoff.refresh() }
        }
        .sheet(isPresented: Binding(
            get: { root.shareHandoff.current != nil },
            set: { if !$0 { root.shareHandoff.sheetClosed() } }
        )) {
            ShareTargetPickerView(model: root.shareHandoff, targets: shareTargets)
        }
        .sheet(isPresented: Binding(
            get: { shell.adding.map { $0 !== shell.active } ?? false },
            set: { if !$0 { Task { await shell.cancelAddAccount() } } }
        )) {
            if let adding = shell.adding, adding !== shell.active {
                NavigationStack {
                    SignInView(model: adding.auth)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { Task { await shell.cancelAddAccount() } }
                                    .accessibilityIdentifier("add-account-cancel")
                            }
                        }
                }
            }
        }
    }

    @ViewBuilder
    private func view(for sheet: RootSheet) -> some View {
        switch sheet {
        case .newChat(let model):
            NewChatView(model: model)
        case .createSpace(let model):
            CreateSpaceView(model: model)
        case .roomPreview(let model):
            RoomPreviewSheet(
                model: model,
                onOpenRoom: { room, event in
                    sheets.close(.roomPreview)
                    openRoom(room, event)
                },
                onDismiss: { sheets.close(.roomPreview) }
            )
        case .inactiveRooms:
            NavigationStack {
                InactiveRoomsView(model: root.makeInactiveRooms()) { room in
                    sheets.close(.inactiveRooms)
                    openOrPreviewRoom(room)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { sheets.close(.inactiveRooms) }
                    }
                }
            }
        case .accounts:
            AccountSwitcherView(actions: AccountSwitcherActions(
                rows: { shell.switcherRows() },
                select: { await shell.switchTo($0) },
                add: { shell.beginAddAccount() },
                remove: { await shell.remove($0) },
                scheduledMessages: { shell.scheduledMessages(of: $0) }))
        case .whatsNew:
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            WhatsNewView(version: currentVersion) {
                root.preferences.lastSeenWhatsNewVersion = currentVersion
                sheets.close(.whatsNew)
            }
        case .notificationPriming:
            NotificationPrimingView(
                onTurnOn: {
                    notificationPrimingShown = true
                    if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) == true {  // best-effort: a refusal reads as no; the screen asks the system for the status afterwards
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                    sheets.close(.notificationPriming)
                },
                onNotNow: {
                    notificationPrimingShown = true
                    sheets.close(.notificationPriming)
                }
            )
            .presentationDetents([.medium, .large])
        case .deviceVerification:
            RecoveryView(model: root.recovery)
        }
    }

    /// The joined chats the share sheet offers (unfiltered, unpaginated, including low-priority chats).
    private var shareTargets: [ShareTargetPickerView.Target] {
        root.roomList.allJoinedRows.map { ShareTargetPickerView.Target(id: $0.id, name: $0.name) }
    }
}
