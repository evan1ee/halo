import FeatureCards
import FeatureTimeline
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import HaloPlatform
import SwiftUI

/// Halo Cards wiring (see `docs/ARCHITECTURE_RATIONALE.md`, ADR-0030): the coordinator lives for the signed-in account, over the SDK's send
/// queue and the account's search index file, which holds the derived `card_event` rows; the search indexer, the file's only writer,
/// repairs card rows from the server (resync).
extension AppRoot {
    func attachCards(index store: SearchIndexStore) {
        let index = ProvenCardIndex(store, identities: identityWatch) { [identityWatch] room in await identityWatch.isEncrypted(room) }
        listIndex = index
        cards = CardCoordinator(sender: MatrixInteractiveSendPort(session: matrixSession, identities: identityWatch), index: index, repairer: search)
        guard let me = signedInUser else { return }
        if let cards { waitingCards.start(coordinator: cards, me: me, changes: Self.cardChanges(search), reminders: localReminders) }
        dueTodos.start(index: index, sender: MatrixInteractiveSendPort(session: matrixSession, identities: identityWatch), repairer: search, me: me,
                       changes: Self.cardChanges(search), reminders: localReminders,
                       wantsReminders: { [preferences] in preferences.remindsOfDueTodos })
    }

    /// Yields when the search index was written, so the cards derived from it may have changed.
    private static func cardChanges(_ search: MessageSearchEngine) -> AsyncStream<Void> {
        let writes = search.indexWrites()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { for await _ in writes { continuation.yield() } }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func detachCards() {
        waitingCards.stop()
        dueTodos.stop()
        cards = nil
        listIndex = nil
    }

    /// The To-dos or Expenses screen's view model. Nil without a signed-in account.
    func makeListCollection(_ kind: ListCollectionViewModel.Kind) -> ListCollectionViewModel? {
        guard let listIndex, let me = signedInUser else { return nil }
        let rooms = roomCoordinator, members = roomPort, search = search
        let environment = ListCollectionEnvironment(
            chatName: { room in await rooms.rooms.first { $0.id == room }?.name },
            members: { room in
                let known = (try? await members.members(room, limit: 500)) ?? []  // best-effort: nobody to assign to until it reads
                return known.compactMap { member in
                    guard !member.isBanned, let id = try? UserID(member.userID) else { return nil }
                    return RoomMember(user: id, displayName: member.displayName)
                }
            },
            changes: { Self.cardChanges(search) })
        return ListCollectionViewModel(kind: kind, index: listIndex, sender: MatrixInteractiveSendPort(session: matrixSession, identities: identityWatch), repairer: search,
                                       me: me, environment: environment)
    }

    /// What a chat's timeline needs to send the steps of the cards in it.
    func configureCards(_ model: TimelineViewModel, room: RoomID) {
        model.cards.coordinator = cards
        model.cards.me = signedInUser
        model.cards.attach(room: room)
    }

    /// The Card Designer for one chat, shown from the attachment panel's More tab. Nil without a signed-in account.
    func makeCardDesignerPanel(room: RoomID) -> CardDesignerPanel? {
        guard let cards, let me = signedInUser else { return nil }
        let rooms = roomPort
        let model = CardDesignerViewModel(coordinator: cards, me: me, room: room) {
            let details = try? await rooms.details(room)  // best-effort: without it the designer assumes a group chat
            let members = (try? await rooms.members(room, limit: 500)) ?? []  // best-effort: an empty list means no recipient to pick
            let others: [CardRecipient] = members.compactMap { member in
                guard !member.isMe, !member.isBanned, let id = try? UserID(member.userID) else { return nil }
                return CardRecipient(id: id, name: member.displayName ?? Self.localPart(of: id))
            }
            return CardRoomContext(recipients: others, isDirect: details?.isDirect ?? false, isEncrypted: details?.isEncrypted)
        }
        return { close in AnyView(CardDesignerView(model: model, onClose: close)) }
    }

    /// The Card Collection screen's view model. Nil without a signed-in account.
    func makeCardCollection() -> CardCollectionViewModel? {
        guard let cards, let me = signedInUser else { return nil }
        let rooms = roomCoordinator, members = roomPort, search = search
        let environment = CardCollectionEnvironment(
            displayName: { user, room in
                let summary = await rooms.rooms.first { $0.id == room }
                if summary?.isDirect == true, let name = summary?.name { return name }
                let known = try? await members.members(room, limit: 200)  // best-effort: the ID's first part shows instead
                return known?.first { $0.userID == user.rawValue }?.displayName
            },
            changes: { Self.cardChanges(search) },
            reminders: localReminders)
        return CardCollectionViewModel(coordinator: cards, me: me, environment: environment)
    }

    nonisolated static func localPart(of user: UserID) -> String {
        String(user.rawValue.drop(while: { $0 == "@" }).prefix(while: { $0 != ":" }))
    }
}

struct CardsScreen: View {
    @State private var model: CardCollectionViewModel?
    let openInChat: @MainActor (RoomID, EventID) -> Void

    init(root: AppRoot, openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        _model = State(initialValue: root.makeCardCollection())
        self.openInChat = openInChat
    }

    var body: some View {
        if let model {
            CardCollectionView(model: model, openInChat: openInChat)
        } else {
            ContentUnavailableView("Cards aren't available", systemImage: "wallet.pass",
                                   description: Text("Sign in again to see your cards."))
        }
    }
}

struct ListsScreen: View {
    @State private var model: ListCollectionViewModel?
    let openInChat: @MainActor (RoomID, EventID) -> Void

    init(root: AppRoot, kind: ListCollectionViewModel.Kind, openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        _model = State(initialValue: root.makeListCollection(kind))
        self.openInChat = openInChat
    }

    var body: some View {
        if let model {
            ListCollectionView(model: model, openInChat: openInChat)
        } else {
            ContentUnavailableView("Not available", systemImage: "checklist", description: Text("Sign in again."))
        }
    }
}
