#if canImport(SwiftUI)
import HaloDesignSystem
import Observation
import SwiftUI

/// What Settings → Security → Deactivate account needs from the app.
public struct DeactivateAccountActions: Sendable {
    public enum Outcome: Sendable, Equatable {
        case deactivated
        case wrongPassword
        case failed(String)
    }

    public let userID: String?
    public let isAvailable: @Sendable () async -> Bool
    public let deactivate: @Sendable (_ password: String, _ erase: Bool) async -> Outcome

    public init(
        userID: String? = nil,
        isAvailable: @escaping @Sendable () async -> Bool,
        deactivate: @escaping @Sendable (String, Bool) async -> Outcome
    ) {
        self.userID = userID
        self.isAvailable = isAvailable
        self.deactivate = deactivate
    }
}

@MainActor @Observable
public final class DeactivateAccountModel {
    public var eraseData = false
    public var acknowledgedPermanent = false
    public var confirmationText = ""
    public var password = ""
    public private(set) var isWorking = false
    public private(set) var error: String?
    public private(set) var isDeactivated = false

    private let actions: DeactivateAccountActions

    public init(actions: DeactivateAccountActions) {
        self.actions = actions
    }

    public var expectedConfirmation: String {
        if let userID = actions.userID?.trimmingCharacters(in: .whitespacesAndNewlines), !userID.isEmpty {
            return userID
        }
        return "DELETE"  // l10n:exempt: literal confirmation token when Matrix user ID is unavailable
    }

    public var confirmationMatches: Bool {
        confirmationText.trimmingCharacters(in: .whitespacesAndNewlines) == expectedConfirmation
    }

    public var canSubmit: Bool {
        !isWorking && acknowledgedPermanent && confirmationMatches && !password.isEmpty
    }

    public func submit() async {
        guard canSubmit else { return }
        isWorking = true
        error = nil
        let outcome = await actions.deactivate(password, eraseData)
        isWorking = false
        switch outcome {
        case .deactivated:
            password = ""
            confirmationText = ""
            isDeactivated = true
        case .wrongPassword:
            error = String(localized: "That password is wrong. Your account was not deactivated.", bundle: .module)
        case .failed(let message):
            error = message
        }
    }
}

struct DeactivateAccountView: View {
    @State private var model: DeactivateAccountModel
    @State private var confirmingFinal = false

    init(actions: DeactivateAccountActions) {
        _model = State(initialValue: DeactivateAccountModel(actions: actions))
    }

    var body: some View {
        HaloGroupedForm {
            Section {
                Text("Deactivating your account is permanent. You will be signed out of all devices, removed from your rooms, and your username cannot be reused.", bundle: .module)
                    .font(HaloTypography.subheadline)
                    .foregroundStyle(HaloColor.danger)
            } header: {
                Text("Permanent action", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Erase my messages and data", bundle: .module), isOn: $model.eraseData)
            } footer: {
                Text("Asks your homeserver to erase your messages, profile data, and media where supported. Encrypted messages already delivered to other people's devices cannot be recalled.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "I understand this cannot be undone", bundle: .module), isOn: $model.acknowledgedPermanent)
                TextField(model.expectedConfirmation, text: $model.confirmationText)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                SecureField(String(localized: "Current password", bundle: .module), text: $model.password)
                    .textContentType(.password)
            } header: {
                Text("Confirm deactivation", bundle: .module)
            } footer: {
                Text("Type \(model.expectedConfirmation) and enter your current password to confirm.", bundle: .module)
            }

            if let error = model.error {
                Section {
                    Text(error).foregroundStyle(HaloColor.danger)
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmingFinal = true
                } label: {
                    if model.isWorking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Deactivate account", bundle: .module).frame(maxWidth: .infinity)
                    }
                }
                .disabled(!model.canSubmit)
                .accessibilityIdentifier("deactivate-account-submit")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .settingsSubpageChrome(title: String(localized: "Deactivate account", bundle: .module))
        .haloFeedback(.failure, trigger: model.error)
        .alert(String(localized: "Deactivate account permanently?", bundle: .module), isPresented: $confirmingFinal) {
            Button(String(localized: "Deactivate", bundle: .module), role: .destructive) {
                Task { await model.submit() }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("This cannot be undone. Halo will also remove all local data for this account on this device.", bundle: .module)
        }
    }
}
#endif
