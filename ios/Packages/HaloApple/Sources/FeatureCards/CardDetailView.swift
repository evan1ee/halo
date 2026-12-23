#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A card of the collection: the big card, its actions, its history and "Open in chat".
public struct CardDetailView: View {
    @Bindable var model: CardDetailViewModel
    let changes: @MainActor @Sendable () -> AsyncStream<Void>
    let openInChat: @MainActor (RoomID, EventID) -> Void

    public init(model: CardDetailViewModel, changes: @escaping @MainActor @Sendable () -> AsyncStream<Void>,
                openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.model = model
        self.changes = changes
        self.openInChat = openInChat
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                HaloCardFace(model.face)
                CardActionsView(plan: model.plan, progress: model.progress, fillsWidth: true,
                                send: { op, note in Task { await model.perform(op, note: note) } },
                                retry: { Task { await model.retry() } })
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    openInChat(model.card.room, model.card.id)
                } label: {
                    Label(String(localized: "Open in chat", bundle: .module), systemImage: "bubble.left.and.text.bubble.right")
                }
                .buttonStyle(.haloSecondary(.compact))
                .accessibilityIdentifier("card-open-in-chat")

                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text("History", bundle: .module)
                        .font(HaloTypography.headline)
                        .accessibilityAddTraits(.isHeader)
                    CardHistoryView(state: model.card.state) { model.displayName($0) }
                }
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgPrimary)
        .navigationTitle(model.card.state.root.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.reload()
            Task { await model.verify() }
            for await _ in changes() {
                if Task.isCancelled { return }
                await model.reload()
            }
        }
        .accessibilityIdentifier("card-detail")
    }
}
#endif
