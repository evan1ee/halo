#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

extension TimelineViewModel {
    /// How a person in a card is called here: "You", the name they were seen with in this room, else part of their ID.
    func cardName(of user: UserID) -> String { CardText.name(of: user, me: interactive.ownUserID, shown: senderNames[user]) }

    var cardNowMilliseconds: Int64 { Int64((now().timeIntervalSince1970 * 1000).rounded()) }
}

/// A card in its message row (CARDS FR-C4): the face, then the buttons for the signed-in person only. Everyone else in the chat
/// sees the face and its status.
struct CardTimelineView: View {
    let state: CardModule.State
    let model: TimelineViewModel

    private var me: UserID? { model.interactive.ownUserID }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Button { model.interactive.activeSheet = .cardHistory(state.rootEventID) } label: {
                HaloCardFace(CardFaceModel(state: state, at: model.cardNowMilliseconds) { model.cardName(of: $0) })
            }
            .buttonStyle(ScrollFriendlyTapButtonStyle())
            .accessibilityHint(String(localized: "Shows the card's history", bundle: .module))
            if let me, model.cards.canSend {
                CardActionsView(
                    plan: CardActionPlan(state: state, me: me, at: model.cardNowMilliseconds) { model.cardName(of: $0) },
                    progress: model.cards.progress[state.rootEventID] ?? .idle,
                    send: { op, note in Task { await model.cards.perform(op, note: note, on: state) } },
                    retry: { Task { await model.cards.retry(state.rootEventID) } },
                    viewInCollection: model.cards.openCollection,
                    history: { model.interactive.activeSheet = .cardHistory(state.rootEventID) })
            }
        }
        .frame(maxWidth: 340, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card-in-chat")
    }
}

/// The step of a card as a compact row; tapping it opens the card's history.
struct CardStepRow: View {
    let step: TimelineRow.CardStep
    let model: TimelineViewModel

    var body: some View {
        Button { model.interactive.activeSheet = .cardHistory(step.root) } label: {
            HaloCardStepChip(op: step.op, actor: step.actor.map { model.cardName(of: $0) } ?? String(localized: "Someone", bundle: .module),
                             cardTitle: step.cardTitle, note: step.note, isApplied: step.isApplied)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .accessibilityHint(String(localized: "Shows the card's history", bundle: .module))
    }
}

/// The history of one card: the card and every applied step (CARDS FR-C5).
struct CardHistorySheet: View {
    let root: EventID
    let model: TimelineViewModel
    @Environment(\.dismiss) private var dismiss

    private var state: CardModule.State? {
        guard case .live(let rows, _, _, _) = model.content else { return nil }
        for row in rows where row.eventID == root {
            if case .card(let state)? = row.interactive { return state }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let state {
                    VStack(alignment: .leading, spacing: HaloSpacing.l) {
                        HaloCardFace(CardFaceModel(state: state, at: model.cardNowMilliseconds) { model.cardName(of: $0) })
                        CardHistoryView(state: state) { model.cardName(of: $0) }
                    }
                    .padding(HaloSpacing.l)
                } else {
                    ContentUnavailableView(String(localized: "This card isn't loaded", bundle: .module), systemImage: "rectangle.stack")
                }
            }
            .navigationTitle(String(localized: "History", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("card-history-sheet")
    }
}
#endif
