#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Sheet guiding account creation via password/UIAA or OIDC, with honest fallbacks for unsupported server stages.
public struct RegistrationView: View {
    @Bindable var model: RegistrationViewModel
    @Environment(\.dismiss) private var dismiss

    public init(model: RegistrationViewModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    content
                    if let errorMessage = model.errorMessage {
                        Text(errorMessage)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(HaloSpacing.xl)
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "Create account", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) {
                        model.resetSensitiveFields()
                        dismiss()
                    }
                }
            }
        }
        .task { await model.start() }
        .onChange(of: model.phase) { _, phase in
            if phase == .completed { dismiss() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .probing, .submitting:
            VStack(spacing: HaloSpacing.m) {
                ProgressView()
                Text(
                    model.phase == .probing
                        ? String(localized: "Checking what \(model.host) supports…", bundle: .module)
                        : String(localized: "Creating your account…", bundle: .module)
                )
                .font(HaloTypography.subheadline)
                .foregroundStyle(HaloColor.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, HaloSpacing.xl)

        case .credentials:
            credentialsForm

        case .stage(let stage):
            stageView(stage)

        case .oidcReady:
            Text("Create an account on \(model.host) in the browser.", bundle: .module)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textSecondary)
            Button {
                Task {
                    await model.startOIDCRegistration()
                    dismiss()
                }
            } label: {
                Label(String(localized: "Continue in browser", bundle: .module), systemImage: "safari")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)

        case .externalBrowser(let url):
            Text("\(model.host) creates new accounts on its website. Create one there, then return to Halo to sign in.", bundle: .module)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textSecondary)
            Link(destination: url) {
                Label(String(localized: "Open website", bundle: .module), systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)

        case .unsupportedStages(let stages, let fallbackURL):
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                Text("Halo can't finish sign-up on \(model.host) directly.", bundle: .module)
                    .font(HaloTypography.headline)
                Text(unsupportedExplanation(stages))
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                if let fallbackURL {
                    Link(destination: fallbackURL) {
                        Label(String(localized: "Open website", bundle: .module), systemImage: "arrow.up.right.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloPrimary)
                }
            }

        case .disabled:
            Text("\(model.host) isn't accepting new accounts right now.", bundle: .module)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textSecondary)

        case .failed(let message):
            Text(message)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.danger)
            Button {
                Task { await model.start() }
            } label: {
                Text("Try again", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloSecondary)

        case .completed:
            EmptyView()
        }
    }

    private var credentialsForm: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            Text("Create an account on \(model.host)", bundle: .module)
                .font(HaloTypography.subheadline)
                .foregroundStyle(HaloColor.textSecondary)

            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Username", bundle: .module)
                    .font(HaloTypography.captionEmphasis)
                HStack(spacing: HaloSpacing.s) {
                    TextField(String(localized: "Username", bundle: .module), text: $model.username)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .textContentType(.username)
                        #endif
                        .autocorrectionDisabled()
                        .font(HaloTypography.body)
                        .padding(HaloSpacing.m)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .haloContrastBorder(cornerRadius: HaloRadius.medium)
                    Button(String(localized: "Check", bundle: .module)) {
                        Task { await model.checkUsernameAvailability() }
                    }
                    .buttonStyle(.haloSecondary)
                    .disabled(model.trimmedUsername.isEmpty || model.isCheckingUsername)
                }
                if let label = usernameStatusLabel {
                    Text(label)
                        .font(HaloTypography.caption)
                        .foregroundStyle(model.usernameStatus == .available ? HaloColor.textSecondary : HaloColor.danger)
                }
            }

            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Password", bundle: .module)
                    .font(HaloTypography.captionEmphasis)
                SecureField(String(localized: "Password", bundle: .module), text: $model.password)
                    #if os(iOS)
                    .textContentType(.newPassword)
                    #endif
                    .font(HaloTypography.body)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.medium)
                SecureField(String(localized: "Confirm password", bundle: .module), text: $model.confirmPassword)
                    #if os(iOS)
                    .textContentType(.newPassword)
                    #endif
                    .font(HaloTypography.body)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.medium)
                Text("Use at least \(RegistrationFlowPolicy.minimumPasswordLength) characters.", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }

            Button {
                Task { await model.continueFromCredentials() }
            } label: {
                Text("Continue", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .disabled(!model.canContinueFromCredentials)
        }
    }

    @ViewBuilder
    private func stageView(_ stage: RegistrationStage) -> some View {
        switch stage {
        case .dummy:
            Button {
                Task { await model.continueFromCredentials() }
            } label: {
                Text("Create account", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)

        case .registrationToken:
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                Text("\(model.host) requires a registration token.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                TextField(String(localized: "Registration token", bundle: .module), text: $model.registrationToken)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .font(HaloTypography.body)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.medium)
                if model.tokenCheckPassed == true {
                    Text("Token accepted.", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Button {
                    Task { await model.checkRegistrationToken() }
                } label: {
                    Text("Verify token", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloSecondary)
                .disabled(model.registrationToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isWorking)
                Button {
                    Task { await model.submitRegistrationToken() }
                } label: {
                    Text("Continue", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloPrimary)
                .disabled(model.registrationToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isWorking)
            }

        case .terms:
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                Text("Review and accept the server terms to continue.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                ForEach(model.termsDocuments) { doc in
                    Link(destination: doc.url) {
                        HStack {
                            Text(doc.name)
                                .font(HaloTypography.body)
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                        }
                        .padding(HaloSpacing.m)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    }
                }
                Toggle(String(localized: "I accept these terms", bundle: .module), isOn: $model.acceptedTerms)
                    .font(HaloTypography.body)
                Button {
                    Task { await model.submitTerms() }
                } label: {
                    Text("Continue", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloPrimary)
                .disabled(!model.acceptedTerms || model.isWorking)
            }

        case .emailIdentity:
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                Text("Verify an email address to finish creating your account.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                TextField(String(localized: "Email address", bundle: .module), text: $model.email)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    #endif
                    .autocorrectionDisabled()
                    .font(HaloTypography.body)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.medium)
                Button {
                    Task { await model.sendEmailVerification() }
                } label: {
                    Text(
                        model.emailTokenSent
                            ? String(localized: "Resend verification email", bundle: .module)
                            : String(localized: "Send verification email", bundle: .module)
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloSecondary)
                .disabled(model.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isWorking)
                if model.emailTokenSent {
                    Text("Open the link in your email, then tap the button below.", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                    Button {
                        Task { await model.confirmEmailVerification() }
                    } label: {
                        Text("I've confirmed my email", bundle: .module)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloPrimary)
                    .disabled(model.isWorking)
                }
            }

        case .unsupported(let name):
            Text(unsupportedExplanation([name]))
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textSecondary)
        }
    }

    private var usernameStatusLabel: String? {
        switch model.usernameStatus {
        case .idle: nil
        case .checking: String(localized: "Checking availability…", bundle: .module)
        case .available: String(localized: "Username is available.", bundle: .module)
        case .taken: String(localized: "That username is already taken.", bundle: .module)
        case .invalid: String(localized: "Usernames can use lowercase letters, numbers, dots, underscores, hyphens, equals, slashes, and plus signs.", bundle: .module)
        }
    }

    private func unsupportedExplanation(_ stages: [String]) -> String {
        if stages.contains("m.login.recaptcha") {
            return String(localized: "This server requires a human-verification check (CAPTCHA) that Halo doesn't perform in the app. Create your account on the server's website, then sign in here.", bundle: .module)
        }
        return String(localized: "This server requires a sign-up step that Halo doesn't support in the app. Create your account on the server's website, then sign in here.", bundle: .module)
    }
}
#endif
