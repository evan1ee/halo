import HaloDesignSystem
import SwiftUI

/// What Settings → Security needs to reset the end-to-end identity.
public struct IdentityResetActions: Sendable {
    public enum Need: Sendable, Equatable {
        case nothing
        case password
        /// The account's web page, where the person approves the reset.
        case browser(URL)
    }

    public let prepare: @MainActor @Sendable () async -> Result<Need, SettingsMessage>
    /// Resets and returns the new recovery key.
    public let reset: @MainActor @Sendable (_ password: String?) async -> Result<String, SettingsMessage>
    public let cancel: @MainActor @Sendable () async -> Void

    public init(
        prepare: @escaping @MainActor @Sendable () async -> Result<Need, SettingsMessage>,
        reset: @escaping @MainActor @Sendable (_ password: String?) async -> Result<String, SettingsMessage>,
        cancel: @escaping @MainActor @Sendable () async -> Void
    ) {
        self.prepare = prepare
        self.reset = reset
        self.cancel = cancel
    }
}

/// "Lost your recovery key?": says plainly what is lost and what stays, then resets.
struct IdentityResetSheet: View {
    let actions: IdentityResetActions
    /// Called with the new recovery key once the reset is done.
    let finished: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var need: IdentityResetActions.Need?
    @State private var password = ""
    @State private var isWorking = false
    @State private var message: String?
    @State private var approvalOpened = false
    @State private var completed = false
    @State private var showingPassword = false

    var body: some View {
        NavigationStack {
            HaloGroupedForm {
                Section {
                    Text("Use this only if you have lost your recovery key and have no other device that is signed in to this account.", bundle: .module)
                }
                Section(String(localized: "What you lose", bundle: .module)) {
                    Label(String(localized: "Messages that only your old key backup held can't be restored on any device. Messages already on a device that can read them stay.", bundle: .module), systemImage: "clock.arrow.circlepath")
                    Label(String(localized: "Your contacts will see that your security identity changed, and may need to accept it. Anyone who had verified you will have to verify you again.", bundle: .module), systemImage: "person.2")
                    Label(String(localized: "Your other signed-in devices become unverified.", bundle: .module), systemImage: "iphone.slash")
                }
                Section(String(localized: "What stays", bundle: .module)) {
                    Label(String(localized: "Your account, chats and contacts.", bundle: .module), systemImage: "checkmark.circle")
                    Label(String(localized: "This device becomes verified and gets a new recovery key, which you save right after.", bundle: .module), systemImage: "key")
                }
                if let need { requirement(need) } else {
                    Section {
                        Button {
                            Task { await prepare() }
                        } label: {
                            HStack {
                                Text("Continue", bundle: .module)
                                if isWorking {
                                    Spacer()
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .disabled(isWorking)
                        .accessibilityIdentifier("identity-reset-continue")
                    }
                }
                if let message {
                    Section { Text(message).foregroundStyle(HaloColor.danger).accessibilityIdentifier("identity-reset-message") }
                }
            }
            .navigationTitle(String(localized: "Reset encryption keys", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { Task { await actions.cancel(); dismiss() } } } }
            .disabled(isWorking)
            .interactiveDismissDisabled(isWorking)
            .onDisappear {
                if !completed {
                    Task { await actions.cancel() }
                }
            }
        }
    }

    @ViewBuilder private func requirement(_ need: IdentityResetActions.Need) -> some View {
        switch need {
        case .nothing:
            Section { Text("This account has no encryption keys yet, so there is nothing to reset.", bundle: .module) }
        case .password:
            Section(String(localized: "Your account password", bundle: .module)) {
                HStack(spacing: HaloSpacing.xs) {
                    Group {
                        if showingPassword {
                            TextField(String(localized: "Password", bundle: .module), text: $password)
                        } else {
                            SecureField(String(localized: "Password", bundle: .module), text: $password)
                        }
                    }
                    .textContentType(.password)
                    .submitLabel(.done)
                    .onSubmit { if !password.isEmpty { Task { await reset() } } }
                    .accessibilityIdentifier("identity-reset-password")
                    Button { showingPassword.toggle() } label: {
                        Image(systemName: showingPassword ? "eye.slash" : "eye")
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityLabel(showingPassword ? String(localized: "Hide password", bundle: .module) : String(localized: "Show password", bundle: .module))
                }
                resetButton
            }
        case .browser(let url):
            Section {
                Button(String(localized: "Open the approval page", bundle: .module)) { approvalOpened = true; openURL(url) }
                    .accessibilityIdentifier("identity-reset-open")
                if approvalOpened {
                    Text("After approving in your browser, return to Halo and tap below.", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    resetButton
                }
            } header: {
                Text("Approve on your account page", bundle: .module)
            }
        }
    }

    private var resetButton: some View {
        Button(isWorking ? String(localized: "Resetting…", bundle: .module) : String(localized: "Reset identity and create a new key", bundle: .module), role: .destructive) { Task { await reset() } }
            .disabled(isWorking || (need == .password && password.isEmpty))
            .accessibilityIdentifier("identity-reset-confirm")
    }

    private func prepare() async {
        isWorking = true
        defer { isWorking = false }
        switch await actions.prepare() {
        case .success(let need): self.need = need; message = nil
        case .failure(let failure): message = failure.text
        }
    }

    private func reset() async {
        isWorking = true
        defer { isWorking = false }
        switch await actions.reset(need == .password ? password : nil) {
        case .success(let key): completed = true; password = ""; finished(key)
        case .failure(let failure): message = failure.text
        }
    }
}
