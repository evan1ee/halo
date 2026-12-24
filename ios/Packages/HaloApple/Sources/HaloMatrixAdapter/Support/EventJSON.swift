import Foundation
import HaloFoundation

/// Reads the raw JSON of events.
enum EventJSON {
    static func object(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// The `m.reference` target of an event, which stays outside the ciphertext in encrypted rooms.
    static func reference(in event: [String: Any]) -> EventID? {
        guard let relation = (event["content"] as? [String: Any])?["m.relates_to"] as? [String: Any],
              relation["rel_type"] as? String == "m.reference", let target = relation["event_id"] as? String else { return nil }
        return try? EventID(target)
    }
}
