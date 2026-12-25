#if canImport(SwiftUI)
import HaloDesignSystem
import PhotosUI
import SwiftUI

/// Settings → Account → Profile: display name and blocked users.
public struct ProfileSettingsView: View {
    @State private var model: ProfileSettingsModel

    @State private var picked: PhotosPickerItem?
    @State private var confirmingRemovePhoto = false
    @State private var copyFeedback = HaloCopyFeedback()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let actions: ProfileSettingsActions

    public init(actions: ProfileSettingsActions) {
        self.actions = actions
        _model = State(initialValue: ProfileSettingsModel(actions: actions))
    }

    public var body: some View {
        List {
            Section(String(localized: "Photo", bundle: .module)) {
                let photoLabel = model.avatar == nil ? String(localized: "Choose photo", bundle: .module) : String(localized: "Change photo", bundle: .module)
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.l))
                layout {
                    AvatarCircle(name: model.savedName.isEmpty ? (actions.userID ?? "?") : model.savedName, imageData: model.avatar, size: 64)
                        .accessibilityHidden(true)
                    PhotosPicker(selection: $picked, matching: .images) { Text(photoLabel) }
                        .accessibilityIdentifier("avatar-picker")
                    if model.avatar != nil {
                        Button(String(localized: "Remove", bundle: .module), role: .destructive) {
                            confirmingRemovePhoto = true
                        }
                    }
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
                Text("Others can find you using your Matrix ID.", bundle: .module)
            }
            if let id = actions.userID {
                Section(String(localized: "Matrix ID", bundle: .module)) {
                    Button {
                        copyFeedback.copy(id, announcement: String(localized: "Matrix ID copied", bundle: .module))
                    } label: {
                        HStack {
                            Text(id)
                                .font(HaloTypography.codeFootnote)
                                .foregroundStyle(HaloColor.textPrimary)
                                .textSelection(.enabled)
                            Spacer()
                            Image(systemName: copyFeedback.isCopied ? "checkmark" : "doc.on.doc")
                                .foregroundStyle(copyFeedback.isCopied ? HaloColor.success : HaloColor.textSecondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityLabel(copyFeedback.isCopied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy Matrix ID", bundle: .module))
                }
            }
            Section {
                if model.ignored.isEmpty {
                    Text("Nobody", bundle: .module).foregroundStyle(HaloColor.textSecondary)
                } else {
                    ForEach(model.ignored, id: \.self) { user in
                        HStack {
                            Text(user)
                            Spacer()
                            Button(String(localized: "Unblock", bundle: .module)) { Task { await model.unignore(user) } }
                                .buttonStyle(.haloSecondary(.small))
                        }
                    }
                }
            } header: {
                Text("Blocked users", bundle: .module)
            }
            if let message = model.message {
                Section {
                    Text(message)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
        }
        .haloReadableListColumn()
        .haloGlassHeader(Text("Profile", bundle: .module), surface: .grouped)
        .haloFeedback(.success, trigger: copyFeedback.triggerCount)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }  // best-effort: an item the picker can't read is skipped
                await model.choosePhoto(data)
            }
        }
        .alert(String(localized: "Remove profile photo?", bundle: .module), isPresented: $confirmingRemovePhoto) {
            Button(String(localized: "Remove", bundle: .module), role: .destructive) { Task { await model.removePhoto() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
        .task { await model.load() }
    }
}
#endif
