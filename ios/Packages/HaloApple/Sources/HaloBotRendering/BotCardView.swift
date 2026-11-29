#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Visual state of a single interactive row inside a `BotCardView` (BOT_MESSAGES FR-2/FR-3).
public enum BotCardRowState: Sendable, Equatable {
    case open
    case pending
    case completed
    case noResponse
    case unavailable
}

/// Renders a parsed Layer 2 bot template as a native Halo card (`docs/features/BOT_MESSAGES.md` FR-2, ADR-0022).
public struct BotCardView: View {
    private let card: BotCard
    private let state: (String) -> BotCardRowState
    private let tick: (String) -> Void

    public init(
        card: BotCard,
        state: @escaping (String) -> BotCardRowState,
        tick: @escaping (String) -> Void
    ) {
        self.card = card
        self.state = state
        self.tick = tick
    }

    private static func stateDescription(_ state: BotCardRowState) -> String {
        switch state {
        case .open: String(localized: "Open", bundle: .module)
        case .pending: String(localized: "Waiting for bot", bundle: .module)
        case .completed: String(localized: "Completed", bundle: .module)
        case .noResponse: String(localized: "No response from bot. Tap to try again.", bundle: .module)
        case .unavailable: String(localized: "Not available", bundle: .module)
        }
    }

    private func todoRow(_ row: BotCard.TodoRow) -> some View {
        let rowState = row.isDone ? .completed : state(row.id)
        let done = rowState == .completed
        return HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.s) {
            Button { tick(row.id) } label: {
                Image(systemName: done ? "checkmark.circle.fill" : (rowState == .pending ? "clock" : "circle"))
                    .foregroundStyle(done ? HaloColor.success : HaloColor.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(rowState != .open && rowState != .noResponse)
            .accessibilityLabel(String(localized: "\(row.text), item #\(row.id)", bundle: .module))
            .accessibilityValue(Self.stateDescription(rowState))
            .accessibilityHint(rowState == .open || rowState == .noResponse ? String(localized: "Double tap to mark done", bundle: .module) : "")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: HaloSpacing.xs) {
                    Text(row.text)
                        .strikethrough(done)
                        .foregroundStyle(done ? HaloColor.textSecondary : HaloColor.textPrimary)
                    Text("#\(row.id)")
                        .font(.caption2)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                switch rowState {
                case .pending:
                    Text("Waiting for bot…", bundle: .module).font(.caption2).foregroundStyle(HaloColor.textSecondary)
                case .noResponse:
                    Text("No response from bot. Tap to try again.", bundle: .module).font(.caption2).foregroundStyle(HaloColor.warning)
                case .unavailable where !row.isDone:
                    Text("Not available", bundle: .module).font(.caption2).foregroundStyle(HaloColor.textSecondary)
                default:
                    EmptyView()
                }
            }
            .accessibilityHidden(true)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            switch card {
            case .todoList(let title, let rows):
                Label(title, systemImage: "checklist").font(HaloTypography.meta.weight(.bold))
                ForEach(rows, id: \.id) { row in todoRow(row) }
            case .taskAdded(let id, let owner, let title):
                Label(String(localized: "Task #\(id) added", bundle: .module), systemImage: "plus.circle").font(HaloTypography.meta.weight(.bold))
                Text(title)
                if let owner { Text("for \(owner)", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary) }
            case .reminderSet(let id, let when, let title):
                Label(String(localized: "Reminder #\(id)", bundle: .module), systemImage: "alarm").font(HaloTypography.meta.weight(.bold))
                Text(title)
                if let when { Text(when).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary) }
            case .taskDone(let title):
                Label(String(localized: "Done: \(title)", bundle: .module), systemImage: "checkmark.circle.fill").foregroundStyle(HaloColor.success)
            case .taskDeleted(let title):
                Label(String(localized: "Deleted: \(title)", bundle: .module), systemImage: "trash").foregroundStyle(HaloColor.textSecondary)
            }
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .accessibilityIdentifier("bot-card")
    }
}
#endif
