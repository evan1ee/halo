#if canImport(SwiftUI)
import HaloDesignSystem
import PhotosUI
import SwiftUI

/// Settings → Account → Profile: display name and ignored users.
public struct ProfileSettingsView: View {
    @State private var model: ProfileSettingsModel

    @State private var picked: PhotosPickerItem?
    private let actions: ProfileSettingsActions

    public init(actions: ProfileSettingsActions) {
        self.actions = actions
        _model = State(initialValue: ProfileSettingsModel(actions: actions))
    }

    public var body: some View {
        List {
            Section(String(localized: "Photo", bundle: .module)) {
                let photoLabel = model.avatar == nil ? String(localized: "Choose photo", bundle: .module) : String(localized: "Change photo", bundle: .module)
                HStack(spacing: 16) {
                    // The same round picture (or initial) others see beside your messages.
                    AvatarCircle(name: model.savedName.isEmpty ? (actions.userID ?? "?") : model.savedName, imageData: model.avatar, size: 64)
                        .accessibilityHidden(true)
                    PhotosPicker(selection: $picked, matching: .images) { Text(photoLabel) }
                        .accessibilityIdentifier("avatar-picker")
                    if model.avatar != nil { Button(String(localized: "Remove", bundle: .module), role: .destructive) { Task { await model.removePhoto() } } }
                }
            }
            Section {
                TextField(String(localized: "Display name", bundle: .module), text: $model.name)
                    .submitLabel(.done)
                    .onSubmit { if model.canSave { Task { await model.save() } } }
                    .accessibilityIdentifier("display-name")
                Button(String(localized: "Save", bundle: .module)) { Task { await model.save() } }.disabled(!model.canSave)
            } header: {
                Text("Display name", bundle: .module)
            } footer: {
                if let id = actions.userID { Text("Your Matrix ID is \(id). Others can find you with it.", bundle: .module).textSelection(.enabled) }
            }
            Section {
                if model.ignored.isEmpty {
                    Text("Nobody", bundle: .module).foregroundStyle(.secondary)
                } else {
                    ForEach(model.ignored, id: \.self) { user in
                        HStack {
                            Text(user)
                            Spacer()
                            Button(String(localized: "Unignore", bundle: .module)) { Task { await model.unignore(user) } }
                                .buttonStyle(.haloSecondary(.small))
                        }
                    }
                }
            } header: {
                Text("Ignored users", bundle: .module)
            }
            if let message = model.message { Section { Text(message).foregroundStyle(.secondary) } }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }  // best-effort: an item the picker can't read is skipped
                await model.choosePhoto(data)
            }
        }
        .navigationTitle(String(localized: "Profile", bundle: .module))
        .task { await model.load() }
    }
}
#endif
