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
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(HaloTypography.largeTitle)
                .imageScale(.large)
                .foregroundStyle(HaloColor.accent)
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
            case .discovering:
                serverContent(isBusy: true)
            case .server:
                serverContent(isBusy: false)
            case .credentials(let host, let supportsPassword, let supportsOIDC):
                credentialsContent(host: host, supportsPassword: supportsPassword, supportsOIDC: supportsOIDC, isBusy: false)
            case .authenticating(let host, let supportsPassword, let supportsOIDC):
                credentialsContent(host: host, supportsPassword: supportsPassword, supportsOIDC: supportsOIDC, isBusy: true)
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
            if model.screen == .server { accountHelp }  // below the error, which belongs to Continue
            Spacer(minLength: HaloSpacing.l)
        }
        .padding(.horizontal, HaloSpacing.xl)
        .frame(maxWidth: 520)  // a readable column on iPad
        .frame(maxWidth: .infinity)
        .onChange(of: model.screen, initial: true) { _, screen in
            switch screen {
            case .server: focus = .server
            case .credentials(_, let supportsPassword, _): focus = !supportsPassword ? nil : model.username.isEmpty ? .username : .password
            default: focus = nil
            }
        }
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

    @ViewBuilder
    private func serverContent(isBusy: Bool) -> some View {
        Text("Private messaging on Matrix", bundle: .module)
            .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text("Your Matrix address", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .accessibilityHidden(true)
            TextField(text: $model.server, prompt: Text(verbatim: "@you:example.org")) {
                Text("Your Matrix address", bundle: .module)
            }
            .plainInput(.URL)
            .font(HaloTypography.body)
            .padding(HaloSpacing.m)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            .disabled(isBusy)
            .focused($focus, equals: .server)
            .submitLabel(.continue)
            .onSubmit { if model.canSubmitServer { Task { await model.submitServer() } } }
            .accessibilityLabel(String(localized: "Your Matrix address", bundle: .module))
            .accessibilityHint(String(localized: "Or just your server, like example.org.", bundle: .module))
            .accessibilityIdentifier("server-field")
            Text("Or just your server, like example.org.", bundle: .module)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Button { Task { await model.submitServer() } } label: {
            HStack(spacing: HaloSpacing.s) {
                if isBusy { ProgressView().controlSize(.small) }
                Text("Continue", bundle: .module)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloPrimary)
        .disabled(!model.canSubmitServer || isBusy)
        qrSignInButton(isBusy: isBusy)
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

    @ViewBuilder
    private func credentialsContent(host: String, supportsPassword: Bool, supportsOIDC: Bool, isBusy: Bool) -> some View {
        Text("Sign in to \(host)", bundle: .module).font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary)
        if supportsOIDC {
            Button { Task { await model.signInWithOIDC() } } label: {
                Label(String(localized: "Continue with browser", bundle: .module), systemImage: "safari").frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .disabled(isBusy)
            .accessibilityIdentifier("oidc-sign-in")
            if supportsPassword {
                Divider().padding(.vertical, HaloSpacing.xs)
            }
        }
        if supportsPassword {
            TextField(String(localized: "Username", bundle: .module), text: $model.username)
                .plainInput(.username)
                .font(HaloTypography.body)
                .padding(HaloSpacing.m)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .haloContrastBorder(cornerRadius: HaloRadius.medium)
                .disabled(isBusy)
                .focused($focus, equals: .username)
                .submitLabel(.next)
                .onSubmit { focus = .password }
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
                .disabled(isBusy)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit { if model.canSubmitCredentials { Task { await model.submitCredentials() } } }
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
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            Button { Task { await model.submitCredentials() } } label: {
                HStack(spacing: HaloSpacing.s) {
                    if isBusy { ProgressView().controlSize(.small) }
                    Text("Sign in", bundle: .module)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .disabled(!model.canSubmitCredentials || isBusy)
        }
        qrSignInButton(isBusy: isBusy)
        if model.canCreateAccount {
            Button {
                registrationModel = model.makeRegistrationViewModel()
            } label: {
                Text("Create account", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloSecondary)
            .disabled(isBusy)
            .accessibilityIdentifier("create-account")
        }
        Button(String(localized: "Change server", bundle: .module)) { Task { await model.changeServer() } }
            .frame(minHeight: 44)
            .disabled(isBusy)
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
    /// No auto-capitalisation or autocorrection; autofill hint. iOS only (the package also builds on macOS for tests).
    @ViewBuilder func plainInput(_ kind: InputKind) -> some View {
        #if os(iOS)
        switch kind {
        case .URL: textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress).textContentType(.URL)
        case .username: textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
        case .password: textContentType(.password)
        }
        #else
        self
        #endif
    }
}
#endif
