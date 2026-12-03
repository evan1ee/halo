import Foundation
import HaloFoundation

/// `give.card`: a digital promise, privilege, gift, service or experience that one person gives another (docs/cards/PROTOCOL.md,
/// ADR-0030). The root is immutable; every lifecycle step is a notify-update (an `m.text` with `m.reference` to the root that
/// mentions the other party), so each step notifies them and stays in the room as an auditable message.
///
/// Pure and deterministic: the same events give the same card on every device of both people, whatever order they arrived in.
/// Who may do what comes only from the authenticated `sender` of each event (the issuer is the root's sender, the recipient is
/// named in the root), never from a user ID inside an operation's `data`.
public enum CardModule {
    public static let kind = InteractiveKind.card
    public static let version = 1
    public static let maximumTitleLength = 80
    public static let maximumDescriptionLength = 500
    public static let maximumNoteLength = 200

    // MARK: Wire

    /// The card's theme (docs/cards/PROTOCOL.md §4). An unknown value is kept and drawn as `.gift`.
    public enum Category: String, Codable, Sendable, CaseIterable {
        case experience, gift, service, time, privilege, challenge, mystery, friendship
    }

    /// How the card looks. `template` names one of Halo's drawn artworks (`CardArtwork`); `emoji` is an optional symbol on it.
    public struct Art: Codable, Sendable, Equatable {
        public let template: String
        public let emoji: String?
        public init(template: String, emoji: String? = nil) {
            self.template = template
            self.emoji = emoji
        }
    }

    /// The immutable root object.
    public struct Root: Codable, Sendable, Equatable {
        /// A stable identifier chosen by the issuer (lowercase UUID). The object's identity in the room stays its root event ID
        /// (PROTOCOL §4); `cardID` lets a later version recognise the same card across rooms.
        public let cardID: String
        /// The design template it was made from (`CardTemplate.id`, or `custom`).
        public let template: String
        public let category: String
        public let title: String
        public let description: String?
        public let art: Art
        public let recipient: String
        /// Milliseconds since 1970; after this the card can't be accepted or redeemed.
        public let expiresAt: Int64?
        /// One-time cards only in v1; kept for later versions (multiple uses).
        public let uses: Int?

        public init(cardID: String, template: String, category: Category, title: String, description: String?, art: Art,
                    recipient: UserID, expiresAt: Int64?) {
            self.cardID = cardID
            self.template = template
            self.category = category.rawValue
            self.title = title
            self.description = description
            self.art = art
            self.recipient = recipient.rawValue
            self.expiresAt = expiresAt
            self.uses = nil
        }

        enum CodingKeys: String, CodingKey {
            case cardID = "card_id", template, category, title, description, art, recipient, expiresAt = "expires_at", uses
        }

        /// The category to draw; unknown ones look like a gift.
        public var knownCategory: Category { Category(rawValue: category) ?? .gift }
    }

    /// The lifecycle operations (PROTOCOL §5).
    public enum Op: String, Sendable, CaseIterable, Codable {
        /// Recipient takes the card into their collection.
        case accept
        /// Recipient declines it.
        case reject
        /// Issuer withdraws it before it was accepted.
        case cancel
        /// Recipient asks to use it.
        case redeem
        /// Issuer says the promise was kept.
        case fulfill
        /// Recipient agrees it was kept: the card is used.
        case confirm
        /// Recipient says it wasn't kept yet: back to waiting for the issuer.
        case dispute
    }

    /// The optional `data` of an operation: a short note ("Saturday morning?").
    public struct OperationData: Codable, Sendable, Equatable {
        public let note: String?
        public init(note: String? = nil) { self.note = note }
    }

    // MARK: State

    /// The stored lifecycle position (PROTOCOL §5). `expired` is not stored: see `State.status(at:)`.
    public enum Phase: String, Sendable, Equatable, CaseIterable {
        case issued, accepted, rejected, cancelled, redeemed, fulfilled, completed

        /// No operation applies any more (PROTOCOL §4): only a redaction can still change the card.
        public var isFinal: Bool { self == .completed || self == .rejected || self == .cancelled }
    }

    /// What a person sees: the phase, with expiry applied at a given time.
    public enum Status: String, Sendable, Equatable, CaseIterable {
        case issued, accepted, rejected, cancelled, redeemed, fulfilled, completed, expired
    }

    public struct HistoryEntry: Sendable, Equatable, Identifiable {
        public let eventID: EventID
        public let op: Op
        public let sender: UserID
        public let timestamp: Int64
        public let note: String?
        public var id: EventID { eventID }
    }

    public struct State: Sendable, Equatable {
        public let root: Root
        public let rootEventID: EventID
        public let issuer: UserID
        public let recipient: UserID
        /// The root's `origin_server_ts`: when the card was issued.
        public let issuedAt: Int64
        public internal(set) var phase: Phase = .issued
        /// Every operation that changed the card, in protocol order: the audit trail.
        public internal(set) var history: [HistoryEntry] = []
        /// Operations that were seen but did not apply (wrong sender, wrong phase, expired, malformed): kept for diagnostics.
        public internal(set) var ignoredOperations: [EventID] = []

        public var lastChange: HistoryEntry? { history.last }

        /// The phase as seen at `now` (milliseconds): an issued or accepted card past its expiry is expired. A redemption that
        /// started before the expiry runs to its end.
        public func status(at now: Int64) -> Status {
            if let expiresAt = root.expiresAt, now > expiresAt, phase == .issued || phase == .accepted { return .expired }
            return Status(rawValue: phase.rawValue) ?? .issued
        }

        public func isExpired(at now: Int64) -> Bool { status(at: now) == .expired }

        /// The operations `user` may send now: what the card offers them as buttons. Never trusted on receipt: the reducer
        /// checks again.
        public func allowedOperations(for user: UserID, at now: Int64) -> [Op] {
            let status = status(at: now)
            if user == recipient {
                switch status {
                case .issued: return [.accept, .reject]
                case .accepted: return [.redeem]
                case .fulfilled: return [.confirm, .dispute]
                default: return []
                }
            }
            if user == issuer {
                switch status {
                case .issued: return [.cancel]
                case .redeemed: return [.fulfill]
                default: return []
                }
            }
            return []
        }
    }

    // MARK: Reading

    /// The root, when it is a valid v1 card. Doesn't know the sender: `reduce` checks that the recipient isn't the issuer.
    public static func decodeRoot(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version, let root = InteractiveCodec.data(Root.self, from: envelope),
              isValidRoot(root)
        else { return nil }
        return root
    }

    static func isValidRoot(_ root: Root) -> Bool {
        isValidCardID(root.cardID) && isValidText(root.title, limit: maximumTitleLength)
            && (root.description.map { $0.count <= maximumDescriptionLength } ?? true)
            && (try? UserID(root.recipient)) != nil
            && (root.expiresAt.map { $0 > 0 } ?? true)
            && (root.uses.map { $0 == 1 } ?? true)
            && !root.template.isEmpty && root.template.count <= 64
            && !root.art.template.isEmpty && root.art.template.count <= 64
            && (root.art.emoji.map { $0.count <= 8 } ?? true)
            && !root.category.isEmpty && root.category.count <= 32
    }

    /// The card at `root` after its operations (PROTOCOL §6). `operations` must come from `InteractiveReducer.operations`
    /// (same kind and version, not redacted, ordered, de-duplicated by `op_id`). Nil when the root is not a valid card or
    /// names its own issuer as recipient.
    public static func reduce(root event: InteractiveEvent, operations: [InteractiveEvent]) -> State? {
        guard let root = decodeRoot(event.envelope), let recipient = try? UserID(root.recipient), recipient != event.sender,
              !event.isRedacted
        else { return nil }
        var state = State(root: root, rootEventID: event.eventID, issuer: event.sender, recipient: recipient, issuedAt: event.timestamp)
        for operation in operations {
            if !apply(operation, to: &state) { state.ignoredOperations.append(operation.eventID) }
        }
        return state
    }

    /// The whole reduction for one root among any events: the shared steps 1–4, then the fold.
    ///
    /// Events from anyone but the two parties are dropped *before* de-duplication by `op_id`: otherwise a third member of the
    /// room could copy a party's `op_id` into an earlier-stamped event of their own and so suppress the real operation
    /// (PROTOCOL §8).
    public static func state(of root: InteractiveEvent, in events: [InteractiveEvent]) -> State? {
        guard let decoded = decodeRoot(root.envelope), let recipient = try? UserID(decoded.recipient) else { return nil }
        let parties: Set<UserID> = [root.sender, recipient]
        return reduce(root: root, operations: InteractiveReducer.operations(for: root, in: events.filter { parties.contains($0.sender) }))
    }

    /// Applies one operation when its sender may make it from the current phase (PROTOCOL §5, §6). `false` leaves the state
    /// as it was.
    static func apply(_ event: InteractiveEvent, to state: inout State) -> Bool {
        // Only notify-updates: a silent update would change a card without telling the other party.
        guard event.envelope.role == .notifyUpdate, let name = event.envelope.op, let op = Op(rawValue: name),
              let data = InteractiveCodec.data(OperationData.self, from: event.envelope),
              data.note.map({ $0.count <= maximumNoteLength }) ?? true
        else { return false }
        let byRecipient = event.sender == state.recipient, byIssuer = event.sender == state.issuer
        let beforeExpiry = state.root.expiresAt.map { event.timestamp <= $0 } ?? true
        let next: Phase
        switch (op, state.phase) {
        case (.accept, .issued) where byRecipient && beforeExpiry: next = .accepted
        case (.reject, .issued) where byRecipient: next = .rejected
        case (.cancel, .issued) where byIssuer: next = .cancelled
        case (.redeem, .accepted) where byRecipient && beforeExpiry: next = .redeemed
        case (.fulfill, .redeemed) where byIssuer: next = .fulfilled
        case (.confirm, .fulfilled) where byRecipient: next = .completed
        case (.dispute, .fulfilled) where byRecipient: next = .redeemed
        default: return false
        }
        state.phase = next
        state.history.append(HistoryEntry(eventID: event.eventID, op: op, sender: event.sender, timestamp: event.timestamp, note: data.note))
        return true
    }

    public static func isValidText(_ text: String, limit: Int) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= limit
    }

    static func isValidCardID(_ id: String) -> Bool {
        (8...64).contains(id.count) && id.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    // MARK: Writing

    /// What other clients show for a new card, and what the recipient's notification says (English, D129).
    public static func fallback(_ root: Root, recipientName: String) -> String {
        var body = "🎁 A card for \(recipientName): \(root.title)"  // l10n:exempt: message body sent to other clients
        if let description = root.description?.trimmingCharacters(in: .whitespacesAndNewlines), !description.isEmpty {
            body += " — \(description)"
        }
        return body
    }

    /// The sentence of an operation, from the sender's side (the sender's name is shown before it).
    public static func fallback(_ op: Op, title: String, note: String?) -> String {
        // l10n:exempt: message bodies sent to other clients
        let sentence = switch op {
        case .accept: "✅ accepted the card “\(title)”"  // l10n:exempt: message body sent to other clients
        case .reject: "🚫 declined the card “\(title)”"  // l10n:exempt: message body sent to other clients
        case .cancel: "↩️ withdrew the card “\(title)”"  // l10n:exempt: message body sent to other clients
        case .redeem: "🎟️ would like to use the card “\(title)”"  // l10n:exempt: message body sent to other clients
        case .fulfill: "🤝 fulfilled the card “\(title)” — please confirm"  // l10n:exempt: message body sent to other clients
        case .confirm: "🎉 confirmed the card “\(title)” was fulfilled"  // l10n:exempt: message body sent to other clients
        case .dispute: "⏳ says the card “\(title)” isn't fulfilled yet"  // l10n:exempt: message body sent to other clients
        }
        guard let note = note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty else { return sentence }
        return sentence + ": " + note
    }

    /// A new card for `root.recipient`. The root mentions the recipient, so they are notified even in a group chat.
    public static func outgoingRoot(_ root: Root, recipientName: String) throws(HaloError) -> OutgoingInteractive {
        guard isValidRoot(root), let recipient = try? UserID(root.recipient) else { throw .invalidInput("CARD") }
        return OutgoingInteractive(role: .root, body: fallback(root, recipientName: recipientName), mentions: [recipient],
                                   payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }

    /// One lifecycle step on the card at `rootEvent`, mentioning `counterpart` (the other party), who is notified.
    public static func outgoingOperation(_ op: Op, title: String, note: String?, counterpart: UserID, rootEvent: EventID,
                                         opID: String) throws(HaloError) -> OutgoingInteractive {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = trimmed?.isEmpty == false ? trimmed : nil
        guard note.map({ $0.count <= maximumNoteLength }) ?? true else { throw .invalidInput("CARD_NOTE") }
        return OutgoingInteractive(
            role: .notifyUpdate, body: fallback(op, title: title, note: note), mentions: [counterpart], relatesTo: rootEvent,
            payload: try InteractiveCodec.encode(kind: kind, version: version, op: op.rawValue, opID: opID, data: OperationData(note: note)))
    }
}

extension InteractiveKind {
    public static let card = InteractiveKind(rawValue: "give.card")
}
