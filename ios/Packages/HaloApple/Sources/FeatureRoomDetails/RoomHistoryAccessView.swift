import HaloDomain
import HaloFoundation
import SwiftUI

/// What new members see of the messages from before.
struct RoomHistoryAccessView: View {
    @State private var model: RoomSettingModel<RoomHistoryAccess>
    private let isEncrypted: Bool

    init(port: any RoomAdminPort, room: RoomID, isEncrypted: Bool) {
        _model = State(initialValue: RoomSettingModel(
            read: { () async throws(HaloError) in try await port.historyAccess(in: room) },
            write: { access async throws(HaloError) in try await port.setHistoryAccess(access, in: room) }))
        self.isEncrypted = isEncrypted
    }

    var body: some View {
        RoomSettingPage(
            model: model, title: String(localized: "Earlier messages", bundle: .module), choices: Self.choices(isEncrypted: isEncrypted),
            footer: Self.footer(isEncrypted: isEncrypted), describe: { Self.describe($0, isEncrypted: isEncrypted) },
            replaceQuestion: String(localized: "Halo can show this setting but can't set it, so you couldn't get it back here.", bundle: .module))
    }

    /// In an encrypted chat the setting only decides what the server hands out: the keys to older messages are never passed on
    /// (ADR-0032), so no choice may read as if new members could read them.
    static func choices(isEncrypted: Bool) -> [RoomSettingChoice<RoomHistoryAccess>] {
        [
            RoomSettingChoice(
                value: .everything,
                title: isEncrypted ? String(localized: "Show that there are some", bundle: .module) : String(localized: "All messages", bundle: .module),
                detail: isEncrypted
                    ? String(localized: "New members see that earlier messages exist, but can't read them.", bundle: .module)
                    : String(localized: "New members can read what was sent before they came.", bundle: .module),
                identifier: "history-everything"),
            RoomSettingChoice(
                value: .sinceInvited, title: String(localized: "Since the invitation", bundle: .module),
                detail: String(localized: "New members see only what was sent after they were invited.", bundle: .module), identifier: "history-invited"),
            RoomSettingChoice(
                value: .sinceJoined, title: String(localized: "Since joining", bundle: .module),
                detail: String(localized: "New members see only what was sent after they joined.", bundle: .module), identifier: "history-joined"),
        ]
    }

    static func footer(isEncrypted: Bool) -> String {
        let change = String(localized: "A change applies to messages sent from now on.", bundle: .module)
        guard isEncrypted else { return change }
        return String(localized: "This chat is encrypted: whatever you choose, new members can't read messages from before they were added.", bundle: .module) + " " + change
    }

    static func describe(_ access: RoomHistoryAccess, isEncrypted: Bool) -> String {
        switch access {
        case .anyoneEvenOutside:
            isEncrypted
                ? String(localized: "Anyone can look into this chat without joining. They can't read its encrypted messages.", bundle: .module)
                : String(localized: "Anyone can read this chat without joining.", bundle: .module)
        case .everything, .sinceInvited, .sinceJoined, .unknown:
            String(localized: "This chat uses a setting Halo doesn't know. It was set in another app.", bundle: .module)
        }
    }
}
