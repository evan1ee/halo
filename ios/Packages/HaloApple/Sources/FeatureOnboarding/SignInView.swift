#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// The screens of the sign-in flow; the root view shows the signed-in content itself.
public struct SignInView: View {
    private let model: AuthViewModel

    public init(model: AuthViewModel) { self.model = model }

    public var body: some View {
        ScrollView {
            SignInContent(model: model)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// The scrolled column of `SignInView`, also rendered by the visual regression suite (`ImageRenderer` skips `ScrollView`).
struct SignInContent: View {
    private enum Field { case server, username, password }
    @Bindable var model: AuthViewModel
    @FocusState private var focus: Field?
    @State private var showingAccountHelp = false
    @State private var registrationModel: RegistrationViewModel?
    @State private var qrModel: QRLinkViewModel?
    @State private var confirmingRestoreSignOut = false
    @State private var confirmingDamagedSignOut = false
    @State private var showingPassword = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: HaloSpacing.l) {
            Spacer(minLength: HaloSpacing.xl)
            HaloAppIconImage(size: 88)
                .accessibilityHidden(true)
            Text("Halo", bundle: .module).font(HaloTypography.largeTitle)
            switch model.screen {
            case .launching:
                ProgressView().padding(.top, HaloSpacing.s)
            case .signingOut:
                ProgressView().padding(.top, HaloSpacing.s)
                Text("Signing out…", bundle: .module)
                    .font(HaloTypography.subheadline)
                    .foregroundStyle(HaloColor.textSecondary)
            case .server, .credentials:
                form(isBusy: false)
            case .discovering, .authenticating:
                form(isBusy: true)
            case .restoreFailed:
                if model.storeIsDamaged {
                    // A way out that says what it costs, instead of a retry that can't work.
                    Text("Halo's saved data on this device is damaged.", bundle: .module)
                        .font(HaloTypography.headline).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: HaloSpacing.s) {
                        Label(String(localized: "Signing out and in again fixes it. Your account and your messages on the server are not touched.", bundle: .module), systemImage: "checkmark.circle")
                        Label(String(localized: "Lost on this device: drafts and anything not yet sent.", bundle: .module), systemImage: "square.and.pencil")
                        Label(String(localized: "Older encrypted messages need your recovery key, or another signed-in device, to read again.", bundle: .module), systemImage: "key")
                    }
                    .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary)
                    Button(role: .destructive) { confirmingDamagedSignOut = true } label: { Text("Sign out and start again", bundle: .module).frame(maxWidth: .infinity) }
                        .buttonStyle(.haloDestructive(.regular))
                        .accessibilityIdentifier("damaged-store-sign-out")
                    Button { Task { await model.retryRestore() } } label: {
                        Text("Try again", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloSecondary)
                } else {
                    Text("Your saved session couldn't be restored.", bundle: .module)
                        .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                    Button { Task { await model.retryRestore() } } label: { Text("Try again", bundle: .module).frame(maxWidth: .infinity) }
                        .buttonStyle(.haloPrimary)
                    Button(String(localized: "Sign out", bundle: .module), role: .destructive) { confirmingRestoreSignOut = true }
                        .buttonStyle(.haloDestructive(.regular))
                        .frame(minHeight: 44)
                }
            case .softLoggedOut:
                Text("Your session expired. Sign in again to continue.", bundle: .module)
                    .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                Text("Signing out to sign back in removes local drafts and unsent messages on this device. Your messages on the server stay safe.", bundle: .module)
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button { confirmingRestoreSignOut = true } label: { Text("Sign in again", bundle: .module).frame(maxWidth: .infinity) }
                    .buttonStyle(.haloPrimary)
            case .signedIn:
                EmptyView()
            }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(HaloColor.danger).font(HaloTypography.meta).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsForm { accountHelp }  // below the error, which belongs to the form
            Spacer(minLength: HaloSpacing.l)
        }
        .padding(.horizontal, HaloSpacing.xl)
        .frame(maxWidth: 520)  // a readable column on iPad
        .frame(maxWidth: .infinity)
        .onChange(of: model.screen) { old, screen in
            // Back from a refused password: the field to correct.
            if case .authenticating = old, case .credentials(_, true, _) = screen, model.errorMessage != nil { focus = .password }
        }
        .onChange(of: model.server) { Task { await model.serverEdited() } }
        .haloFeedback(.failure, trigger: model.errorMessage)
        .onChange(of: model.errorMessage) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .alert(String(localized: "Sign out?", bundle: .module), isPresented: $confirmingRestoreSignOut) {
            Button(String(localized: "Sign out", bundle: .module), role: .destructive) { Task { await model.signOut() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Drafts and unsent messages on this device will be removed.", bundle: .module)
        }
        .alert(String(localized: "Reset saved data?", bundle: .module), isPresented: $confirmingDamagedSignOut) {
            Button(String(localized: "Sign out and start again", bundle: .module), role: .destructive) { Task { await model.signOut() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Drafts and unsent messages on this device will be removed. Your account and messages on the server stay safe.", bundle: .module)
        }
        .sheet(isPresented: Binding(get: { registrationModel != nil }, set: { if !$0 { registrationModel = nil } })) {
            if let registrationModel {
                RegistrationView(model: registrationModel)
            }
        }
        .sheet(isPresented: Binding(get: { qrModel != nil }, set: { if !$0 { qrModel = nil } })) {
            if let qrModel { QRLinkView(model: qrModel) }
        }
        .onChange(of: model.screen) { _, screen in
            if screen == .signedIn {
                registrationModel = nil
                qrModel = nil
            }
        }
    }

    private var showsForm: Bool {
        switch model.screen {
        case .server, .discovering, .credentials, .authenticating: true
        default: false
        }
    }

    @ViewBuilder
    private func form(isBusy: Bool) -> some View {
        Text("Private messaging on Matrix", bundle: .module)
            .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        serverField(isBusy: isBusy)
        if model.showsPasswordFields {
            usernameField
            passwordField
            Button(action: signIn) {
                HStack(spacing: HaloSpacing.s) {
                    if isBusy { ProgressView().controlSize(.small) }
                    Text("Sign in", bundle: .module)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .disabled(!model.canSignIn || isBusy)
        }
        if model.canSignInWithBrowser {
            if model.showsPasswordFields {
                browserButton(isBusy: isBusy).buttonStyle(.haloSecondary)
            } else {
                browserButton(isBusy: isBusy).buttonStyle(.haloPrimary)
            }
        }
        qrSignInButton(isBusy: isBusy)
        if model.canCreateAccount {
            Button {
                focus = nil
                Task { registrationModel = await model.startRegistration() }
            } label: {
                Text("Create account", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloSecondary)
            .disabled(!model.canSubmitServer || isBusy)
            .accessibilityIdentifier("create-account")
        }
    }

    private func signIn() {
        guard model.canSignIn else { return }
        focus = nil
        Task { await model.signIn() }
    }

    private func browserButton(isBusy: Bool) -> some View {
        Button {
            focus = nil
            Task { await model.continueInBrowser() }
        } label: {
            Label(String(localized: "Continue with browser", bundle: .module), systemImage: "safari").frame(maxWidth: .infinity)
        }
        .disabled(!model.canSubmitServer || isBusy)
        .accessibilityIdentifier("oidc-sign-in")
    }

    private func serverField(isBusy: Bool) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Label(String(localized: "Homeserver", bundle: .module), systemImage: "server.rack")
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .accessibilityHidden(true)
            TextField(text: $model.server, prompt: Text(verbatim: "https://example.org")) {
                Text("Homeserver", bundle: .module)
            }
            .plainInput(.URL)
            .signInField()
            .disabled(isBusy)
            .focused($focus, equals: .server)
            .submitLabel(.next)
            .onSubmit {
                focus = .username
                if model.canSubmitServer { Task { await model.submitServer() } }
            }
            .accessibilityHint(String(localized: "Or just your server, like example.org.", bundle: .module))
            .accessibilityIdentifier("server-field")
            HStack(spacing: HaloSpacing.s) {
                serverChip("matrix.org", server: AuthViewModel.defaultServer)
                #if DEBUG
                // The developer's own machine: nothing answers there on a customer's phone.
                serverChip("Local Synapse (:8008)", server: "http://127.0.0.1:8008")  // l10n:exempt: debug builds only
                #endif
            }
            .disabled(isBusy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func serverChip(_ name: String, server: String) -> some View {
        Button { model.server = server } label: {
            Text(verbatim: name)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.xs)
                .background(HaloColor.bgSecondary, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .accessibilityLabel(String(localized: "Use \(name)", bundle: .module))
    }

    private var usernameField: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            fieldTitle(Text("Username or Matrix ID", bundle: .module))
            TextField(text: $model.username, prompt: Text(verbatim: "@alice:example.org")) {
                Text("Username or Matrix ID", bundle: .module)
            }
            .plainInput(.username)
            .signInField()
            .focused($focus, equals: .username)
            .submitLabel(.next)
            .onSubmit { focus = .password }
            .accessibilityIdentifier("username-field")
        }
        .disabled(isAuthenticating)
    }

    private var isAuthenticating: Bool {
        if case .authenticating = model.screen { true } else { false }
    }

    private func fieldTitle(_ title: Text) -> some View {
        title
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.textSecondary)
            .accessibilityHidden(true)
    }

    private var passwordField: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            fieldTitle(Text("Password", bundle: .module))
            HStack(spacing: HaloSpacing.xs) {
                Group {
                    if showingPassword {
                        TextField(String(localized: "Password", bundle: .module), text: $model.password)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                    } else {
                        SecureField(String(localized: "Password", bundle: .module), text: $model.password)
                    }
                }
                .plainInput(.password)
                .font(HaloTypography.body)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit(signIn)
                Button {
                    showingPassword.toggle()
                } label: {
                    Image(systemName: showingPassword ? "eye.slash" : "eye")
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(showingPassword ? String(localized: "Hide password", bundle: .module) : String(localized: "Show password", bundle: .module))
            }
            .padding(.leading, HaloSpacing.m)
            .padding(.trailing, HaloSpacing.xs)
            .padding(.vertical, HaloSpacing.xxs)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .signInFieldBorder()
        }
        .disabled(isAuthenticating)
    }

    @ViewBuilder
    private func qrSignInButton(isBusy: Bool) -> some View {
        if model.canSignInWithQR {
            Button {
                focus = nil
                qrModel = model.makeQRSignInViewModel()
            } label: {
                Label(String(localized: "Sign in with QR code", bundle: .module), systemImage: "qrcode").frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloSecondary)
            .disabled(isBusy)
            .accessibilityIdentifier("qr-sign-in")
        } else if model.explainsMissingQR {
            Text("QR code sign-in works only on servers that use Matrix Authentication Service (MAS) with QR sign-in turned on.", bundle: .module)
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("qr-server-note")
        }
    }

    /// The way forward without an account: accounts are made with a provider, outside Halo.
    private var accountHelp: some View {
        VStack(spacing: HaloSpacing.s) {
            Button {
                HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { showingAccountHelp.toggle() }
            } label: {
                Text("I don't have an account", bundle: .module)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .accessibilityValue(showingAccountHelp ? String(localized: "Expanded", bundle: .module) : String(localized: "Collapsed", bundle: .module))
            if showingAccountHelp {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text("You get a Matrix account from a provider, much like an email address. Enter a server above to create an account if that server supports it, or choose a provider from the list below.", bundle: .module)
                        .foregroundStyle(HaloColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = AuthViewModel.providerListURL {
                        Link(destination: url) {
                            Label(String(localized: "See public providers", bundle: .module), systemImage: "arrow.up.right.square")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier("provider-list")
                        Text("The list is a community website that Halo doesn't run.", bundle: .module)
                            .foregroundStyle(HaloColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(HaloTypography.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(HaloTypography.meta)
        .onChange(of: showingAccountHelp) { _, shown in
            if shown { focus = nil }  // the keyboard would cover what just opened
        }
    }
}

private enum InputKind { case URL, username, password }

private extension View {
    func signInField() -> some View {
        font(HaloTypography.body)
            .padding(HaloSpacing.m)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .signInFieldBorder()
    }

    func signInFieldBorder() -> some View {
        overlay {
            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.2), lineWidth: 1)
        }
        .haloContrastBorder(cornerRadius: HaloRadius.medium)
    }

    /// No auto-capitalisation or autocorrection; autofill hint. iOS only (the package also builds on macOS for tests).
    @ViewBuilder func plainInput(_ kind: InputKind) -> some View {
        #if os(iOS)
        switch kind {
        case .URL: textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).textContentType(.URL)
        case .username: textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
        case .password: textContentType(.password)
        }
        #else
        self
        #endif
    }
}
#endif
