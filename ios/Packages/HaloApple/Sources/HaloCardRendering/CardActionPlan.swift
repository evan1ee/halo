import Foundation
import HaloDomain
import HaloFoundation

/// What a card offers one person right now (CARDS §2 FR-C4): the buttons `CardModule.State.allowedOperations` allows them, and
/// the status lines and links that go with them. Pure presentation data; every `.operation` is sent through
/// `CardCoordinator.perform`.
public struct CardActionPlan: Equatable, Sendable {
    public enum Prominence: Equatable, Sendable { case primary, secondary, destructive }

    public enum Item: Equatable, Sendable, Identifiable {
        /// A step the person may send.
        case operation(CardModule.Op, Prominence)
        /// A line of text: "Waiting for Alex", "Accepted", "Used".
        case status(String)
        /// Opens the card in the Card Collection (recipient, accepted).
        case viewInCollection
        /// Opens the history (completed cards).
        case history

        public var id: String {
            switch self {
            case .operation(let op, _): "op:\(op.rawValue)"
            case .status(let text): "status:\(text)"
            case .viewInCollection: "collection"
            case .history: "history"
            }
        }
    }

    public let items: [Item]

    public init(items: [Item]) { self.items = items }

    /// The plan for `me` on `state` at `now` (milliseconds). `name` gives the words for the other person.
    public init(state: CardModule.State, me: UserID, at now: Int64, name: (UserID) -> String) {
        let allowed = state.allowedOperations(for: me, at: now)
        let status = state.status(at: now)
        var items: [Item] = allowed.map { op in .operation(op, Self.prominence(of: op, among: allowed)) }
        let isRecipient = me == state.recipient, isIssuer = me == state.issuer
        switch (status, isRecipient, isIssuer) {
        case (.accepted, true, _): items.append(.viewInCollection)
        case (.accepted, _, true): items.append(.status(String(localized: "Accepted", bundle: .module)))
        case (.redeemed, true, _): items.append(.status(CardText.waiting(for: name(state.issuer))))
        case (.fulfilled, _, true): items.append(.status(CardText.waiting(for: name(state.recipient))))
        case (.completed, true, _), (.completed, _, true): items += [.status(CardText.status(.completed)), .history]
        default: break
        }
        self.items = items
    }

    /// Redeem, mark fulfilled and "not yet" take an optional note first.
    public static func asksForNote(_ op: CardModule.Op) -> Bool { [.redeem, .fulfill, .dispute].contains(op) }

    /// Declining and withdrawing can't be taken back: they ask first.
    public static func asksToConfirm(_ op: CardModule.Op) -> Bool { [.reject, .cancel].contains(op) }

    private static func prominence(of op: CardModule.Op, among allowed: [CardModule.Op]) -> Prominence {
        switch op {
        case .accept, .redeem, .fulfill, .confirm: .primary
        case .reject, .cancel: .destructive
        case .dispute: .secondary
        }
    }

    /// Whether the person has anything to do with the card.
    public var isEmpty: Bool { items.isEmpty }
}
