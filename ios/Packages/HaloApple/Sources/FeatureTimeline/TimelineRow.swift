import Foundation
import HaloDesignSystem
import HaloApplication
import HaloBotRendering
import HaloDomain
import HaloFoundation
import Observation

/// One displayed row. Text is prepared here so the view only lays it out.
public struct TimelineRow: Equatable, Identifiable, Sendable {
    public enum Style: Equatable, Sendable { case message, ownMessage, notice, emote, placeholder, state, divider, marker }
    /// Why a `.placeholder` row stands where the message would.
    public enum Placeholder: Equatable, Sendable { case deleted, unreadable, unsupported }

    /// A message of the conversation (not a room event, divider or marker).
    public var isConversation: Bool { [.message, .ownMessage, .notice, .emote, .placeholder].contains(style) }
    public let id: String
    public let style: Style
    public let sender: String?
    public let text: String
    /// An image to show above the text (the filename or caption), loaded through the view model.
    public let image: Image?
    /// "Sending…" or "Not sent" for an own message that the server hasn't confirmed; `nil` once it is sent.
    public var status: String?
    /// The state of an own message for the indicator beside its time, the same for text, photos, files and stickers;
    /// `nil` for everyone else's messages and for room events.
    public var delivery: Delivery?

    /// Telegram-style: sending is a small spinner, sent a circle with a check, read the readers' pictures instead of the check.
    public enum Delivery: Equatable, Sendable {
        case sending
        /// `recoverable`: the send queue will retry by itself.
        case failed(recoverable: Bool)
        case sent
        /// Someone has read up to this message (`seenBy` > 0).
        case read

        init(sendState: SendState, readCount: Int) {
            switch sendState {
            case .sending: self = .sending
            case .failed(let recoverable): self = .failed(recoverable: recoverable)
            case .sent: self = readCount > 0 ? .read : .sent
            }
        }
    }
    /// Set for confirmed events only: reactions, edits and deletes need it.
    public let eventID: EventID?
    public let isOwn: Bool
    public let reactions: [Chip]
    /// The quoted message, shown above the text of a reply.
    public let reply: Reply?
    /// Styled text for a message that came with an HTML body; the view shows `text` otherwise.
    public let styled: AttributedString?
    /// Structured rich blocks (code blocks, spoilers, tables, nested lists, quotes) when `formatted_body` needs them;
    /// `nil` for plain text and simple inline formatting so the common path stays a single `Text`.
    public let richText: RichTextDocument?
    /// The local ID of an own message whose sending failed; the user can retry or delete it.
    public var failedLocalID: String?
    /// What the person can do about a failed message beyond retrying: send it anyway after accepting the risk.
    public var canSendAnyway = false
    /// A sticker: its image is shown without a bubble or caption (`text` is the accessibility label).
    public let isSticker: Bool
    /// A file attachment, shown as a tile that opens in Quick Look.
    public let file: FileTile?
    /// An audio file or voice message, played inline in the bubble.
    public let audio: Audio?
    /// A video attachment, shown as an inline poster that opens the full-screen player.
    public let video: Video?
    /// A shared location (`m.location`), shown as a static map snapshot card that opens in Apple Maps.
    public let location: Location?
    /// A live location beacon (`org.matrix.msc3672.beacon_info` + latest `beacon`).
    public let liveLocation: LiveLocation?
    /// An interactive poll (`m.poll.start`).
    public let poll: PollDetails?
    /// Forwardable content for this message (`nil` for polls, redacted, UTD, state, or unconfirmed items).
    public let forwardPayload: ForwardPayload?

    /// What "View source" shows for a text message: the sender, the event and both bodies, untouched.
    public struct Source: Equatable, Sendable {
        public let sender: String?
        public let eventID: String?
        public let body: String
        public let formattedBody: String?

        /// Plain-text representation for Copy and Share in "View source".
        public var formattedText: String {
            var parts: [String] = []
            if let sender { parts.append("Sender: \(sender)") }  // l10n:exempt: technical source view
            if let eventID { parts.append("Event: \(eventID)") }  // l10n:exempt: technical source view
            parts.append("Body:\n\(body)")  // l10n:exempt: technical source view
            if let formattedBody { parts.append("Formatted body (HTML):\n\(formattedBody)") }  // l10n:exempt: technical source view
            return parts.joined(separator: "\n\n")
        }
    }

    /// Set for `.placeholder` rows.
    public var placeholder: Placeholder?
    /// Set for `.unreadable` placeholders: why, and what could help.
    public var unreadable: UnreadableMessage?
    /// The button this row shows. Set per snapshot, after the row cache, because only one row of a run has it.
    public var unlockAction: UnreadableMessage.Action?
    /// Set for text messages and notices.
    public let source: Source?
    /// The interactive object this message is the root of, with every loaded update applied (ADR-0028); `nil` for other
    /// messages. Set per snapshot, after the row cache, because it depends on other items.
    public var interactive: InteractiveTimelineState.Object?
    /// This message is one lifecycle step of a Halo Card (a notify-update, ADR-0030): the view draws the compact step chip instead of
    /// its text, which stays the body other apps show. `nil` for every other message. Set per snapshot, like `interactive`.
    public var cardStep: CardStep?
    /// The LifeShare snapshot of a `one.mbm.halo.life.*` message (ADR-0029); the view draws its card instead of `text`, which
    /// stays the body other apps show (and the accessibility fallback). Independent of `interactive`.
    public var life: LifeTimelineContent?
    /// A card, list, ledger, wheel or LifeShare message whose sender can't be told (`TimelineEvent.isUnproven`): its text shows with a
    /// line that says so.
    public var isUnproven = false
    /// A snapshot draws its card instead of the text; a newer schema keeps the text and adds the "update Halo" hint.
    public var showsLifeCard: Bool { if !isUnproven, case .snapshot = life { true } else { false } }
    /// A Halo Badge notice (ADR-0033): the view draws a compact badge chip instead of `text`, which stays the body other apps show.
    public var badgeNotice: HaloBadgeNoticeRef?
    /// A later revision of the same snapshot from the same sender is loaded: the card says "Updated".
    public var lifeSuperseded = false
    /// The first message of the thread this one is a reply in; `nil` outside threads. Set per snapshot, like `interactive`.
    public var threadRoot: EventID?
    /// The first of neighbouring replies in one thread: the view says above it that they are in a thread.
    public var startsThreadStretch = false
    /// How many replies the thread this message starts has; the view offers to open it.
    public var threadReplies = 0
    /// Who wrote the latest of those replies, as far as they are loaded; empty when nobody is known.
    public var threadFaces: [ThreadFace] = []
    public static let maxThreadFaces = 3

    public struct ThreadFace: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let avatar: MediaRef?
    }
    /// The sender's profile picture, for someone else's message; the view shows their initial until it loads.
    public var avatar: MediaRef?
    /// Someone else's message that follows their previous one closely: the view leaves out the name and picture (one group).
    public var continuesRun = false
    /// The last message of a group: the view shows its time (`time`) under it.
    public var endsRun = true
    /// When it was sent, as a short time ("9:41 AM"); set for messages.
    public var time: String?
    /// Full sent timestamp for Message Info.
    public var timestamp: Date?
    /// Matrix user ID of the sender (`@alice:example.org`), for Message Info.
    public var senderID: String?
    /// Raw Matrix event type (`m.room.message`, `m.sticker`, …), for Message Info.
    public var eventType: String?
    /// The text was edited; "View edit history" is offered.
    public var isEdited = false
    /// Whether this row may display inline read-receipt indicators in the timeline.
    /// `buildRows(_:)` enables this only on the latest conversation message; older messages
    /// retain `seenBy` and `allReaders` for Message Info.
    public var showsReadStatus = true
    /// The state shown under an own message. Confirmed status ("sent" checkmark or "read" avatars)
    /// shows only on the latest message (`showsReadStatus == true`); anything still sending or
    /// failed keeps its own mark wherever it is, so an unconfirmed message never looks confirmed.
    public var shownDelivery: Delivery? {
        switch delivery {
        case .sent:
            (showsReadStatus && endsRun) ? .sent : nil
        case .read:
            showsReadStatus ? .read : nil
        case .sending, .failed:
            delivery
        case nil:
            nil
        }
    }
    /// How many other people's newest read receipt is on this confirmed message; 0 for unsent/room events.
    public var seenBy = 0
    /// All of them, for the list behind the avatars and Message Info; ordered newest-read first (matching Element Web).
    public var allReaders: [Reader] = []
    /// The first three, for the avatars under the message.
    public var readers: [Reader] { Array(allReaders.prefix(3)) }
    /// "Seen" / "Seen by 3" for the footer of a confirmed message someone has read; `nil` otherwise.
    public var seenLabel: String? { seenBy == 0 ? nil : seenBy == 1 ? String(localized: "Seen", bundle: .module) : String(localized: "Seen by \(seenBy)", bundle: .module) }

    public struct Reader: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let avatar: MediaRef?
        /// Exact time the server recorded this read receipt, when available.
        public let readAt: Date?

        public init(id: String, name: String, avatar: MediaRef? = nil, readAt: Date? = nil) {
            self.id = id
            self.name = name
            self.avatar = avatar
            self.readAt = readAt
        }
    }

    public struct FileTile: Equatable, Sendable {
        public let kind: MediaKind
        public let name: String
        /// For example "PDF · 1.2 MB" or "0:42 · 3.4 MB".
        public let detail: String
        public let ref: MediaRef
        public let size: Int?
        /// A video's own still picture, shown above the tile (when the sender attached one).
        public let thumbnail: Image?
    }

    public struct Audio: Equatable, Sendable {
        public let ref: MediaRef
        public let name: String
        public let mimeType: String?
        public let size: Int?
        public let duration: TimeInterval?
        public let isVoice: Bool
        /// Normalised `[0, 1]` waveform samples from MSC1767 metadata, when provided by the sender.
        public let waveform: [Float]?

        public init(
            ref: MediaRef, name: String, mimeType: String? = nil, size: Int? = nil,
            duration: TimeInterval? = nil, isVoice: Bool = false, waveform: [Float]? = nil
        ) {
            self.ref = ref
            self.name = name
            self.mimeType = mimeType
            self.size = size
            self.duration = duration
            self.isVoice = isVoice
            self.waveform = waveform
        }
    }

    public struct Video: Equatable, Sendable {
        public let ref: MediaRef
        public let filename: String
        public let caption: String?
        public let mimeType: String?
        public let size: Int?
        public let duration: TimeInterval?
        public let aspectRatio: Double
        public let thumbnail: Image?
        public let blurhash: String?
        public let isOwn: Bool

        public init(
            ref: MediaRef, filename: String, caption: String? = nil, mimeType: String? = nil,
            size: Int? = nil, duration: TimeInterval? = nil, aspectRatio: Double = VideoDisplayMetrics.defaultAspectRatio,
            thumbnail: Image? = nil, blurhash: String? = nil, isOwn: Bool = false
        ) {
            self.ref = ref
            self.filename = filename
            self.caption = caption
            self.mimeType = mimeType
            self.size = size
            self.duration = duration
            self.aspectRatio = aspectRatio
            self.thumbnail = thumbnail
            self.blurhash = blurhash
            self.isOwn = isOwn
        }
    }

    public struct Location: Equatable, Sendable {
        public let latitude: Double
        public let longitude: Double
        public let title: String
        public let subtitle: String
        public let mapsURL: URL?

        public init(latitude: Double, longitude: Double, title: String, subtitle: String, mapsURL: URL?) {
            self.latitude = latitude
            self.longitude = longitude
            self.title = title
            self.subtitle = subtitle
            self.mapsURL = mapsURL
        }
    }

    public struct LiveLocation: Equatable, Sendable {
        public let isActive: Bool
        public let startedAt: Date
        public let expiresAt: Date
        public let lastUpdatedAt: Date?
        public let updateCount: Int
        public let title: String
        public let subtitle: String?
        public let latitude: Double?
        public let longitude: Double?
        public let mapsURL: URL?
        public let isOwn: Bool

        public init(
            isActive: Bool,
            startedAt: Date,
            expiresAt: Date,
            lastUpdatedAt: Date?,
            updateCount: Int,
            title: String,
            subtitle: String?,
            latitude: Double?,
            longitude: Double?,
            mapsURL: URL?,
            isOwn: Bool
        ) {
            self.isActive = isActive
            self.startedAt = startedAt
            self.expiresAt = expiresAt
            self.lastUpdatedAt = lastUpdatedAt
            self.updateCount = updateCount
            self.title = title
            self.subtitle = subtitle
            self.latitude = latitude
            self.longitude = longitude
            self.mapsURL = mapsURL
            self.isOwn = isOwn
        }
    }

    /// One step of a card as the chat shows it.
    public struct CardStep: Equatable, Sendable {
        public let op: CardModule.Op
        /// The card's root event.
        public let root: EventID
        /// Who took the step.
        public let actor: UserID?
        /// The card's title, once its root is loaded.
        public let cardTitle: String?
        public let note: String?
        /// False when the card is known and its rules didn't apply this step (a forged, duplicate or late step).
        public var isApplied = true
    }

    /// Whether the row shows its `text` in a bubble. A sticker never does, nor does a file tile, audio bubble, video poster, poll card or location card, and neither does an image whose
    /// body is just its file name ("photo.jpg", which clients put in `body` when there is no caption); a real caption is shown.
    public var showsText: Bool { !isSticker && file == nil && audio == nil && video == nil && location == nil && liveLocation == nil && poll == nil && !showsInteractiveCard && cardStep == nil && !showsLifeCard && badgeNotice == nil && !(image != nil && Self.looksLikeFilename(text)) }

    /// Dice, effects, lists, ledgers, cards, Coin transfer notices and Lucky Wheels
    /// draw a card instead of their fallback text; other kinds show the text.
    public var showsInteractiveCard: Bool {
        switch interactive {
        case .dice, .effect, .list, .ledger, .card, .coinTransfer, .wheel: true
        default: false
        }
    }

    /// A root from a newer Halo: its text shows with a note to update.
    public var needsNewerHalo: Bool { interactive == .fallback(.newerVersion) }

    /// Whether a plain text message consists solely of 1–3 native Unicode emoji and renders jumbo-sized without a bubble fill.
    public var isJumboEmoji: Bool {
        showsText && image == nil && file == nil && audio == nil && video == nil && location == nil && poll == nil && NativeEmoji.isEmojiOnly(text, maxCount: 3)
    }

    /// The KLIPY GIF or sticker this message is, when its whole text is one KLIPY media link.
    public var klipyURL: URL? {
        guard style == .message || style == .ownMessage, showsText, image == nil else { return nil }
        return KlipyLink.mediaURL(in: text)
    }

    /// The web link a preview card is for: the first one in a confirmed plain text message. Never for
    /// a notice (automated senders write those), an emote, a photo or file caption, a GIF, a jumbo emoji, or a message still sending.
    public var linkPreviewLink: URL? {
        guard style == .message || style == .ownMessage, eventID != nil, showsText, image == nil,
              !isJumboEmoji, klipyURL == nil else { return nil }
        return LinkPreviewLinks.firstLink(in: text)
    }

    /// Whether the user can edit this row's text (own confirmed text message; never photos, files, audio, video, polls, locations or stickers).
    /// A LifeShare snapshot is immutable: it is never edited, only shared again as a new revision.
    public var canEdit: Bool { isOwn && style == .ownMessage && eventID != nil && image == nil && file == nil && audio == nil && video == nil && location == nil && poll == nil && !isSticker && life == nil }

    /// Whether this confirmed message can be forwarded to another chat.
    public var canForward: Bool { eventID != nil && forwardPayload != nil }

    /// Whether the row can be one of several selected messages: a confirmed message, notice or emote.
    /// Never a state event, a day separator, a marker, a deleted or unreadable placeholder, or a message still sending.
    public var isSelectable: Bool { eventID != nil && [.message, .ownMessage, .notice, .emote].contains(style) }

    /// The text "Copy" puts on the pasteboard, or `nil` when the message has none to copy (a file, audio, sticker, or a photo
    /// without a caption). The same rule for one message in its action sheet and for several selected ones.
    public var copyableText: String? {
        guard file == nil, audio == nil, !isSticker else { return nil }
        if let video { return video.caption }
        return source?.body ?? (showsText ? text : nil)
    }

    /// Whether a reply's quote sits inside its text bubble: only when that bubble is all the message shows. A photo,
    /// sticker, file, GIF or jumbo emoji has no bubble of its own around it, so its quote gets a small bubble above it.
    /// `showsKlipyMedia` is the row's display choice, which decides whether the text bubble is drawn.
    public func quotesReplyInTextBubble(showsKlipyMedia: Bool) -> Bool {
        guard reply != nil, image == nil, showsText, !isJumboEmoji else { return false }
        if klipyURL != nil, showsKlipyMedia { return false }
        return true
    }

    /// Whether the way into the thread is the last line of the message's own text bubble. Anything else that starts a thread (a
    /// photo, a card, text without a bubble) has it as a chip below.
    func holdsThreadRow(style: HaloTextBubbleStyle, showsKlipyMedia: Bool) -> Bool {
        guard threadReplies > 0, eventID != nil, self.style == .message || self.style == .ownMessage, style != .bare else { return false }
        return showsText && !isJumboEmoji && !(klipyURL != nil && showsKlipyMedia)
    }

    static func looksLikeFilename(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace), let dot = trimmed.lastIndex(of: "."), dot != trimmed.startIndex else { return false }
        let ext = trimmed[trimmed.index(after: dot)...]
        return (1...5).contains(ext.count) && ext.allSatisfy { $0.isLetter || $0.isNumber } && ext.contains(where: \.isLetter)
    }

    public struct Reply: Equatable, Sendable {
        /// The quoted message, so a tap can scroll to it when it is in the loaded timeline.
        public let eventID: EventID?
        public let sender: String?
        /// `nil` when the original isn't available; the view then says so.
        public let snippet: String?
    }

    public struct Chip: Equatable, Sendable, Identifiable {
        public var id: String { key }
        public let key: String
        public let count: Int
        public let reactedByMe: Bool
    }

    public struct Image: Equatable, Sendable {
        public let ref: MediaRef
        /// Precomputed inline thumbnail reference (`info.thumbnail_file` / `info.thumbnail_url`), when the sender included one.
        public let thumbnailRef: MediaRef?
        /// Whether this photo was sent by the signed-in user (cached locally under `MediaFormat::File` by the SDK).
        public let isOwn: Bool
        /// Width / height, when the sender gave dimensions; the view falls back to 4:3.
        public let aspectRatio: Double?
        /// Optional BlurHash placeholder string (`xyz.amorgan.blurhash`), when provided by the sender.
        public let blurhash: String?

        public init(
            ref: MediaRef, aspectRatio: Double?, blurhash: String? = nil,
            thumbnailRef: MediaRef? = nil, isOwn: Bool = false
        ) {
            self.ref = ref
            self.thumbnailRef = thumbnailRef
            self.isOwn = isOwn
            self.aspectRatio = aspectRatio
            self.blurhash = blurhash
        }
    }

    init(
        id: String, style: Style, sender: String?, text: String, image: Image? = nil, status: String? = nil,
        eventID: EventID? = nil, isOwn: Bool = false, reactions: [Chip] = [], reply: Reply? = nil, styled: AttributedString? = nil,
        richText: RichTextDocument? = nil,
        failedLocalID: String? = nil, isSticker: Bool = false, file: FileTile? = nil, audio: Audio? = nil, video: Video? = nil, location: Location? = nil, liveLocation: LiveLocation? = nil, poll: PollDetails? = nil, forwardPayload: ForwardPayload? = nil, source: Source? = nil, placeholder: Placeholder? = nil
    ) {
        self.placeholder = placeholder
        self.source = source
        self.forwardPayload = forwardPayload
        self.poll = poll
        self.liveLocation = liveLocation
        self.location = location
        self.video = video
        self.audio = audio
        self.file = file
        self.failedLocalID = failedLocalID
        self.isSticker = isSticker
        self.richText = richText
        self.styled = styled
        self.reply = reply
        self.eventID = eventID
        self.isOwn = isOwn
        self.reactions = reactions
        self.status = status
        self.id = id
        self.style = style
        self.sender = sender
        self.text = text
        self.image = image
    }
}
