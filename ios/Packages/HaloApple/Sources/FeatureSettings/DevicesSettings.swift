import Foundation
import HaloDesignSystem
import HaloDomain
import Observation
import SwiftUI

/// What Settings → Account → Sessions needs from the app. Signing other sessions out asks for the password (UIA);
/// an OIDC account does it on its account page, so `canSignOut` is false there.
public struct DevicesSettingsActions: Sendable {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let lastSeen: Date?
        public let isCurrent: Bool
        public init(id: String, name: String, lastSeen: Date?, isCurrent: Bool) {
            self.id = id
            self.name = name
            self.lastSeen = lastSeen
            self.isCurrent = isCurrent
        }
    }

    /// The account's sessions, or `nil` when they couldn't be read.
    public let load: @Sendable () async -> [Row]?

    /// Whether the app can sign other sessions out itself.
    public let canSignOut: @Sendable () async -> Bool
    /// Signs these sessions out; `nil` on success, otherwise what went wrong.
    public let signOut: @Sendable (_ ids: [String], _ password: String) async -> SignOutFailure?

    public enum SignOutFailure: Sendable, Equatable { case wrongPassword, failed }

    /// The account's website, where devices are signed out when Halo can't do it.
    public let accountPage: AccountPageActions?

    public init(
        load: @escaping @Sendable () async -> [Row]?,
        canSignOut: @escaping @Sendable () async -> Bool = { false },
        signOut: @escaping @Sendable (_ ids: [String], _ password: String) async -> SignOutFailure? = { _, _ in .failed },
        accountPage: AccountPageActions? = nil
    ) {
        self.accountPage = accountPage
        self.load = load
        self.canSignOut = canSignOut
        self.signOut = signOut
    }
}

@MainActor @Observable
public final class DevicesSettingsModel {
    public private(set) var rows: [DevicesSettingsActions.Row] = []
    public private(set) var loaded = false
    public private(set) var error: String?
    public private(set) var canSignOut = false
    /// The sessions the person is about to sign out, until they confirm with the password or cancel.
    public var pendingSignOut: [String]?
    public private(set) var isSigningOut = false
    /// The page that lists the account's devices.
    let accountPage: AccountPageModel?
    private let actions: DevicesSettingsActions

    public init(actions: DevicesSettingsActions) {
        self.actions = actions
        accountPage = actions.accountPage.map { AccountPageModel(page: .devices, actions: $0) }
    }

    /// Whether devices are signed out on the account's website, and the server says where that is.
    var offersAccountPage: Bool { !canSignOut && accountPage?.isAvailable == true }

    /// Shows the website's list of devices, or one device's page, and reads the list again once the person is back.
    func openAccountPage(device id: String? = nil) async {
        guard let accountPage, await accountPage.open(id.map(AccountPage.device)) else { return }
        await load()
    }

    public var others: [DevicesSettingsActions.Row] { rows.filter { !$0.isCurrent } }

    /// Signs these sessions out (the alert has already closed). A wrong password asks again; success reloads the list.
    public func confirmSignOut(_ ids: [String], password: String) async {
        guard !ids.isEmpty, !password.isEmpty, !isSigningOut else { return }
        isSigningOut = true
        defer { isSigningOut = false }
        switch await actions.signOut(ids, password) {
        case nil:
            error = nil
            await load()
        case .wrongPassword?:
            error = String(localized: "That password isn't right. Try again.", bundle: .module)
            pendingSignOut = ids
        case .failed?:
            error = String(localized: "Those devices couldn't be signed out. Check your connection and try again.", bundle: .module)
        }
    }

    /// Reads the list; on failure what was shown stays and the error says so.
    public func load() async {
        if let rows = await actions.load() {
            self.rows = rows
            error = nil
        } else {
            error = String(localized: "Devices couldn't be loaded. Check your connection and try again.", bundle: .module)
        }
        canSignOut = await actions.canSignOut()
        if !canSignOut { await accountPage?.load() }
        loaded = true
    }

    /// "Active now" for the current device, otherwise when the server last heard from the device.
    func detail(_ row: DevicesSettingsActions.Row, now: Date = .now) -> String {
        if row.isCurrent { return String(localized: "This device", bundle: .module) }
        guard let lastSeen = row.lastSeen else { return String(localized: "Last active unknown", bundle: .module) }
        let relative = lastSeen.formatted(.relative(presentation: .named, unitsStyle: .wide))
        return String(localized: "Last active \(relative)", bundle: .module)
    }
}

struct DevicesSettingsView: View {
    @State private var model: DevicesSettingsModel
    @State private var password = ""

    init(actions: DevicesSettingsActions) { _model = State(initialValue: DevicesSettingsModel(actions: actions)) }

    var body: some View {
        Group {
            if !model.loaded {
                LoadingState(.rows(count: 3))
                    .padding(.horizontal, HaloSpacing.l)
            } else if model.rows.isEmpty, let error = model.error {
                ErrorState(title: String(localized: "Couldn't load devices", bundle: .module), message: error) {
                    Task { await model.load() }
                }
            } else if model.rows.isEmpty {
                EmptyState(
                    icon: "iphone",
                    title: String(localized: "No devices", bundle: .module),
                    message: String(localized: "Active devices for your account appear here.", bundle: .module)
                )
            } else {
                List {
                    if let error = model.error {
                        Section {
                            ErrorState(layout: .inline, title: String(localized: "Couldn't update devices", bundle: .module), message: error) {
                                Task { await model.load() }
                            }
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                        }
                    }
                    Section {
                        ForEach(model.rows) { row in
                            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                                Text(row.name)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textPrimary)
                                Text(model.detail(row))
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(row.isCurrent ? HaloColor.success : HaloColor.textSecondary)
                            }
                            .swipeActions {
                                if model.canSignOut, !row.isCurrent {
                                    Button(String(localized: "Sign out", bundle: .module), role: .destructive) { model.pendingSignOut = [row.id] }
                                        .disabled(model.isSigningOut)
                                } else if model.offersAccountPage {
                                    Button(String(localized: "Manage", bundle: .module)) { Task { await model.openAccountPage(device: row.id) } }
                                        .disabled(model.accountPage?.isOpen == true)
                                        .tint(HaloColor.accent)
                                }
                            }
                            .contextMenu {
                                if model.canSignOut, !row.isCurrent {
                                    Button(String(localized: "Sign out", bundle: .module), systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                                        model.pendingSignOut = [row.id]
                                    }
                                    .disabled(model.isSigningOut)
                                } else if model.offersAccountPage {
                                    Button(String(localized: "Manage on account page", bundle: .module), systemImage: "arrow.up.right") {
                                        Task { await model.openAccountPage(device: row.id) }
                                    }
                                    .disabled(model.accountPage?.isOpen == true)
                                }
                            }
                            .accessibilityAction(named: String(localized: "Sign out", bundle: .module)) {
                                if model.canSignOut, !row.isCurrent, !model.isSigningOut {
                                    model.pendingSignOut = [row.id]
                                }
                            }
                        }
                    } footer: {
                        Text(model.canSignOut
                             ? String(localized: "Every place this account is signed in. Swipe a device to sign it out.", bundle: .module)
                             : String(localized: "Every place this account is signed in. To sign a device out, use your account page.", bundle: .module))
                    }
                    if model.offersAccountPage, let accountPage = model.accountPage {
                        Section {
                            AccountPageButton(title: String(localized: "Manage devices", bundle: .module), model: accountPage) {
                                await model.openAccountPage()
                            }
                            .accessibilityIdentifier("manage-devices")
                        }
                    }
                    if model.canSignOut, !model.others.isEmpty {
                        Section {
                            Button(role: .destructive) {
                                model.pendingSignOut = model.others.map(\.id)
                            } label: {
                                HStack {
                                    Text(model.isSigningOut ? String(localized: "Signing out…", bundle: .module) : String(localized: "Sign out all other devices", bundle: .module))
                                    if model.isSigningOut {
                                        Spacer()
                                        ProgressView().controlSize(.small)
                                    }
                                }
                            }
                            .disabled(model.isSigningOut)
                        }
                    }
                }
            }
        }
        .haloLoadingFade(!model.loaded)
        .alert(
            model.pendingSignOut?.count == 1
                ? String(localized: "Sign out this device?", bundle: .module)
                : String(localized: "Sign out these devices?", bundle: .module),
            isPresented: Binding(
            get: { model.pendingSignOut != nil }, set: { if !$0 { model.pendingSignOut = nil; password = "" } })) {
            SecureField(String(localized: "Account password", bundle: .module), text: $password)
            Button(String(localized: "Sign out", bundle: .module), role: .destructive) {
                let typed = password, ids = model.pendingSignOut ?? []
                password = ""
                Task { await model.confirmSignOut(ids, password: typed) }
            }
            .disabled(password.isEmpty)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("They'll be signed out and their encrypted messages stay on this account. Enter your password to confirm.", bundle: .module)
        }
        .settingsSubpageChrome(title: String(localized: "Devices", bundle: .module))
        .refreshable { await model.load() }
        .task { await model.load() }
    }
}
