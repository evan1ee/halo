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
        public let trust: DeviceTrust
        public init(id: String, name: String, lastSeen: Date?, isCurrent: Bool, trust: DeviceTrust = .unknown) {
            self.id = id
            self.name = name
            self.lastSeen = lastSeen
            self.isCurrent = isCurrent
            self.trust = trust
        }
    }

    /// The account's sessions, or `nil` when they couldn't be read.
    public let load: @Sendable () async -> [Row]?

    /// Whether the app can sign other sessions out itself.
    public let canSignOut: @Sendable () async -> Bool
    /// Signs these sessions out; `nil` on success, otherwise what went wrong.
    public let signOut: @Sendable (_ ids: [String], _ password: String) async -> SignOutFailure?
    /// Renames a device; `nil` on success, otherwise what went wrong.
    public let rename: (@Sendable (_ id: String, _ displayName: String) async -> RenameFailure?)?

    public enum SignOutFailure: Sendable, Equatable { case wrongPassword, failed }
    public enum RenameFailure: Sendable, Equatable { case invalidName, forbidden, failed }

    /// The account's website, where devices are signed out when Halo can't do it.
    public let accountPage: AccountPageActions?
    /// Presents interactive verification (`RecoveryView`).
    public let makeVerifyView: (@MainActor () -> AnyView)?
    /// Starts SAS verification when verifying another unverified device from a verified current device.
    public let startOtherDeviceVerification: (@MainActor () async -> Void)?

    /// Whether the account's server can sign a new device in with a QR code.
    public let canLink: @Sendable () async -> Bool
    /// Presents that sign-in (`QRLinkView`).
    public let makeLinkView: (@MainActor () -> AnyView)?

    public init(
        load: @escaping @Sendable () async -> [Row]?,
        canSignOut: @escaping @Sendable () async -> Bool = { false },
        signOut: @escaping @Sendable (_ ids: [String], _ password: String) async -> SignOutFailure? = { _, _ in .failed },
        rename: (@Sendable (_ id: String, _ displayName: String) async -> RenameFailure?)? = nil,
        accountPage: AccountPageActions? = nil,
        makeVerifyView: (@MainActor () -> AnyView)? = nil,
        startOtherDeviceVerification: (@MainActor () async -> Void)? = nil,
        canLink: @escaping @Sendable () async -> Bool = { false },
        makeLinkView: (@MainActor () -> AnyView)? = nil
    ) {
        self.accountPage = accountPage
        self.load = load
        self.canSignOut = canSignOut
        self.signOut = signOut
        self.rename = rename
        self.makeVerifyView = makeVerifyView
        self.startOtherDeviceVerification = startOtherDeviceVerification
        self.canLink = canLink
        self.makeLinkView = makeLinkView
    }
}

@MainActor @Observable
public final class DevicesSettingsModel {
    public private(set) var rows: [DevicesSettingsActions.Row] = []
    public private(set) var loaded = false
    public private(set) var error: String?
    public private(set) var canSignOut = false
    public private(set) var canLink = false
    /// The server doesn't offer linking (or couldn't be asked): the screen says what it needs.
    public private(set) var explainsLinking = false
    /// The sessions the person is about to sign out, until they confirm with the password or cancel.
    public var pendingSignOut: [String]?
    public private(set) var isSigningOut = false
    /// The device currently being renamed in the alert.
    public var pendingRename: DevicesSettingsActions.Row?
    public private(set) var renamingDeviceID: String?
    /// The page that lists the account's devices.
    let accountPage: AccountPageModel?
    private let actions: DevicesSettingsActions

    public init(actions: DevicesSettingsActions) {
        self.actions = actions
        accountPage = actions.accountPage.map { AccountPageModel(page: .devices, actions: $0) }
    }

    public var canRename: Bool { actions.rename != nil }
    public var currentDeviceIsVerified: Bool { rows.first(where: \.isCurrent)?.trust == .verified }

    /// Whether Halo can start verification for this row directly.
    public func canVerify(_ row: DevicesSettingsActions.Row) -> Bool {
        guard row.trust == .unverified, actions.makeVerifyView != nil else { return false }
        if row.isCurrent { return true }
        return currentDeviceIsVerified && actions.startOtherDeviceVerification != nil
    }

    public func makeVerifyView() -> AnyView? { actions.makeVerifyView?() }
    public func makeLinkView() -> AnyView? { actions.makeLinkView?() }

    public func startVerification(for row: DevicesSettingsActions.Row) async {
        guard canVerify(row) else { return }
        if !row.isCurrent {
            await actions.startOtherDeviceVerification?()
        }
    }

    /// Whether devices are signed out on the account's website, and the server says where that is.
    var offersAccountPage: Bool { !canSignOut && accountPage?.isAvailable == true }

    /// Shows the website's list of devices, or one device's page, and reads the list again once the person is back.
    func openAccountPage(device id: String? = nil) async {
        guard let accountPage, await accountPage.open(id.map(AccountPage.device)) else { return }
        await load()
    }

    public var others: [DevicesSettingsActions.Row] { rows.filter { !$0.isCurrent } }

    /// Renames one device after validating the new name locally.
    public func confirmRename(_ id: String, displayName: String) async {
        guard let rename = actions.rename, renamingDeviceID == nil else { return }
        let validated: String
        do {
            validated = try SessionDevice.validatedDisplayName(displayName)
        } catch {
            self.error = String(localized: "Enter a device name up to 255 characters.", bundle: .module)
            return
        }
        renamingDeviceID = id
        defer { renamingDeviceID = nil }
        switch await rename(id, validated) {
        case nil:
            error = nil
            await load()
        case .invalidName?:
            error = String(localized: "Enter a device name up to 255 characters.", bundle: .module)
        case .forbidden?:
            error = offersAccountPage
                ? String(localized: "This device can't be renamed here. Manage it on your account page.", bundle: .module)
                : String(localized: "You don't have permission to rename this device.", bundle: .module)
        case .failed?:
            error = String(localized: "That device couldn't be renamed. Check your connection and try again.", bundle: .module)
        }
    }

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
        // After the list shows: the first time, the server is asked.
        if actions.makeLinkView != nil {
            canLink = await actions.canLink()
            explainsLinking = !canLink
        }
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
    @State private var renameText = ""
    @State private var verifying = false
    @State private var linking = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(actions: DevicesSettingsActions) { _model = State(initialValue: DevicesSettingsModel(actions: actions)) }

    private var canSaveRename: Bool {
        guard let pending = model.pendingRename else { return false }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        return (try? SessionDevice.validatedDisplayName(trimmed)) != nil && trimmed != pending.name
    }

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
                HaloGroupedList {
                    if let error = model.error {
                        Section {
                            ErrorState(layout: .inline, title: String(localized: "Couldn't update devices", bundle: .module), message: error) {
                                Task { await model.load() }
                            }
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                        }
                    }
                    if model.canLink {
                        Section {
                            Button { linking = true } label: { Label(String(localized: "Link a device", bundle: .module), systemImage: "qrcode") }
                                .accessibilityIdentifier("link-device")
                        } footer: {
                            Text("Sign in on a new device with a QR code, without your password or recovery key.", bundle: .module)
                        }
                    }
                    if model.explainsLinking {
                        Section {} footer: {
                            Text("Linking with a QR code works only on servers that use Matrix Authentication Service (MAS) with QR sign-in turned on.", bundle: .module)
                                .accessibilityIdentifier("link-server-note")
                        }
                    }
                    Section {
                        ForEach(model.rows) { row in
                            deviceRow(row)
                                .swipeActions(edge: .leading) {
                                    if model.canVerify(row) {
                                        Button(String(localized: "Verify", bundle: .module)) {
                                            verifying = true
                                            if !row.isCurrent { Task { await model.startVerification(for: row) } }
                                        }
                                        .tint(HaloColor.success)
                                    }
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
                                    if model.canRename {
                                        Button(String(localized: "Rename", bundle: .module)) {
                                            renameText = row.name
                                            model.pendingRename = row
                                        }
                                        .disabled(model.renamingDeviceID != nil)
                                        .tint(HaloColor.accent)
                                    }
                                }
                                .contextMenu {
                                    if model.canVerify(row) {
                                        Button(String(localized: "Verify", bundle: .module), systemImage: "checkmark.shield") {
                                            verifying = true
                                            if !row.isCurrent { Task { await model.startVerification(for: row) } }
                                        }
                                    }
                                    if model.canRename {
                                        Button(String(localized: "Rename", bundle: .module), systemImage: "pencil") {
                                            renameText = row.name
                                            model.pendingRename = row
                                        }
                                        .disabled(model.renamingDeviceID != nil)
                                    }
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
                                .accessibilityAction(named: String(localized: "Verify", bundle: .module)) {
                                    if model.canVerify(row) {
                                        verifying = true
                                        if !row.isCurrent { Task { await model.startVerification(for: row) } }
                                    }
                                }
                                .accessibilityAction(named: String(localized: "Rename", bundle: .module)) {
                                    if model.canRename, model.renamingDeviceID == nil {
                                        renameText = row.name
                                        model.pendingRename = row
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
            String(localized: "Rename device", bundle: .module),
            isPresented: Binding(
                get: { model.pendingRename != nil },
                set: { if !$0 { model.pendingRename = nil; renameText = "" } })) {
            TextField(String(localized: "Device name", bundle: .module), text: $renameText)
            Button(String(localized: "Save", bundle: .module)) {
                guard let target = model.pendingRename else { return }
                let submitted = renameText
                model.pendingRename = nil
                renameText = ""
                Task { await model.confirmRename(target.id, displayName: submitted) }
            }
            .disabled(!canSaveRename)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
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
        .sheet(isPresented: $verifying, onDismiss: { Task { await model.load() } }) {
            model.makeVerifyView()
        }
        .sheet(isPresented: $linking, onDismiss: { Task { await model.load() } }) {
            model.makeLinkView()
        }
        .settingsSubpageChrome(title: String(localized: "Devices", bundle: .module))
        .refreshable { await model.load() }
        .task { await model.load() }
    }

    @ViewBuilder
    private func deviceRow(_ row: DevicesSettingsActions.Row) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            if dynamicTypeSize.isAccessibilitySize {
                Text(row.name)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                HStack(spacing: HaloSpacing.xs) {
                    trustPill(for: row.trust)
                    if model.renamingDeviceID == row.id {
                        ProgressView().controlSize(.small)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: HaloSpacing.xs) {
                    Text(row.name)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                    if model.renamingDeviceID == row.id {
                        ProgressView().controlSize(.small)
                    }
                    Spacer(minLength: HaloSpacing.xs)
                    trustPill(for: row.trust)
                }
            }
            Text(model.detail(row))
                .font(HaloTypography.caption)
                .foregroundStyle(row.isCurrent ? HaloColor.success : HaloColor.textSecondary)
        }
    }

    @ViewBuilder
    private func trustPill(for trust: DeviceTrust) -> some View {
        switch trust {
        case .verified:
            HaloStatusPill(String(localized: "Verified", bundle: .module), systemImage: "checkmark.shield.fill", tone: .teal)
        case .unverified:
            HaloStatusPill(String(localized: "Unverified", bundle: .module), systemImage: "exclamationmark.shield", tone: .orange)
        case .unknown:
            EmptyView()
        }
    }
}
