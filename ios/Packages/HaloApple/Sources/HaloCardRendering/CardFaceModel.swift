import Foundation
import HaloDomain
import HaloFoundation

/// Everything `HaloCardFace` draws, prepared: titles, names, expiry and status. Built from a card's state at a given moment, so
/// the face has no logic of its own.
public struct CardFaceModel: Equatable, Sendable {
    public let title: String
    public let description: String?
    public let emoji: String?
    public let category: CardModule.Category
    public let artwork: CardArtwork
    public let issuer: String
    public let recipient: String
    public let expiresAt: Date?
    public let status: CardModule.Status
    /// Set while the card waits for a person: its recipient, once redeemed it is the issuer.
    public let waitingFor: String?
    /// The card's root event when the face draws a sent card (nil for the designer's preview): the shimmer of a new card plays
    /// once per card while the app runs, not again each time the card scrolls back into view.
    public var cardKey: String?

    public init(title: String, description: String?, emoji: String?, category: CardModule.Category, artwork: CardArtwork,
                issuer: String, recipient: String, expiresAt: Date?, status: CardModule.Status, waitingFor: String? = nil) {
        self.title = title
        self.description = description
        self.emoji = emoji
        self.category = category
        self.artwork = artwork
        self.issuer = issuer
        self.recipient = recipient
        self.expiresAt = expiresAt
        self.status = status
        self.waitingFor = waitingFor
    }

    /// The face of `state` at `now` (milliseconds). `name` gives the words for a person ("You", a display name).
    public init(state: CardModule.State, at now: Int64, name: (UserID) -> String) {
        let root = state.root
        let status = state.status(at: now)
        let waiting: String? = switch status {
        case .redeemed: name(state.issuer)
        case .fulfilled: name(state.recipient)
        default: nil
        }
        self.init(title: root.title, description: root.description, emoji: root.art.emoji,
                  category: root.knownCategory, artwork: CardArtwork.resolve(root.art.template, category: root.knownCategory),
                  issuer: name(state.issuer), recipient: name(state.recipient),
                  expiresAt: root.expiresAt.map { Date(timeIntervalSince1970: Double($0) / 1000) }, status: status, waitingFor: waiting)
        cardKey = state.rootEventID.rawValue
    }

    /// "Expires 12 Dec 2026" / "Expired 3 Dec 2026"; nil without an expiry, or once the card can no longer expire.
    public var expiryLine: String? {
        guard let expiresAt else { return nil }
        let day = expiresAt.formatted(date: .abbreviated, time: .omitted)
        switch status {
        case .expired: return String(localized: "Expired \(day)", bundle: .module)
        case .issued, .accepted: return String(localized: "Expires \(day)", bundle: .module)
        default: return nil
        }
    }

    /// "Until Jan 31" for a card that can be used up to that day.
    public var untilLine: String? {
        guard status == .accepted, let expiresAt else { return nil }
        return String(localized: "Until \(expiresAt.formatted(.dateTime.month(.abbreviated).day()))", bundle: .module)
    }

    /// The other person of a card on one side of the collection: "From Alex", "To Sam".
    public func party(on side: CardCollection.Side) -> String {
        side == .received ? String(localized: "From \(issuer)", bundle: .module) : String(localized: "To \(recipient)", bundle: .module)
    }

    /// "From Alex · To Sam".
    public var fromTo: String { String(localized: "From \(issuer) · To \(recipient)", bundle: .module) }

    /// One spoken description of the card: title, status, from and to, expiry, and who it waits for.
    public var accessibilityLabel: String {
        var parts = [title, CardText.status(status), fromTo]
        if let waitingFor { parts.append(CardText.waiting(for: waitingFor)) }
        if let expiryLine { parts.append(expiryLine) }
        return parts.joined(separator: ", ")
    }
}
