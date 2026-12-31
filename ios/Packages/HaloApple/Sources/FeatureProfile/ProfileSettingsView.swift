#if canImport(SwiftUI)
import HaloDesignSystem
import PhotosUI
import SwiftUI

/// Settings → Account → Profile: display name and blocked users.
public struct ProfileSettingsView: View {
    @State private var model: ProfileSettingsModel

    @State private var picked: PhotosPickerItem?
    @State private var pickingPhoto = false
    @State private var confirmingRemovePhoto = false
    @State private var copyFeedback = HaloCopyFeedback()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var pickingStatus = false
    private let actions: ProfileSettingsActions

    public init(actions: ProfileSettingsActions) {
        self.actions = actions
        _model = State(initialValue: ProfileSettingsModel(actions: actions))
    }

    public var body: some View {
        HaloGroupedList {
            Section { identityCard }
            if model.offersStatus {
                Section {
                    Button { pickingStatus = true } label: {
                        LabeledContent {
                            if let status = model.status {
                                Text(status).font(HaloTypography.title3)
                            } else {
                                Text("None", bundle: .module)
                            }
                        } label: {
                            Text("Current status", bundle: .module).foregroundStyle(HaloColor.textPrimary)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("current-status")
                    if let end = model.statusEnd {
                        LabeledContent(String(localized: "Clears", bundle: .module), value: end.formatted(date: .abbreviated, time: .shortened))
                    }
                    if model.status != nil {
                        Button(String(localized: "Remove status", bundle: .module), role: .destructive) { Task { await model.setStatus(nil) } }
                            .accessibilityIdentifier("remove-status")
                    }
                } header: {
                    Text("Status", bundle: .module)
                } footer: {
                    Text("Shown next to your name in chats. Anyone who can see your profile can see it.", bundle: .module)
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
        .photosPicker(isPresented: $pickingPhoto, selection: $picked, matching: .images)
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
        .sheet(isPresented: $pickingStatus) {
            StatusPickerSheet(selected: model.status) { emoji, duration in
                Task { await model.setStatus(emoji, for: duration) }
            }
        }
        .task { await model.load() }
    }

    /// Photo, name and Matrix ID together. Tapping the photo offers to change it; tapping the ID copies it.
    private var identityCard: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.l))
        return layout {
            photoMenu
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                if !model.savedName.isEmpty {
                    Text(model.savedName).font(HaloTypography.title3).foregroundStyle(HaloColor.textPrimary)
                }
                if let id = actions.userID { matrixID(id) }
            }
        }
        .padding(.vertical, HaloSpacing.xs)
    }

    private var photoMenu: some View {
        Menu {
            Button { pickingPhoto = true } label: {
                Label(String(localized: "Choose photo", bundle: .module), systemImage: "photo")
            }
            if model.avatar != nil {
                Button(role: .destructive) { confirmingRemovePhoto = true } label: {
                    Label(String(localized: "Remove photo", bundle: .module), systemImage: "trash")
                }
            }
        } label: {
            AvatarCircle(name: model.savedName.isEmpty ? (actions.userID ?? "?") : model.savedName, imageData: model.avatar, size: 72, showsOuterFrame: false)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill")
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(HaloColor.bgElevated, in: Circle())
                        .shadow(radius: 3, y: 1)
                }
        }
        .buttonStyle(.haloPress)
        .accessibilityLabel(String(localized: "Edit profile photo", bundle: .module))
        .accessibilityIdentifier("avatar-picker")
    }

    private func matrixID(_ id: String) -> some View {
        Button {
            copyFeedback.copy(id, announcement: String(localized: "Matrix ID copied", bundle: .module))
        } label: {
            HStack(spacing: HaloSpacing.xs) {
                // One line: a wrapped ID gains a hyphen that reads as part of it. Copying always takes the whole ID.
                Text(id).font(HaloTypography.codeFootnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .truncationMode(.middle)
                Image(systemName: copyFeedback.isCopied ? "checkmark" : "doc.on.doc")
                    .font(HaloTypography.caption)
                    .foregroundStyle(copyFeedback.isCopied ? HaloColor.success : HaloColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(HaloColor.textSecondary)
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(.haloPress)
        .accessibilityLabel(copyFeedback.isCopied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy Matrix ID", bundle: .module))
        .accessibilityValue(id)
    }
}
#endif
