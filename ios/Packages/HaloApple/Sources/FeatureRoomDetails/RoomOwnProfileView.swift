import HaloDesignSystem
import HaloDomain
import PhotosUI
import SwiftUI

/// Screen allowing a joined member to customize or reset their per-room display name and avatar.
struct RoomOwnProfileView: View {
    @State private var model: RoomOwnProfileModel
    @State private var picked: PhotosPickerItem?
    @State private var showingPhotoPicker = false
    @State private var confirmingReset = false

    init(model: RoomOwnProfileModel) { _model = State(initialValue: model) }

    var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 3))
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load your profile", bundle: .module), message: message) {
                    Task { await model.load() }
                }
            case .loaded(let profile):
                form(profile)
            }
        }
        .navigationTitle(String(localized: "My profile in this chat", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .photosPicker(isPresented: $showingPhotoPicker, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }  // best-effort: unreadable picker item is skipped
                _ = await model.changeAvatar(data: data)
            }
        }
        .task { await model.load() }
    }

    private func form(_ profile: RoomOwnProfile) -> some View {
        HaloGroupedForm {
            Section {
                HStack(spacing: HaloSpacing.m) {
                    if let local = model.localAvatar {
                        AvatarCircle(name: model.displayName.isEmpty ? "?" : model.displayName, imageData: local, size: 64)
                    } else {
                        AvatarLoader(name: model.displayName.isEmpty ? "?" : model.displayName, ref: profile.avatar, size: 64) {
                            await model.avatarData($0)
                        }
                    }
                    VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                        Button(String(localized: "Change photo", bundle: .module)) {
                            showingPhotoPicker = true
                        }
                        .disabled(model.isBusy)
                        .accessibilityIdentifier("ownRoomAvatarChange")

                        if model.hasAvatar {
                            Button(String(localized: "Remove photo", bundle: .module), role: .destructive) {
                                Task { _ = await model.removeAvatar() }
                            }
                            .disabled(model.isBusy)
                            .accessibilityIdentifier("ownRoomAvatarRemove")
                        }
                    }
                }
                .padding(.vertical, HaloSpacing.xs)
            }

            Section {
                TextField(String(localized: "Display name in this chat", bundle: .module), text: $model.displayName)
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("ownRoomDisplayName")
                Button {
                    Task { _ = await model.saveDisplayName() }
                } label: {
                    HStack {
                        Text(model.isSaving
                             ? String(localized: "Saving…", bundle: .module)
                             : String(localized: "Save display name", bundle: .module))
                        if model.isSaving {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(!model.hasNameChange || model.isBusy)
                .accessibilityIdentifier("saveOwnRoomDisplayName")
            } header: {
                Text("Display name", bundle: .module)
            } footer: {
                Text("These changes apply only in this chat. Leave the name empty to clear your room display name.", bundle: .module)
            }

            Section {
                Button(role: .destructive) {
                    confirmingReset = true
                } label: {
                    HStack {
                        Text(model.isResetting
                             ? String(localized: "Resetting…", bundle: .module)
                             : String(localized: "Reset to account profile", bundle: .module))
                        if model.isResetting {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(model.isBusy)
                .accessibilityIdentifier("resetOwnRoomProfile")
            }
        }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("ownRoomProfileError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
        .alert(String(localized: "Reset your profile in this chat?", bundle: .module), isPresented: $confirmingReset) {
            Button(String(localized: "Reset", bundle: .module), role: .destructive) {
                Task { _ = await model.resetToAccountProfile() }
            }
            .accessibilityIdentifier("confirmResetOwnRoomProfile")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Your display name and photo in this chat will be reset to match your account profile.", bundle: .module)
        }
    }
}
