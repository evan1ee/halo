#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The Card Collection (CARDS FR-C2): Received or Sent, the five tabs, and the cards stacked like a wallet. Tapping one opens
/// its detail with a zoom transition.
public struct CardCollectionView: View {
    @Bindable var model: CardCollectionViewModel
    let openInChat: @MainActor (RoomID, EventID) -> Void
    @State private var opened: EventID?
    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A card shows this much of its height when another is stacked on it: enough for its chips, emoji and title.
    private static let visibleFraction: CGFloat = 0.7

    public init(model: CardCollectionViewModel, openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.model = model
        self.openInChat = openInChat
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .background(HaloColor.bgPrimary)
        .navigationTitle(String(localized: "Cards", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { root in
            if let card = model.card(root) {
                CardDetailView(model: CardDetailViewModel(card: card, coordinator: model.coordinator, me: model.me,
                                                          name: { [model] in model.name(of: $0) },
                                                          onChanged: { [model] in Task { await model.load() } }),
                               changes: model.changes, openInChat: openInChat)
                    .navigationTransition(.zoom(sourceID: root, in: namespace))
            }
        }
        .task { await model.run() }
        .accessibilityIdentifier("card-collection")
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: HaloSpacing.s) {
            Picker(String(localized: "Side", bundle: .module), selection: $model.side) {
                ForEach(CardCollectionTab.Side.allCases) { side in
                    Text(sideTitle(side)).tag(side)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("card-side-picker")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(CardCollectionTab.allCases) { tab in
                        Button { model.tab = tab } label: {
                            Text(tabTitle(tab))
                                .font(HaloTypography.meta.weight(.semibold))
                                .padding(.horizontal, HaloSpacing.m)
                                .padding(.vertical, HaloSpacing.xs + 2)
                                .foregroundStyle(model.tab == tab ? HaloColor.onAccent : HaloColor.textPrimary)
                                .background(model.tab == tab ? HaloColor.accent : HaloColor.bgElevated, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(model.tab == tab ? [.isSelected] : [])
                        .accessibilityIdentifier("card-tab-\(tab.rawValue)")
                    }
                }
            }
        }
        .padding(.horizontal, HaloSpacing.l)
        .padding(.vertical, HaloSpacing.s)
    }

    private func sideTitle(_ side: CardCollectionTab.Side) -> String {
        let name = side == .received ? String(localized: "Received", bundle: .module) : String(localized: "Sent", bundle: .module)
        let waiting = model.needingAction(side)
        return waiting > 0 ? String(localized: "\(name) (\(waiting))", bundle: .module) : name
    }

    private func tabTitle(_ tab: CardCollectionTab) -> String {
        switch tab {
        case .all: String(localized: "All", bundle: .module)
        case .available: String(localized: "Available", bundle: .module)
        case .pending: String(localized: "Pending", bundle: .module)
        case .used: String(localized: "Used", bundle: .module)
        case .expired: String(localized: "Expired", bundle: .module)
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch model.content {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .locked:
            ContentUnavailableView(String(localized: "Your cards are locked", bundle: .module), systemImage: "lock",
                                   description: Text("Unlock your phone and they appear here.", bundle: .module))
                .accessibilityIdentifier("card-collection-locked")
        case .failed(let message):
            ContentUnavailableView {
                Label(String(localized: "Cards couldn't be loaded", bundle: .module), systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button(String(localized: "Try again", bundle: .module)) { Task { await model.refresh() } }
            }
        case .loaded:
            if model.visible.isEmpty { emptyState } else { wallet }
        }
    }

    private var wallet: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - HaloSpacing.l * 2, 0)
            let height = width / HaloCardFace.aspectRatio
            let stacked = !dynamicTypeSize.isAccessibilitySize
            ScrollView {
                LazyVStack(spacing: stacked ? -(height * (1 - Self.visibleFraction)) : HaloSpacing.l) {
                    ForEach(Array(model.visible.enumerated()), id: \.element.id) { index, card in
                        Button { opened = card.id } label: {
                            HaloCardFace(model.faceModel(card))
                                .frame(height: stacked ? height : nil)
                                .matchedTransitionSource(id: card.id, in: namespace)
                        }
                        .buttonStyle(.plain)
                        .zIndex(Double(index))
                        .accessibilityIdentifier("collection-card")
                        .accessibilityHint(String(localized: "Opens the card", bundle: .module))
                    }
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.top, HaloSpacing.s)
                .padding(.bottom, HaloSpacing.xxl)
            }
            .refreshable { await model.refresh() }
            .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.visible.map(\.id))
        }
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

    private func emptyTitle(received: Bool) -> String {
        switch model.tab {
        case .all: received ? String(localized: "No cards yet", bundle: .module) : String(localized: "You haven't given any cards", bundle: .module)
        case .available: String(localized: "Nothing available", bundle: .module)
        case .pending: String(localized: "Nothing pending", bundle: .module)
        case .used: String(localized: "No used cards", bundle: .module)
        case .expired: String(localized: "No expired cards", bundle: .module)
        }
    }

    private func emptyDescription(received: Bool) -> String {
        switch model.tab {
        case .all:
            received ? String(localized: "Cards that people give you appear here.", bundle: .module)
                : String(localized: "Open a chat, tap the attachment button, then More and Card to give one.", bundle: .module)
        case .available: String(localized: "Accepted cards you can redeem show up here.", bundle: .module)
        case .pending: String(localized: "Cards waiting for an answer or for someone to keep a promise show up here.", bundle: .module)
        case .used: String(localized: "Cards that were kept and confirmed move here.", bundle: .module)
        case .expired: String(localized: "Cards that ran out before they were used move here.", bundle: .module)
        }
    }
}

extension CardCollectionViewModel {
    /// A new stream of "something changed" for the detail screen.
    var changes: @MainActor @Sendable () -> AsyncStream<Void> { environment.changes }
}
#endif
