import Foundation
import HaloApplication
import HaloCardRendering
import HaloDomain
import HaloFoundation
import Observation

/// Someone a card can be given to.
public struct CardRecipient: Identifiable, Sendable, Hashable {
    public let id: UserID
    public let name: String

    public init(id: UserID, name: String) {
        self.id = id
        self.name = name
    }
}

/// What the designer needs to know about the chat it was opened from.
public struct CardRoomContext: Sendable, Equatable {
    /// The other joined members: the signed-in person is never in it.
    public let recipients: [CardRecipient]
    public let isDirect: Bool
    /// `nil` while unknown.
    public let isEncrypted: Bool?

    public init(recipients: [CardRecipient], isDirect: Bool, isEncrypted: Bool?) {
        self.recipients = recipients
        self.isDirect = isDirect
        self.isEncrypted = isEncrypted
    }
}

/// The Card Designer of one chat (CARDS FR-C1): the template, the words, the look, the recipient and an optional expiry, with a
/// live preview. Sending hands a `CardCoordinator.Draft` to the coordinator, which validates it again and queues the root.
@MainActor @Observable
public final class CardDesignerViewModel {
    public private(set) var templates = CardTemplate.all
    public private(set) var selectedTemplate = CardTemplate.custom
    public var title = ""
    public var cardDescription = ""
    public var category = CardModule.Category.gift
    public var artwork = CardArtwork.rose
    public var emoji = "🎁" {
        didSet { if emoji.count > 1 { emoji = String(emoji.suffix(1)) } }  // one symbol: the newest typed
    }
    public var recipient: CardRecipient?
    public var hasExpiry = false
    /// The day the card stops being usable; it expires at the end of that day.
    public var expiryDay: Date
    public private(set) var context: CardRoomContext?
    public private(set) var isSending = false
    public private(set) var error: String?

    public static let suggestedEmoji = ["🎁", "💌", "☕️", "🍰", "🎬", "🌹", "⭐️", "🫶"]

    /// Quick expiry presets offered when expiry is enabled (`CARDS FR-C1`).
    public enum ExpiryPreset: String, CaseIterable, Identifiable, Sendable {
        case oneWeek
        case oneMonth
        case threeMonths

        public var id: String { rawValue }

        public func date(from now: Date, calendar: Calendar) -> Date {
            let start = calendar.startOfDay(for: now)
            switch self {
            case .oneWeek: return calendar.date(byAdding: .day, value: 7, to: start) ?? now
            case .oneMonth: return calendar.date(byAdding: .month, value: 1, to: start) ?? now
            case .threeMonths: return calendar.date(byAdding: .month, value: 3, to: start) ?? now
            }
        }
    }

    private let coordinator: CardCoordinator
    private let me: UserID
    private let room: RoomID
    private let loadContext: @Sendable () async -> CardRoomContext?
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    public init(coordinator: CardCoordinator, me: UserID, room: RoomID, loadContext: @escaping @Sendable () async -> CardRoomContext?,
                now: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar = .current) {
        self.coordinator = coordinator
        self.me = me
        self.room = room
        self.loadContext = loadContext
        self.now = now
        self.calendar = calendar
        expiryDay = calendar.date(byAdding: .day, value: 7, to: now()) ?? now()
    }

    // MARK: Loading

    /// Reads the chat's members; in a direct chat the other person is the recipient.
    public func load() async {
        guard context == nil else { return }
        let loaded = await loadContext()
        context = loaded
        if recipient == nil, let loaded, loaded.recipients.count == 1 { recipient = loaded.recipients.first }
    }

    /// A direct chat has one possible recipient, so there's nothing to pick.
    public var picksRecipient: Bool { !(context?.isDirect ?? true) && (context?.recipients.count ?? 0) > 1 }
    public var isEncryptionNoticeShown: Bool { context?.isEncrypted == false }

    // MARK: Editing

    /// Fills the fields from `template`; a custom card keeps what is typed and only resets nothing else.
    public func select(_ template: CardTemplate) {
        selectedTemplate = template
        guard !template.isCustom else { return }
        title = template.title
        cardDescription = template.description
        category = template.category
        artwork = template.artwork
        emoji = template.emoji
    }

    /// The category decides the artwork until one is picked on purpose.
    public func choose(category: CardModule.Category) {
        let wasDefault = artwork == CardArtwork.defaultArtwork(for: self.category)
        self.category = category
        if wasDefault { artwork = CardArtwork.defaultArtwork(for: category) }
    }

    // MARK: Validation

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedDescription: String { cardDescription.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var titleCharacterCount: Int { trimmedTitle.count }
    public var descriptionCharacterCount: Int { trimmedDescription.count }

    /// The preset matching `expiryDay`, if any (compared by calendar day).
    public var activeExpiryPreset: ExpiryPreset? {
        guard hasExpiry else { return nil }
        return ExpiryPreset.allCases.first {
            calendar.isDate($0.date(from: now(), calendar: calendar), inSameDayAs: expiryDay)
        }
    }

    /// Sets `expiryDay` from a quick preset and turns expiry on.
    public func apply(expiryPreset: ExpiryPreset) {
        hasExpiry = true
        expiryDay = expiryPreset.date(from: now(), calendar: calendar)
    }

    public var titleMessage: String? {
        trimmedTitle.count > CardModule.maximumTitleLength
            ? String(localized: "A title can have \(CardModule.maximumTitleLength) characters at most.", bundle: .module) : nil
    }

    public var descriptionMessage: String? {
        trimmedDescription.count > CardModule.maximumDescriptionLength
            ? String(localized: "A description can have \(CardModule.maximumDescriptionLength) characters at most.", bundle: .module) : nil
    }

    /// The exact moment the card expires: the end of the chosen day in the person's time zone.
    public var expiresAt: Date? {
        guard hasExpiry, let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: expiryDay)) else { return nil }
        return nextDay.addingTimeInterval(-1)
    }

    /// The days that can be chosen: today and later.
    public var expiryRange: PartialRangeFrom<Date> { calendar.startOfDay(for: now())... }

    public var canSend: Bool {
        !isSending && CardModule.isValidText(title, limit: CardModule.maximumTitleLength)
            && trimmedDescription.count <= CardModule.maximumDescriptionLength && recipient != nil
            && (expiresAt.map { $0 > now() } ?? true)
    }

    // MARK: Preview

    /// The card as it will look.
    public var preview: CardFaceModel {
        CardFaceModel(title: trimmedTitle, description: trimmedDescription.isEmpty ? nil : trimmedDescription,
                      emoji: emoji.isEmpty ? nil : emoji, category: category, artwork: artwork, issuer: String(localized: "You", bundle: .module),
                      recipient: recipient?.name ?? String(localized: "Someone", bundle: .module), expiresAt: expiresAt, status: .issued)
    }

    // MARK: Sending

    /// Queues the card in the chat; `true` once it is queued, else `error` says why.
    @discardableResult
    public func send() async -> Bool {
        guard canSend, let recipient else { return false }
        isSending = true
        error = nil
        defer { isSending = false }
        let draft = CardCoordinator.Draft(
            template: selectedTemplate.id, category: category, title: title, description: cardDescription,
            art: CardModule.Art(template: artwork.rawValue, emoji: emoji.isEmpty ? nil : emoji),
            recipient: recipient.id, recipientName: recipient.name, expiresAt: expiresAt)
        do {
            try await coordinator.issue(draft, issuer: me, in: room)
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .sendInteractive)
            return false
        }
    }
}
