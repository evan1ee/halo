#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The Card Collection: Received or Sent, the cards that wait for the person's answer first with their buttons, then the rest
/// stacked like a wallet. Finished cards are behind the filter button. Tapping a card opens its detail with a zoom transition.
public struct CardCollectionView: View {
    @Bindable var model: CardCollectionViewModel
    let openInChat: @MainActor (RoomID, EventID) -> Void
    @State private var opened: EventID?
    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// A card shows this much of its height when another is stacked on it: enough for who gave it, its emoji and title.
    private static let visibleFraction: CGFloat = 0.7

    public init(model: CardCollectionViewModel, openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.model = model
        self.openInChat = openInChat
    }

    public var body: some View {
        VStack(spacing: 0) {
            sidePicker
            content
        }
        .background(HaloColor.bgPrimary)
        .haloGlassHeader(Text("Cards", bundle: .module), surface: .bgPrimary)
        .toolbar { ToolbarItem(placement: .primaryAction) { filterMenu } }
        .navigationDestination(item: $opened) { root in
            if let card = model.card(root) {
                CardDetailView(model: model.detail(card), changes: model.changes, openInChat: openInChat)
                    .navigationTransition(.zoom(sourceID: root, in: namespace))
            }
        }
        .task { await model.run() }
        .accessibilityIdentifier("card-collection")
    }

    // MARK: Header

    private var sidePicker: some View {
        Picker(String(localized: "Side", bundle: .module), selection: $model.side) {
            ForEach(CardCollection.Side.allCases) { side in
                Text(sideTitle(side)).tag(side)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("card-side-picker")
        .padding(.horizontal, HaloSpacing.l)
        .padding(.vertical, HaloSpacing.s)
        .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.detailContentMaxWidth : nil)
        .frame(maxWidth: .infinity)
    }

    /// The side that isn't shown says when a card waits there; the shown one has its own section for them.
    private func sideTitle(_ side: CardCollection.Side) -> String {
        let name = side == .received ? String(localized: "Received", bundle: .module) : String(localized: "Sent", bundle: .module)
        let waiting = side == model.side ? 0 : model.waiting(side)
        return waiting > 0 ? String(localized: "\(name) · \(waiting) waiting", bundle: .module) : name
    }

    private var filterMenu: some View {
        Menu {
            Picker(String(localized: "Show", bundle: .module), selection: $model.filter) {
                ForEach(CardCollection.Filter.allCases) { filter in
                    Label(filterTitle(filter), systemImage: filterSymbol(filter)).tag(filter)
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .foregroundStyle(model.filter == .current ? HaloColor.textPrimary : HaloColor.accent)
        }
        .accessibilityLabel(String(localized: "Filter cards", bundle: .module))
        .accessibilityValue(filterTitle(model.filter))
        .accessibilityIdentifier("card-filter")
    }

    private func filterTitle(_ filter: CardCollection.Filter) -> String {
        switch filter {
        case .current: String(localized: "Current", bundle: .module)
        case .used: String(localized: "Used", bundle: .module)
        case .expired: String(localized: "Expired", bundle: .module)
        case .closed: String(localized: "Declined or withdrawn", bundle: .module)
        }
    }

    private func filterSymbol(_ filter: CardCollection.Filter) -> String {
        switch filter {
        case .current: "wallet.pass"
        case .used: "checkmark.seal"
        case .expired: "clock"
        case .closed: "xmark.circle"
        }
    }

    private func sectionTitle(_ group: CardCollection.Group) -> String {
        switch group {
        case .waitingForMe: String(localized: "Waiting for you", bundle: .module)
        case .ready: model.side == .received ? String(localized: "Ready to use", bundle: .module) : String(localized: "Not used yet", bundle: .module)
        case .waitingForOther: String(localized: "Waiting for others", bundle: .module)
        case .used: filterTitle(.used)
        case .expired: filterTitle(.expired)
        case .closed: filterTitle(.closed)
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch model.content {
        case .loading:
            LoadingState(.rows(count: 4))
                .padding(.horizontal, HaloSpacing.l)
        case .locked:
            ContentUnavailableView(String(localized: "Your cards are locked", bundle: .module), systemImage: "lock",
                                   description: Text("Unlock your device and they appear here.", bundle: .module))
                .accessibilityIdentifier("card-collection-locked")
        case .failed(let message):
            ErrorState(title: String(localized: "Cards couldn't be loaded", bundle: .module), message: message) {
                Task { await model.refresh() }
            }
        case .loaded:
            if model.sections.isEmpty { emptyState } else { wallet }
        }
    }

    private var wallet: some View {
        GeometryReader { proxy in
            let maxWidth = horizontalSizeClass == .regular ? HaloLayout.detailContentMaxWidth : proxy.size.width
            let effectiveWidth = min(proxy.size.width, maxWidth)
            let height = max(effectiveWidth - HaloSpacing.l * 2, 0) / HaloCardFace.aspectRatio
            ScrollView {
                LazyVStack(alignment: .leading, spacing: HaloSpacing.m) {
                    ForEach(model.sections) { section in
                        Text("\(sectionTitle(section.group)) · \(section.cards.count)", bundle: .module)
                            .font(HaloTypography.headline)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("card-section-\(section.group.rawValue)")
                        if section.group == .waitingForMe {
                            ForEach(section.cards) { card in
                                WaitingCardRow(collection: model, card: card, namespace: namespace) { opened = card.id }
                            }
                        } else {
                            stack(section.cards, height: height)
                        }
                    }
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.top, HaloSpacing.s)
                .padding(.bottom, HaloSpacing.xxl)
                .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.detailContentMaxWidth : nil)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.refresh() }
            .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.sections.map { $0.cards.map(\.id) })
        }
    }

    /// Cards overlapping like in a wallet.
    private func stack(_ cards: [CollectedCard], height: CGFloat) -> some View {
        let stacked = !dynamicTypeSize.isAccessibilitySize
        return LazyVStack(spacing: stacked ? -(height * (1 - Self.visibleFraction)) : HaloSpacing.l) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                Button { opened = card.id } label: {
                    HaloCardFace(model.faceModel(card), stackedOn: model.side)
                        .frame(height: stacked ? height : nil)
                        .matchedTransitionSource(id: card.id, in: namespace)
                }
                .buttonStyle(.haloPress)
                .zIndex(Double(index))
                .accessibilityIdentifier("collection-card")
                .accessibilityHint(String(localized: "Opens the card", bundle: .module))
            }
        }
        .padding(.bottom, HaloSpacing.s)
    }

    @ViewBuilder private var emptyState: some View {
        let received = model.side == .received
        ScrollView {
            ContentUnavailableView {
                Label(emptyTitle(received: received), systemImage: "wallet.pass")
            } description: {
                Text(emptyDescription(received: received))
            }
            .padding(.top, HaloSpacing.xxl)
        }
        .refreshable { await model.refresh() }
        .accessibilityIdentifier("card-collection-empty")
    }

    /// "No cards yet" only when there is none at all: finished cards are behind the filter.
    private var hasFinished: Bool {
        CardCollection.Filter.allCases.contains { filter in
            filter != .current && !CardCollection.sections(model.cards, side: model.side, filter: filter, me: model.me, at: model.nowMilliseconds).isEmpty
        }
    }

    private func emptyTitle(received: Bool) -> String {
        switch model.filter {
        case .current where hasFinished: String(localized: "No current cards", bundle: .module)
        case .current: received ? String(localized: "No cards yet", bundle: .module) : String(localized: "You haven't given any cards", bundle: .module)
        case .used: String(localized: "No used cards", bundle: .module)
        case .expired: String(localized: "No expired cards", bundle: .module)
        case .closed: String(localized: "No declined or withdrawn cards", bundle: .module)
        }
    }

    private func emptyDescription(received: Bool) -> String {
        switch model.filter {
        case .current where hasFinished: String(localized: "Used, expired and declined cards are behind the filter button.", bundle: .module)
        case .current:
            received ? String(localized: "Cards that people give you appear here.", bundle: .module)
                : String(localized: "Open a chat, tap the attachment button, then More and Card to give one.", bundle: .module)
        case .used: String(localized: "Cards that were kept and confirmed move here.", bundle: .module)
        case .expired: String(localized: "Cards that ran out before they were used move here.", bundle: .module)
        case .closed: String(localized: "Cards that were declined or taken back move here.", bundle: .module)
        }
    }
}

/// A card that waits for the person's answer, with its buttons in place; a tap on the card opens it.
private struct WaitingCardRow: View {
    let collection: CardCollectionViewModel
    let card: CollectedCard
    let namespace: Namespace.ID
    let open: () -> Void
    @State private var steps: CardDetailViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(collection: CardCollectionViewModel, card: CollectedCard, namespace: Namespace.ID, open: @escaping () -> Void) {
        self.collection = collection
        self.card = card
        self.namespace = namespace
        self.open = open
        _steps = State(initialValue: collection.detail(card))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            Button(action: open) {
                (dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
                    : AnyLayout(HStackLayout(spacing: HaloSpacing.m))) {
                    let face = collection.faceModel(card)
                    CardArtworkView(face.artwork)
                        .frame(width: 74, height: 48)
                        .overlay { if let emoji = face.emoji { Text(emoji).font(.title2).dynamicTypeSize(...DynamicTypeSize.xxLarge) } }
                        .clipShape(.rect(cornerRadius: HaloRadius.small, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                        Text(face.title)
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                        Text(collection.waitingLine(card))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                        if let expiry = face.expiryLine {
                            Text(expiry)
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.haloPressRow)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(String(localized: "Opens the card", bundle: .module))
            .accessibilityIdentifier("waiting-card")

            CardActionsView(plan: steps.plan, progress: steps.progress, fillsWidth: true,
                            send: { op, note in Task { await steps.perform(op, note: note) } },
                            retry: { Task { await steps.retry() } })
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgSecondary, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
        .haloContrastBorder(cornerRadius: HaloRadius.medium)
        .matchedTransitionSource(id: card.id, in: namespace)
        .task(id: collection.revision) { await steps.reload() }
    }
}

extension CardCollectionViewModel {
    /// A new stream of "something changed" for the detail screen.
    var changes: @MainActor @Sendable () -> AsyncStream<Void> { environment.changes }
}
#endif
