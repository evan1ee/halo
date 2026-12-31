import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Changing one member's role.
@MainActor @Observable
public final class RoomMemberRoleModel: Identifiable {
    public let member: RoomMemberInfo
    public let choices: [RoomRolePolicy.Choice]
    /// The role on its way to the server.
    public private(set) var saving: RoomRolePolicy.Choice?
    public private(set) var error: String?

    private let port: any RoomAdminPort
    private let room: RoomID
    private let onChanged: @MainActor () async -> Void

    /// `onChanged` runs once the server has the new role.
    init(member: RoomMemberInfo, choices: [RoomRolePolicy.Choice], port: any RoomAdminPort, room: RoomID, onChanged: @escaping @MainActor () async -> Void) {
        self.member = member
        self.choices = choices
        self.port = port
        self.room = room
        self.onChanged = onChanged
    }

    /// The level when it is none of the offered roles.
    public var customLevel: Int64? {
        guard !choices.contains(where: \.isCurrent), case .level(let level) = member.powerLevel else { return nil }
        return level
    }

    /// Returns whether the server took the change. A choice with a warning was confirmed by the person before this.
    public func change(to choice: RoomRolePolicy.Choice) async -> Bool {
        guard saving == nil, !choice.isCurrent, choices.contains(choice), case .level(let old) = member.powerLevel else { return false }
        saving = choice
        error = nil
        defer { saving = nil }
        do throws(HaloError) {
            guard let user = try? UserID(member.userID) else { throw .invalidInput("USER_ID") }
            try await port.setPowerLevel(choice.level, for: user, replacing: old, in: room)
            await onChanged()
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeRole)
            return false
        }
    }

    public func dismissError() { error = nil }
}

struct RoomMemberRoleSheet: View {
    let model: RoomMemberRoleModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirming: RoomRolePolicy.Choice?

    var body: some View {
        NavigationStack {
            HaloGroupedList {
                Section {
                    ForEach(model.choices) { choice in
                        Button { choose(choice) } label: {
                            RoomChoiceRow(
                                title: Self.title(choice.role), detail: Self.detail(choice.role), isSelected: choice.isCurrent, isSaving: model.saving == choice)
                        }
                        .buttonStyle(.haloPressRow)
                        .disabled(model.saving != nil)
                        .accessibilityIdentifier("role-\(choice.level)")
                    }
                } header: {
                    Text(verbatim: model.member.title)
                } footer: {
                    if let level = model.customLevel {
                        Text("This person has their own power level in this chat: \(level.formatted()). Choosing a role replaces it.", bundle: .module)
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let error = model.error {
                    HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                        .accessibilityIdentifier("roleError")
                }
            }
            .haloFeedback(.failure, trigger: model.error)
            .navigationTitle(String(localized: "Role", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }.disabled(model.saving != nil)
                }
            }
            .interactiveDismissDisabled(model.saving != nil)
            .alert(
                confirming.map(confirmTitle) ?? "", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), presenting: confirming
            ) { choice in
                Button(confirmLabel(choice), role: .destructive) { save(choice) }
                    .accessibilityIdentifier("confirmRole")
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: { choice in
                Text(warning(choice))
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func choose(_ choice: RoomRolePolicy.Choice) {
        if choice.isCurrent { return }
        if choice.warning != nil { confirming = choice } else { save(choice) }
    }

    private func save(_ choice: RoomRolePolicy.Choice) {
        Task { if await model.change(to: choice) { dismiss() } }
    }

    static func title(_ role: RoomMemberRole) -> String {
        switch role {
        case .administrator: String(localized: "Administrator", bundle: .module)
        case .moderator: String(localized: "Moderator", bundle: .module)
        case .user: String(localized: "Member", bundle: .module)
        }
    }

    static func detail(_ role: RoomMemberRole) -> String {
        switch role {
        case .administrator: String(localized: "Can manage the chat, its settings and everyone's role.", bundle: .module)
        case .moderator: String(localized: "Can usually remove people and delete messages.", bundle: .module)
        case .user: String(localized: "Takes part without managing the chat.", bundle: .module)
        }
    }

    private func confirmTitle(_ choice: RoomRolePolicy.Choice) -> String {
        switch choice.warning {
        case .lowersYourself, .lastAdministrator: String(localized: "Lower your own role?", bundle: .module)
        case .sameLevelAsYou, nil: String(localized: "Give \(model.member.title) the same role as you?", bundle: .module)
        }
    }

    private func confirmLabel(_ choice: RoomRolePolicy.Choice) -> String {
        switch choice.warning {
        case .lowersYourself, .lastAdministrator: String(localized: "Lower my role", bundle: .module)
        case .sameLevelAsYou, nil: String(localized: "Give role", bundle: .module)
        }
    }

    private func warning(_ choice: RoomRolePolicy.Choice) -> String {
        switch choice.warning {
        case .sameLevelAsYou, nil:
            String(localized: "You can't undo this: afterwards you can't change their role or remove them.", bundle: .module)
        case .lowersYourself:
            String(localized: "You can't undo this yourself. Someone with a higher role would have to give it back to you.", bundle: .module)
        case .lastAdministrator:
            String(localized: "You are the only administrator. Afterwards nobody can manage this chat, and nobody can give the role back to you.", bundle: .module)
        }
    }
}
