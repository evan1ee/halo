import Foundation
import HaloApplication
import HaloCardRendering
import HaloDomain
import HaloFoundation
import Observation

/// What the Card Collection needs from the app besides the coordinator.
public struct CardCollectionEnvironment: Sendable {
    /// A name for a person in a card of `room` ("Alex"), or nil when none is known: the screen then shows the part of the ID
    /// before the colon.
    public var displayName: @Sendable (UserID, RoomID) async -> String?
    /// A new stream each time it's called; yields whenever the search index changed (the indexer wrote) or an own step went out.
    public var changes: @MainActor @Sendable () -> AsyncStream<Void>
    public var reminders: any LocalReminderPort

    public init(displayName: @escaping @Sendable (UserID, RoomID) async -> String? = { _, _ in nil },
                changes: @escaping @MainActor @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } },
                reminders: any LocalReminderPort) {
        self.displayName = displayName
        self.changes = changes
        self.reminders = reminders
    }
}

/// The Card Collection of the signed-in person: every card from every chat they gave or received, derived from the search
/// index (ADR-0030) and reduced with `CardModule` on each load.
@MainActor @Observable
public final class CardCollectionViewModel {
    public enum Content: Equatable {
        case loading
        case loaded
        /// The index can't be read now (the phone is locked): calm, not an error.
        case locked
        case failed(String)
    }

    public var side = CardCollection.Side.received
    public var filter = CardCollection.Filter.current
    public private(set) var cards: [CollectedCard] = []
    public private(set) var content = Content.loading
    public private(set) var names: [UserID: String] = [:]
    /// Goes up with each read: the waiting cards then read their own step's progress again.
    private(set) var revision = 0

    public let coordinator: CardCoordinator
    public let me: UserID
    let environment: CardCollectionEnvironment
    private let now: @Sendable () -> Date
    private var observing: Task<Void, Never>?
    private var loadingNames: Set<UserID> = []

    public init(coordinator: CardCoordinator, me: UserID, environment: CardCollectionEnvironment, now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
        nowMilliseconds = Int64((now().timeIntervalSince1970 * 1000).rounded())
        self.coordinator = coordinator
        self.me = me
        self.environment = environment
    }

    // MARK: Cards

    /// The moment statuses are judged at; read again at each load.
    public private(set) var nowMilliseconds: Int64

    /// The cards of the chosen side and filter: the ones that wait for the person first.
    public var sections: [CardCollection.Section] {
        CardCollection.sections(cards, side: side, filter: filter, me: me, at: nowMilliseconds)
    }

    /// How many cards of `side` wait for the person (accept or decline, confirm, fulfil).
    public func waiting(_ side: CardCollection.Side) -> Int {
        CardCollection.sections(cards, side: side, filter: .current, me: me, at: nowMilliseconds).first { $0.group == .waitingForMe }?.cards.count ?? 0
    }

    /// Why a waiting card waits, and since when: "From Ann · Dec 3".
    public func waitingLine(_ card: CollectedCard) -> String {
        let day = Date(timeIntervalSince1970: Double(card.lastActivity) / 1000).formatted(.dateTime.month(.abbreviated).day())
        switch card.state.phase {
        case .fulfilled: return String(localized: "\(name(of: card.state.issuer)) says it's done · \(day)", bundle: .module)
        case .redeemed: return String(localized: "\(name(of: card.state.recipient)) wants to use it · \(day)", bundle: .module)
        default: return String(localized: "From \(name(of: card.state.issuer)) · \(day)", bundle: .module)
        }
    }

    /// The model that sends the steps of one card, on its own page or in place.
    func detail(_ card: CollectedCard) -> CardDetailViewModel {
        CardDetailViewModel(card: card, coordinator: coordinator, me: me, name: { [self] in name(of: $0) }, now: now,
                            onChanged: { [weak self] in Task { await self?.load() } })
    }

    public func card(_ root: EventID) -> CollectedCard? { cards.first { $0.id == root } }

    // MARK: Names

    public func name(of user: UserID) -> String { CardText.name(of: user, me: me, shown: names[user]) }

    public func faceModel(_ card: CollectedCard) -> CardFaceModel {
        CardFaceModel(state: card.state, at: nowMilliseconds) { [self] in name(of: $0) }
    }

    private func learnNames(of cards: [CollectedCard]) async {
        for card in cards {
            for user in [card.state.issuer, card.state.recipient] where user != me && names[user] == nil && !loadingNames.contains(user) {
                loadingNames.insert(user)
                if let name = await environment.displayName(user, card.room) { names[user] = name }
            }
        }
    }

    // MARK: Loading

    /// Reads the collection; the first call shows "loading", later ones swap the cards in place. Then cards that can still change
    /// are compared with the server in the background (`CardCoordinator.resync`, throttled per card): a repair writes the index,
    /// which announces the write, and the collection loads again.
    public func load() async {
        await read()
        guard content == .loaded else { return }
        let cards = cards, coordinator = coordinator
        Task { await coordinator.resync(cards) }
    }

    private func read() async {
        nowMilliseconds = Int64((now().timeIntervalSince1970 * 1000).rounded())
        do {
            let loaded = try await coordinator.collection(for: me)
            cards = loaded
            content = .loaded
            revision += 1
            await learnNames(of: loaded)
            await environment.reminders.replace(.card, with: CardCoordinator.expiryReminders(loaded, me: me, at: nowMilliseconds))
        } catch {
            if case .storage(.unavailable) = error {
                content = .locked
            } else {
                content = .failed(HaloErrorCopy.message(for: error))
            }
        }
    }

    /// Pull to refresh: every card that can still change is compared with the server now, then the collection is read.
    public func refresh() async {
        await read()
        guard content == .loaded else { return }
        _ = await coordinator.resync(cards.filter { !$0.state.phase.isFinal }, force: true)
        await read()
    }

    /// Loads, then again each time the app says the index changed; ends when the task is cancelled.
    public func run() async {
        await load()
        for await _ in environment.changes() {
            if Task.isCancelled { return }
            await load()
        }
    }
}
