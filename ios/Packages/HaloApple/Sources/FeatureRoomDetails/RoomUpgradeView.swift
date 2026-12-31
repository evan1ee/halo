import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Admin screen for upgrading a room to a newer Matrix room version (`POST /rooms/{roomId}/upgrade`).
struct RoomUpgradeView: View {
    @State private var model: RoomUpgradeModel
    @State private var confirmingUpgrade = false
    private let onUpgraded: (@MainActor (RoomID) -> Void)?

    init(model: RoomUpgradeModel, onUpgraded: (@MainActor (RoomID) -> Void)? = nil) {
        _model = State(initialValue: model)
        self.onUpgraded = onUpgraded
    }

    var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 3))
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load room versions", bundle: .module), message: message) {
                    Task { await model.load() }
                }
            case .loaded:
                contentList
            }
        }
        .navigationTitle(String(localized: "Upgrade room", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.load() }
    }

    private var contentList: some View {
        HaloGroupedList {
            if let current = model.currentVersion {
                Section(String(localized: "Current version", bundle: .module)) {
                    Text(String(localized: "Room version \(current)", bundle: .module))
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                        .accessibilityIdentifier("currentRoomVersion")
                }
            }

            Section {
                if model.candidates.isEmpty {
                    Text("No other stable room versions are available on your server.", bundle: .module)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                } else {
                    ForEach(model.candidates, id: \.self) { version in
                        let isDefault = model.defaultVersion == version
                        let isSelected = model.selectedVersion == version
                        Button {
                            model.selectedVersion = version
                        } label: {
                            RoomChoiceRow(
                                title: String(localized: "Version \(version)", bundle: .module),
                                detail: isDefault
                                    ? String(localized: "Server default", bundle: .module)
                                    : String(localized: "Stable room version", bundle: .module),
                                isSelected: isSelected,
                                isSaving: false
                            )
                        }
                        .buttonStyle(.haloPressRow)
                        .disabled(model.isUpgrading)
                        .accessibilityIdentifier("roomVersion-\(version)")
                    }
                }
            } header: {
                Text("Target version", bundle: .module)
            } footer: {
                if !model.hasServerCapabilities {
                    Text("Your server didn't report its supported room versions. Common stable versions are shown instead.", bundle: .module)
                }
            }

            Section {
                HaloBanner(
                    tone: .warning,
                    icon: "exclamationmark.triangle.fill",
                    message: String(localized: "Upgrading replaces this room with a new one and cannot be undone. This room will be locked, message history stays here, members must move to the new room, and some room state or addresses may need checking.", bundle: .module)
                )
                .listRowInsets(EdgeInsets())
            }

            Section {
                Button(role: .destructive) {
                    confirmingUpgrade = true
                } label: {
                    HStack {
                        Text(model.isUpgrading
                             ? String(localized: "Upgrading room…", bundle: .module)
                             : String(localized: "Upgrade room", bundle: .module))
                        if model.isUpgrading {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(!model.canUpgrade)
                .accessibilityIdentifier("upgradeRoomButton")
            }
        }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("upgradeRoomError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
        .alert(String(localized: "Upgrade this room?", bundle: .module), isPresented: $confirmingUpgrade) {
            Button(String(localized: "Upgrade", bundle: .module), role: .destructive) {
                Task {
                    if let replacement = await model.upgrade() {
                        onUpgraded?(replacement)
                    }
                }
            }
            .accessibilityIdentifier("confirmRoomUpgrade")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("This locks the current room and creates a replacement using version \(model.selectedVersion ?? ""). Members and addresses move over where supported, and encryption keys start fresh in the new room.", bundle: .module)
        }
    }
}
