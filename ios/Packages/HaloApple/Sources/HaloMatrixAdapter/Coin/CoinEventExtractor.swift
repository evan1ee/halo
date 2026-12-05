import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// Reads Coin events out of what the SDK delivers (docs/coin/CLIENT.md §3, D188). Mapped at once: no upstream type is kept.
enum CoinEventExtractor {
    static let eventTypes = CoinEventType.allCases.map(\.rawValue)

    /// The SDK's default events plus the four Coin types (the patched `includeCustom` filter, ADR-0027).
    static func filter() -> TimelineFilter { .includeCustom(eventTypes: eventTypes, msgtypes: [], allCustomMsgtypes: false) }

    /// The sending device from the SDK's debug dump of a timeline item (`{:#?}` of `EventTimelineItem`), whose
    /// `EncryptionInfo` prints `sender_device: Some(\n "DEVICE",\n )`. The FFI has no accessor for it (Q-COIN-FFI-DEVICE);
    /// the contract test `coinLedgerEncrypted` fails if the format changes. nil when the item wasn't encrypted.
    static func senderDevice(inDebugModel model: String) -> DeviceID? {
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
        guard let id = try? EventID(event.eventId), let sender = try? UserID(event.sender) else { return nil }
        return CoinEvent.decoded(eventID: id, room: room, sender: sender,
                                 senderDevice: event.encryptionInfo?.senderDeviceId.flatMap { try? DeviceID($0) },
                                 timestamp: Int64(clamping: event.timestamp), type: event.eventType.description,
                                 contentJSON: Data(event.contentJson.utf8))
    }

    /// A Coin event from a timeline item, or nil when the item isn't one (or is a local echo). Undecryptable items count only
    /// when their cleartext relation points at a ledger (`relatesTo`), which the caller checks.
    static func event(of item: EventTimelineItem, room: RoomID) -> CoinEvent? {
        guard case .eventId(let raw) = item.eventOrTransactionId, let id = try? EventID(raw), let sender = try? UserID(item.sender),
              case .msgLike(let content) = item.content else { return nil }
        let timestamp = Int64(clamping: item.timestamp)
        switch content.kind {
        case .other(let eventType):
            let type = eventType.description
            guard eventTypes.contains(type) else { return nil }
            let debug = item.lazyProvider.debugInfo()
            // Halo never edits Coin events: an edit's JSON never counts (PROTOCOL §3), so the original is read.
            let json = debug.originalJson ?? item.lazyProvider.latestJson()
            return CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: senderDevice(inDebugModel: debug.model),
                                     timestamp: timestamp, type: type, contentJSON: json.map(content(ofEvent:)))
        case .redacted:
            guard let json = item.lazyProvider.latestJson(), let object = jsonObject(json),
                  let type = object["type"] as? String, eventTypes.contains(type) else { return nil }
            return CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: type,
                                     contentJSON: nil, isRedacted: true, relatesTo: reference(in: object))
        case .unableToDecrypt:
            guard let json = item.lazyProvider.latestJson(), let object = jsonObject(json), let target = reference(in: object) else { return nil }
            return CoinEvent.decoded(eventID: id, room: room, sender: sender, senderDevice: nil, timestamp: timestamp, type: nil,
                                     contentJSON: nil, relatesTo: target)
        default:
            return nil
        }
    }

    /// The `content` of an event's JSON, re-encoded canonically from a strict parse, so a fraction or a duplicate key anywhere
    /// keeps the event invalid (PROTOCOL §5); an empty object (`malformed` for the reducer) when the event isn't strict JSON.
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
