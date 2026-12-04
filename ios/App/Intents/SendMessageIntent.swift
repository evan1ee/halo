import AppIntents
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Synchronization

/// "Send a message to <chat> in Halo" (M16, builds on D88).
/// Uses the same opt-in `ChatEntity` list as `OpenChatIntent`; asks for confirmation before sending so Siri never sends
/// accidentally, and speaks honestly whether the message was confirmed or queued (AGENTS.md §4.4).
struct SendMessageIntent: AppIntent {
    static let title: LocalizedStringResource = "Send Message"
    static let description = IntentDescription("Sends a message to a chat in Halo.")
    static let openAppWhenRun = false

    @Parameter(title: "Chat") var chat: ChatEntity
    @Parameter(title: "Message") var message: String

    @Dependency private var sender: SiriSendCoordinatorBox

    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$message) to \(\.$chat)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SiriSendError.message(String(localized: "The message is empty."))
        }
        guard let room = try? RoomID(chat.id) else {
            throw SiriSendError.message(String(localized: "That chat is no longer available."))
        }
        try await requestConfirmation(actionName: .send, dialog: IntentDialog("Send \"\(trimmed)\" to \(chat.name)?"))
        guard let coordinator = sender.coordinator else {
            throw SiriSendError.message(HaloErrorCopy.message(for: .unauthorized(soft: false)))
        }
        do {
            let outcome = try await coordinator.send(text: trimmed, to: room)
            switch outcome {
            case .confirmed:
                return .result(dialog: "Sent to \(chat.name).")
            case .queued:
                return .result(dialog: "Queued for \(chat.name). It will finish sending when Halo connects.")
            }
        } catch {
            throw SiriSendError.message(HaloErrorCopy.message(for: error))
        }
    }
}

/// Wraps `SiriSendCoordinator` for `AppDependencyManager`, registered once per process: it sends from the active account,
/// so the app sets the coordinator again when the account changes (ADR-0031).
final class SiriSendCoordinatorBox: Sendable {
    private let value = Mutex<SiriSendCoordinator?>(nil)
    var coordinator: SiriSendCoordinator? {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

private enum SiriSendError: Error, CustomLocalizedStringResourceConvertible {
    case message(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .message(let text): "\(text)"
        }
    }
}
