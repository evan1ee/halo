import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// Reads Coin events out of what the SDK delivers. Mapped at once: no upstream type is kept.
/// Only events that were encrypted on the wire count: the homeserver can write a cleartext event in anyone's name. Of those, one whose
/// key belongs to somebody else is dropped too, and one whose device the sender's identity didn't sign is marked unproven: the SDK
/// decrypts both and only reports it (`Origin`).
enum CoinEventExtractor {
    static let eventTypes = CoinEventType.allCases.map(\.rawValue)

    /// The SDK's default events plus the four Coin types (the patched `includeCustom` filter, ADR-0027).
    static func filter() -> TimelineFilter { .includeCustom(eventTypes: eventTypes, msgtypes: [], allCustomMsgtypes: false) }

    /// The item's own `EncryptionInfo` from the SDK's debug dump of a timeline item (`{:#?}` of `EventTimelineItem`), or nil when
    /// the SDK didn't decrypt the event; it is kept when the event is redacted. The FFI has no accessor for it; the contract test
    /// `coinLedgerEncrypted` fails if the format changes, and then nothing counts as encrypted and no ledger is read.
    ///
    /// Only whole lines at the item's own depth match. The server chooses text and relations in the dump: Rust escapes line breaks
    /// inside strings, so no text can stand for a line, and a replied-to event (a live location prints an `encryption_info` of its
    /// own) sits deeper.
    static func encryptionInfo(inDebugModel model: String) -> String? {
        let lines = model.split(separator: "\n", omittingEmptySubsequences: false)
        guard let remote = lines.firstIndex(of: "    kind: Remote("),  // l10n:exempt: SDK debug format
              let start = lines[remote...].firstIndex(of: "            encryption_info: Some("),  // l10n:exempt: SDK debug format
              let end = lines[start...].firstIndex(of: "            ),") else { return nil }
        return lines[start...end].joined(separator: "\n")
    }

    /// The sending device in an `EncryptionInfo` dump, which prints `sender_device: Some(\n "DEVICE",\n )`; nil when it isn't known.
    static func senderDevice(inEncryptionInfo model: String) -> DeviceID? {
        guard let field = model.range(of: "sender_device: Some(") else { return nil }
        let rest = model[field.upperBound...]
        guard let open = rest.firstIndex(of: "\"") else { return nil }
        let afterOpen = rest.index(after: open)
        guard let close = rest[afterOpen...].firstIndex(of: "\"") else { return nil }
        // Only whitespace may sit between `Some(` and the opening quote.
        guard rest[rest.startIndex..<open].allSatisfy(\.isWhitespace) else { return nil }
        return try? DeviceID(String(rest[afterOpen..<close]))
    }

    /// What the SDK knows about the device an event was encrypted on.
    enum Origin: Equatable {
        /// Signed by the sender's identity. Whether that identity changed is asked at each read (`IdentityChangePort`).
        case proven
        /// Unsigned or unknown, or its key came from a backup or another person, who could have made it up.
        case unproven
        /// The key is known to belong to someone other than the sender: like cleartext, the server's word only.
        case notTheirs
    }

    /// From the lax shield: the strict one gives the same answer for an unsigned device as for a person nobody has verified yet.
    static func origin(shield: ShieldState) -> Origin {
        switch shield {
        case .none: .proven
        case .red(.mismatchedSender), .grey(.mismatchedSender): .notTheirs
        case .red, .grey: .unproven
        }
    }

    /// From an `EncryptionInfo` dump, which prints `verification_state: Verified` or `Unverified(\n UnverifiedIdentity,\n )`. Any
    /// other state, one a later SDK adds included, isn't proven. Only the field's own line counts: whoever signs in chooses the device
    /// ID, which is printed before it.
    static func origin(inEncryptionInfo model: String) -> Origin {
        let lines = model.split(separator: "\n", omittingEmptySubsequences: false), field = "                    verification_state: "  // l10n:exempt: SDK debug format
        guard let start = lines.firstIndex(where: { $0.hasPrefix(field) }) else { return .unproven }
        let state = lines[start...].prefix(3).map { $0.trimmingCharacters(in: .whitespaces) }
        if state[0] == "verification_state: Verified," { return .proven }  // l10n:exempt: SDK debug format
        guard state.count == 3, state[0] == "verification_state: Unverified(", state[2] == ")," else { return .unproven }  // l10n:exempt: SDK debug format
        switch state[1] {
        case "UnverifiedIdentity,": return .proven
        case "MismatchedSender,": return .notTheirs
        default: return .unproven
        }
    }

    /// A Coin event delivered live by `Room.subscribeToMessageLikeEvents`: decrypted content and the decryption's device.
    static func event(live event: RoomMessageLikeEvent, room: RoomID) -> CoinEvent? {
        guard let encryption = event.encryptionInfo, let id = try? EventID(event.eventId), let sender = try? UserID(event.sender) else { return nil }
        let origin = origin(shield: encryption.shieldState), device = encryption.senderDeviceId.flatMap { try? DeviceID($0) }
        guard origin != .notTheirs else { return nil }
        return CoinEvent.decoded(eventID: id, room: room, sender: sender,
                                 senderDevice: device, timestamp: Int64(clamping: event.timestamp), type: event.eventType.description,
                                 contentJSON: Data(event.contentJson.utf8), isProven: origin == .proven && device != nil)
    }

    /// What a timeline item is to Coin.
    enum Reading: Equatable {
        case coin(CoinEvent)
        /// A Coin-typed event that wasn't encrypted, or whose key isn't its sender's: never an entry, and not a gap in a ledger either.
        case notTheirs(EventID)
        case none

        var event: CoinEvent? { if case .coin(let event) = self { event } else { nil } }
    }

    /// The Coin event a timeline item is, if it is one that counts.
    static func event(of item: EventTimelineItem, room: RoomID) -> CoinEvent? { read(item, room: room).event }

    /// `none` when the item isn't a Coin event (or is a local echo). Undecryptable items count only when their cleartext relation
    /// points at a ledger (`relatesTo`), which the caller checks.
    static func read(_ item: EventTimelineItem, room: RoomID) -> Reading {
        guard case .eventId(let raw) = item.eventOrTransactionId, let id = try? EventID(raw), let sender = try? UserID(item.sender),
              case .msgLike(let content) = item.content else { return .none }
        let timestamp = Int64(clamping: item.timestamp)
        let event: CoinEvent?
        switch content.kind {
        case .other(let eventType):
            let type = eventType.description
            guard eventTypes.contains(type) else { return .none }
            let debug = item.lazyProvider.debugInfo()
            guard let encryption = encryptionInfo(inDebugModel: debug.model) else { return .notTheirs(id) }
            let origin = origin(inEncryptionInfo: encryption), device = senderDevice(inEncryptionInfo: encryption)
            guard origin != .notTheirs else { return .notTheirs(id) }
            // Halo never edits Coin events: an edit's JSON never counts, so the original is read.
            let json = debug.originalJson ?? item.lazyProvider.latestJson()
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: device,
                                      timestamp: timestamp, type: type, contentJSON: json.map(self.content(ofEvent:)),
                                      isProven: origin == .proven && device != nil)
        case .redacted:
            guard let json = item.lazyProvider.latestJson(), let object = EventJSON.object(json),
                  let type = object["type"] as? String, eventTypes.contains(type) else { return .none }
            // An encrypted event deleted before it got here has the type `m.room.encrypted`: a Coin type is only visible when this
            // device decrypted the event, or when it was never encrypted.
            guard let encryption = encryptionInfo(inDebugModel: item.lazyProvider.debugInfo().model),
                  origin(inEncryptionInfo: encryption) != .notTheirs else { return .notTheirs(id) }
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: type,
                                      contentJSON: nil, isRedacted: true, relatesTo: EventJSON.reference(in: object), isProven: false)
        case .unableToDecrypt:
            guard let json = item.lazyProvider.latestJson(), let object = EventJSON.object(json), let target = EventJSON.reference(in: object) else { return .none }
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: nil,
                                      contentJSON: nil, relatesTo: target, isProven: false)
        default:
            event = nil
        }
        return event.map(Reading.coin) ?? .none
    }

    /// The `content` of an event's JSON, re-encoded canonically from a strict parse, so a fraction or a duplicate key anywhere
    /// keeps the event invalid; an empty object (`malformed` for the reducer) when the event isn't strict JSON.
    static func content(ofEvent json: String) -> Data {
        guard case .object(let event)? = try? CanonicalJSON.parse(Data(json.utf8)), let content = event["content"] else { return Data("{}".utf8) }
        return CanonicalJSON.encode(content)
    }
}
