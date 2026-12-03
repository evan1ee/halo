#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A card's history (CARDS FR-C5): every applied step in protocol order — who, what, when, the note — and how many events were
/// ignored. Shared by the chat's history sheet and the collection's detail.
public struct CardHistoryView: View {
    let state: CardModule.State
    let name: (UserID) -> String

    public init(state: CardModule.State, name: @escaping (UserID) -> String) {
        self.state = state
        self.name = name
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            row(symbol: "sparkles", tint: HaloColor.accent, text: String(localized: "\(name(state.issuer)) issued this card", bundle: .module),
                note: nil, time: Date(timeIntervalSince1970: Double(state.issuedAt) / 1000))
            ForEach(state.history) { entry in
                row(symbol: CardText.symbol(entry.op), tint: HaloColor.accent, text: CardText.step(entry.op, actor: name(entry.sender)),
                    note: entry.note, time: Date(timeIntervalSince1970: Double(entry.timestamp) / 1000))
            }
            if !state.ignoredOperations.isEmpty {
                Text("\(state.ignoredOperations.count) ignored events", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityIdentifier("card-ignored-events")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card-history-list")
    }

    private func row(symbol: String, tint: Color, text: String, note: String?, time: Date) -> some View {
        HStack(alignment: .top, spacing: HaloSpacing.m) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(text).font(HaloTypography.body)
                if let note, !note.isEmpty {
                    Text(note).font(HaloTypography.meta).italic().foregroundStyle(HaloColor.textSecondary)
                }
                Text(time, format: .dateTime.day().month().year().hour().minute())
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
