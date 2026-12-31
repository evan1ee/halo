#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// On-demand passphrase-encrypted room history export screen.
public struct RoomEncryptedExportView: View {
    private enum Field { case passphrase, confirm }

    private let model: RoomDetailsViewModel
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var result: RoomDetailsViewModel.EncryptedRoomExportResult?
    @FocusState private var focusedField: Field?

    public init(model: RoomDetailsViewModel) { self.model = model }

    private var canSubmit: Bool {
        passphrase.count >= 8 && passphrase == confirmPassphrase && !model.isExportingRoom
    }

    private func submit() {
        guard canSubmit else { return }
        result = nil
        let secret = passphrase
        Task {
            let exported = await model.exportEncryptedRoom(passphrase: secret)
            if let exported {
                result = exported
                passphrase = ""
                confirmPassphrase = ""
            }
        }
    }

    public var body: some View {
        HaloGroupedForm {
            Section {
                SecureField(String(localized: "Passphrase (min. 8 characters)", bundle: .module), text: $passphrase)
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .passphrase)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .confirm }
                    .accessibilityIdentifier("export-passphrase")
                SecureField(String(localized: "Confirm passphrase", bundle: .module), text: $confirmPassphrase)
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .confirm)
                    .submitLabel(.go)
                    .onSubmit { submit() }
                    .accessibilityIdentifier("export-passphrase-confirm")
            } header: {
                Text("Encryption passphrase", bundle: .module)
            } footer: {
                if !passphrase.isEmpty && passphrase.count < 8 {
                    Text("Use at least 8 characters.", bundle: .module)
                        .foregroundStyle(HaloColor.warning)
                } else {
                    Text("Exports up to the 500 most recent messages into a password-protected file on this device. Your passphrase is never saved.", bundle: .module)
                }
            }

            if !confirmPassphrase.isEmpty && passphrase != confirmPassphrase {
                Section {
                    Text("Passphrases do not match.", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                }
            }

            if let error = model.roomExportError {
                Section {
                    Text(error)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                }
            }

            Section {
                Button { submit() } label: {
                    HStack {
                        if model.isExportingRoom {
                            ProgressView()
                            Text("Encrypting…", bundle: .module)
                        } else {
                            Label(String(localized: "Create encrypted export", bundle: .module), systemImage: "lock.doc")
                        }
                    }
                }
                .disabled(!canSubmit)
                .accessibilityIdentifier("create-encrypted-export")
            }

            if let result {
                Section(String(localized: "Export ready", bundle: .module)) {
                    Text(result.messageCount == 1
                        ? String(localized: "1 message encrypted into \(result.url.lastPathComponent).", bundle: .module)
                        : String(localized: "\(result.messageCount) messages encrypted into \(result.url.lastPathComponent).", bundle: .module))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    ShareLink(item: result.url) {
                        Label(String(localized: "Save or Share Export", bundle: .module), systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("share-encrypted-export")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .haloFeedback(.success, trigger: result?.url)
        .haloFeedback(.failure, trigger: model.roomExportError)
        .navigationTitle(String(localized: "Encrypted Export", bundle: .module))
    }
}
#endif
