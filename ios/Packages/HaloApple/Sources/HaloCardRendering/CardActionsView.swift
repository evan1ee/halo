#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Whether a step of a card is going out, or failed, for `CardActionsView`.
public enum CardStepProgress: Equatable, Sendable {
    case idle
    case sending(CardModule.Op)
    case failed(CardModule.Op, message: String)
}

/// The buttons of a `CardActionPlan`, the same in the chat and in the Card Collection. It asks for the optional note
/// (redeem, mark fulfilled, not yet) and for confirmation (decline, withdraw) itself, then hands the step to `send`: it never
/// decides what a person may do. While a step goes out its button shows progress and all buttons wait; a failure shows its
/// message with Retry.
public struct CardActionsView: View {
    let plan: CardActionPlan
    let progress: CardStepProgress
    /// Full-height buttons that share the width equally, where the card has the row to itself.
    let fillsWidth: Bool
    let send: @MainActor (CardModule.Op, String?) -> Void
    let retry: @MainActor () -> Void
    let viewInCollection: (@MainActor () -> Void)?
    let history: (@MainActor () -> Void)?

    @State private var noting: NoteRequest?
    @State private var confirming: CardModule.Op?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(plan: CardActionPlan, progress: CardStepProgress, fillsWidth: Bool = false,
                send: @escaping @MainActor (CardModule.Op, String?) -> Void, retry: @escaping @MainActor () -> Void,
                viewInCollection: (@MainActor () -> Void)? = nil, history: (@MainActor () -> Void)? = nil) {
        self.plan = plan
        self.progress = progress
        self.fillsWidth = fillsWidth
        self.send = send
        self.retry = retry
        self.viewInCollection = viewInCollection
        self.history = history
    }

    private var isSending: Bool { if case .sending = progress { true } else { false } }

    public var body: some View {
        if !plan.isEmpty || progress != .idle {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: HaloSpacing.s) { items }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: HaloSpacing.s) { items }
                        VStack(alignment: .leading, spacing: HaloSpacing.s) { items }
                    }
                }
                if case .failed(_, let message) = progress {
                    HStack(spacing: HaloSpacing.s) {
                        Text(message)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.danger)
                            .accessibilityIdentifier("card-step-error")
                        Button(String(localized: "Retry", bundle: .module), action: retry)
                            .font(HaloTypography.captionEmphasis)
                            .accessibilityIdentifier("card-step-retry")
                    }
                }
            }
            .sheet(item: $noting) { request in
                CardNoteSheet(op: request.op) { note in
                    noting = nil
                    send(request.op, note)
                }
                .presentationDetents([.medium])
            }
            .alert(confirmationTitle, isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })) {
                if let op = confirming {
                    Button(CardText.action(op), role: .destructive) { send(op, nil) }
                        .accessibilityIdentifier("card-confirm-\(op.rawValue)")
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: {
                Text(confirmationMessage)
            }
        }
    }

    @ViewBuilder private var items: some View {
        ForEach(plan.items) { item in
            switch item {
            case .operation(let op, let prominence):
                operationButton(op, prominence)
            case .status(let text):
                Label(text, systemImage: "hourglass")
                    .labelStyle(.titleOnly)
                    .font(HaloTypography.meta.weight(.semibold))
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityIdentifier("card-status-line")
            case .viewInCollection:
                if let viewInCollection {
                    Button(action: viewInCollection) {
                        Label(String(localized: "View in Collection", bundle: .module), systemImage: "rectangle.stack")
                    }
                    .buttonStyle(.haloSecondary(.small))
                    .accessibilityIdentifier("card-view-in-collection")
                }
            case .history:
                if let history {
                    Button(action: history) {
                        Label(String(localized: "History", bundle: .module), systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.haloSecondary(.small))
                    .accessibilityIdentifier("card-history")
                }
            }
        }
    }

    @ViewBuilder private func operationButton(_ op: CardModule.Op, _ prominence: CardActionPlan.Prominence) -> some View {
        let label = Button {
            if CardActionPlan.asksForNote(op) { noting = NoteRequest(op: op) } else if CardActionPlan.asksToConfirm(op) { confirming = op } else { send(op, nil) }
        } label: {
            HStack(spacing: HaloSpacing.xs) {
                if progress == .sending(op) { ProgressView().controlSize(.small) }
                Text(CardText.action(op)).font(fillsWidth ? HaloTypography.bodyEmphasis : HaloTypography.meta.weight(.semibold))
            }
            .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .disabled(isSending)
        .accessibilityIdentifier("card-action-\(op.rawValue)")
        switch prominence {
        case .primary where fillsWidth: label.buttonStyle(.haloPrimarySolid(.compact))
        case .primary: label.buttonStyle(.haloPrimary(.small))
        case .secondary: label.buttonStyle(.haloSecondary(fillsWidth ? .compact : .small))
        case .destructive where fillsWidth: label.buttonStyle(.haloSecondary(.compact))
        case .destructive: label.buttonStyle(.haloDestructive(.small))
        }
    }

    private var confirmationTitle: String {
        switch confirming {
        case .reject: String(localized: "Decline this card?", bundle: .module)
        case .cancel: String(localized: "Withdraw this card?", bundle: .module)
        default: ""
        }
    }

    private var confirmationMessage: String {
        switch confirming {
        case .reject: String(localized: "The person who gave it is told, and it can't be accepted later.", bundle: .module)
        case .cancel: String(localized: "It can't be accepted once withdrawn.", bundle: .module)
        default: ""
        }
    }
}

private struct NoteRequest: Identifiable {
    let op: CardModule.Op
    var id: String { op.rawValue }
}

/// The optional note of a step: up to `CardModule.maximumNoteLength` characters.
struct CardNoteSheet: View {
    let op: CardModule.Op
    let onSend: (String?) -> Void
    @State private var note = ""
    @Environment(\.dismiss) private var dismiss

    private var isTooLong: Bool { note.count > CardModule.maximumNoteLength }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Add a note (optional)", bundle: .module), text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .accessibilityIdentifier("card-note-field")
                } footer: {
                    Text("\(note.count)/\(CardModule.maximumNoteLength)", bundle: .module)
                        .foregroundStyle(isTooLong ? HaloColor.danger : HaloColor.textSecondary)
                        .accessibilityLabel(String(localized: "\(note.count) of \(CardModule.maximumNoteLength) characters", bundle: .module))
                }
            }
            .navigationTitle(CardText.action(op))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(CardText.action(op)) { onSend(note.isEmpty ? nil : note) }
                        .disabled(isTooLong)
                        .accessibilityIdentifier("card-note-send")
                }
            }
        }
    }
}
#endif
