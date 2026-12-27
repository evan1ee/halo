#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// Sheet to create a new Matrix Space (`m.space`).
public struct CreateSpaceView: View {
    @Bindable var model: CreateSpaceViewModel
    @Environment(\.dismiss) private var dismiss

    public init(model: CreateSpaceViewModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Space name", bundle: .module), text: $model.name)
                    TextField(String(localized: "Description (optional)", bundle: .module), text: $model.topic, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("Details", bundle: .module)
                }

                Section {
                    Toggle(String(localized: "Public space", bundle: .module), isOn: $model.isPublic)
                } footer: {
                    Text("Spaces organize rooms and aren't encrypted themselves. Encryption is set per room inside the space.", bundle: .module)
                }

                Section {
                    TextField(String(localized: "Invite Matrix IDs (optional)", bundle: .module), text: $model.inviteInput, axis: .vertical)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                } header: {
                    Text("Invite", bundle: .module)
                } footer: {
                    Text("Separate multiple addresses with commas or spaces, like @alice:example.org.", bundle: .module)
                }

                if let errorMessage = model.errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                    }
                }

                Section {
                    Button {
                        Task {
                            if await model.create() != nil {
                                dismiss()
                            }
                        }
                    } label: {
                        if model.isCreating {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Create space", bundle: .module).frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(!model.canCreate)
                    .accessibilityIdentifier("create-space-submit")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "New space", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) {
                        dismiss()
                    }
                }
            }
        }
    }
}
#endif
