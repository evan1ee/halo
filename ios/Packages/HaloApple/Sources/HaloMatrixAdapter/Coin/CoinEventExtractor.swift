import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// Reads Coin events out of what the SDK delivers. Mapped at once: no upstream type is kept.
/// Only events that were encrypted on the wire count: the homeserver can write a cleartext event in anyone's name, and an entry
/// such as the issuer's `takeover` is valid from any device, so the reducer couldn't tell a forged one.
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

    /// A Coin event delivered live by `Room.subscribeToMessageLikeEvents`: decrypted content and the decryption's device.
    static func event(live event: RoomMessageLikeEvent, room: RoomID) -> CoinEvent? {
        guard event.encryptionInfo != nil, let id = try? EventID(event.eventId), let sender = try? UserID(event.sender) else { return nil }
        return CoinEvent.decoded(eventID: id, room: room, sender: sender,
                                 senderDevice: event.encryptionInfo?.senderDeviceId.flatMap { try? DeviceID($0) },
                                 timestamp: Int64(clamping: event.timestamp), type: event.eventType.description,
                                 contentJSON: Data(event.contentJson.utf8))
    }

    /// What a timeline item is to Coin.
    enum Reading: Equatable {
        case coin(CoinEvent)
        /// A Coin-typed event that wasn't encrypted: never an entry, and not a gap in a ledger either.
        case cleartext(EventID)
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
            guard let encryption = encryptionInfo(inDebugModel: debug.model) else { return .cleartext(id) }
            // Halo never edits Coin events: an edit's JSON never counts, so the original is read.
            let json = debug.originalJson ?? item.lazyProvider.latestJson()
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: senderDevice(inEncryptionInfo: encryption),
                                      timestamp: timestamp, type: type, contentJSON: json.map(self.content(ofEvent:)))
        case .redacted:
            guard let json = item.lazyProvider.latestJson(), let object = jsonObject(json),
                  let type = object["type"] as? String, eventTypes.contains(type) else { return .none }
            // An encrypted event deleted before it got here has the type `m.room.encrypted`: a Coin type is only visible when this
            // device decrypted the event, or when it was never encrypted.
            guard encryptionInfo(inDebugModel: item.lazyProvider.debugInfo().model) != nil else { return .cleartext(id) }
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: type,
                                      contentJSON: nil, isRedacted: true, relatesTo: reference(in: object))
        case .unableToDecrypt:
            guard let json = item.lazyProvider.latestJson(), let object = jsonObject(json), let target = reference(in: object) else { return .none }
            event = CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: nil,
                                      contentJSON: nil, relatesTo: target)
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

    private static func jsonObject(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// The cleartext `m.reference` target of an event (kept outside the ciphertext in encrypted rooms).
    private static func reference(in event: [String: Any]) -> EventID? {
        guard let relation = (event["content"] as? [String: Any])?[CoinProtocol.relationKey] as? [String: Any],
              relation["rel_type"] as? String == "m.reference", let target = relation["event_id"] as? String else { return nil }
        return try? EventID(target)
    }
}
