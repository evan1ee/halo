import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Screen for editing action and room-info thresholds in `m.room.power_levels`.
struct RoomPowerLevelsView: View {
    @State private var model: RoomPowerLevelsModel
    @Environment(\.dismiss) private var dismiss

    init(model: RoomPowerLevelsModel) { _model = State(initialValue: model) }

    var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 5))
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load permissions", bundle: .module), message: message) {
                    Task { await model.load() }
                }
            case .loaded(let loaded):
                form(usersDefault: loaded.usersDefault)
            }
        }
        .navigationTitle(String(localized: "Permissions", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    Task { if await model.save() { dismiss() } }
                } label: {
                    if model.isSaving {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Save", bundle: .module).fontWeight(.semibold)
                    }
                }
                .disabled(!model.canSave)
                .accessibilityIdentifier("savePowerLevels")
            }
        }
        .task { await model.load() }
    }

    private func form(usersDefault: Int64) -> some View {
        HaloGroupedForm {
            Section {
                thresholdPicker(String(localized: "Send messages", bundle: .module), keyPath: \.eventsDefault, usersDefault: usersDefault, id: "pl-eventsDefault")
                thresholdPicker(String(localized: "Change room settings", bundle: .module), keyPath: \.stateDefault, usersDefault: usersDefault, id: "pl-stateDefault")
                thresholdPicker(String(localized: "Change permissions", bundle: .module), keyPath: \.roomPowerLevels, usersDefault: usersDefault, id: "pl-powerLevels")
            } header: {
                Text("Messaging & settings", bundle: .module)
            } footer: {
                Text("Raising Send messages to Moderator or Administrator turns this into an announcement chat.", bundle: .module)
            }

            Section(String(localized: "Moderation", bundle: .module)) {
                thresholdPicker(String(localized: "Invite people", bundle: .module), keyPath: \.invite, usersDefault: usersDefault, id: "pl-invite")
                thresholdPicker(String(localized: "Remove members", bundle: .module), keyPath: \.kick, usersDefault: usersDefault, id: "pl-kick")
                thresholdPicker(String(localized: "Ban members", bundle: .module), keyPath: \.ban, usersDefault: usersDefault, id: "pl-ban")
                thresholdPicker(String(localized: "Delete messages", bundle: .module), keyPath: \.redact, usersDefault: usersDefault, id: "pl-redact")
            }

            Section(String(localized: "Room info", bundle: .module)) {
                thresholdPicker(String(localized: "Change name", bundle: .module), keyPath: \.roomName, usersDefault: usersDefault, id: "pl-roomName")
                thresholdPicker(String(localized: "Change topic", bundle: .module), keyPath: \.roomTopic, usersDefault: usersDefault, id: "pl-roomTopic")
                thresholdPicker(String(localized: "Change photo", bundle: .module), keyPath: \.roomAvatar, usersDefault: usersDefault, id: "pl-roomAvatar")
                thresholdPicker(String(localized: "Change addresses", bundle: .module), keyPath: \.roomCanonicalAlias, usersDefault: usersDefault, id: "pl-roomCanonicalAlias")
                thresholdPicker(String(localized: "Change earlier messages", bundle: .module), keyPath: \.roomHistoryVisibility, usersDefault: usersDefault, id: "pl-roomHistoryVisibility")
            }
        }
        .refreshable { await model.load() }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("powerLevelsError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
    }

    private func thresholdPicker(
        _ title: String,
        keyPath: WritableKeyPath<RoomPowerLevelThresholds, Int64>,
        usersDefault: Int64,
        id: String
    ) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { model.draft[keyPath: keyPath] },
                set: { model.draft[keyPath: keyPath] = $0 }
            )
        ) {
            ForEach(model.choices(for: keyPath), id: \.self) { level in
                Text(label(for: level, usersDefault: usersDefault)).tag(level)
            }
        }
        .disabled(!model.canEdit(keyPath) || model.isSaving)
        .accessibilityIdentifier(id)
    }

    private func label(for level: Int64, usersDefault: Int64) -> String {
        let memberLevel = RoomPowerLevelsPolicy.memberLevel(usersDefault: usersDefault)
        if level == memberLevel {
            return String(localized: "Member", bundle: .module)
        } else if level == 50 {
            return String(localized: "Moderator", bundle: .module)
        } else if level == 100 {
            return String(localized: "Administrator", bundle: .module)
        } else {
            return String(localized: "Custom (\(level.formatted()))", bundle: .module)
        }
    }
}
