import Foundation
import HaloFoundation

/// Reads and writes the `one.mbm.halo.interactive` object (docs/interactive-message/PROTOCOL.md §3, §4, §7, §9). Pure; works on Linux.
public enum InteractiveCodec {
    /// The content key of the Halo object (IMD-1, D63).
    public static let contentKey = "one.mbm.halo.interactive"
    /// The event type of silent updates (IMD-1).
    public static let updateEventType = "one.mbm.halo.interactive.update"
    /// Content larger than this renders as fallback text (PROTOCOL §7).
    public static let maximumContentBytes = 16 * 1024

    /// The Halo object of a whole event as the server sends it (`type`, `content`, …), or nil when the event isn't an
    /// interactive event or is malformed. Unknown fields are ignored (PROTOCOL §9).
    public static func decode(event json: Data) -> InteractiveEnvelope? {
        guard json.count <= maximumContentBytes * 2,  // the event wraps the content; the content check is below
              let event = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let type = event["type"] as? String,
              let content = event["content"] as? [String: Any]
        else { return nil }
        return decode(type: type, content: content)
    }

    /// The Halo object of an event's `content`, given its type.
    public static func decode(type: String, content: [String: Any]) -> InteractiveEnvelope? {
        guard let object = content[contentKey] as? [String: Any],
              let contentSize = try? JSONSerialization.data(withJSONObject: content).count, contentSize <= maximumContentBytes,
              let objectJSON = try? JSONSerialization.data(withJSONObject: object),
              let header = try? JSONDecoder().decode(Header.self, from: objectJSON),
              isValidKind(header.kind), header.version >= 1,
              let dataObject = object["data"] as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: dataObject, options: [.sortedKeys])
        else { return nil }
        let kind = header.kind, version = header.version, op = header.operation, opID = header.operationID
        let relation = content["m.relates_to"] as? [String: Any]
        // An edit is never an interactive event: its content is whatever the editor wrote, so read alone it could pass for a new
        // root (PROTOCOL §8, D177). Halo reads an edited event's original payload instead.
        if relation?["rel_type"] as? String == "m.replace" { return nil }
        let reference: EventID? = relation.flatMap { relation in
            guard relation["rel_type"] as? String == "m.reference", let id = relation["event_id"] as? String else { return nil }
            return try? EventID(id)
        }

        let role: InteractiveRole
        switch type {
        case updateEventType:
            role = .update
        case "m.room.message":
            let msgtype = content["msgtype"] as? String
            if reference == nil {
                // A root never carries an op or a relation.
                guard op == nil, msgtype == "m.text" || msgtype == "m.notice" else { return nil }
                role = .root
            } else {
                // The contingency update form is a notice; a notify-update is text (PROTOCOL §3).
                role = msgtype == "m.notice" ? .update : .notifyUpdate
            }
        default:
            return nil
        }
        if role != .root {
            guard reference != nil, let op, !op.isEmpty, let opID, !opID.isEmpty, opID.count <= 64 else { return nil }
        }
        return InteractiveEnvelope(role: role, kind: InteractiveKind(rawValue: kind), version: version, op: op, opID: opID,
                                   data: data, relatesTo: reference)
    }

    /// The Halo object to send, JSON-encoded: `{kind, v, data}` for roots, plus `op` and `op_id` for operations.
    public static func encode<Payload: Encodable>(kind: InteractiveKind, version: Int, op: String? = nil, opID: String? = nil,
                                                  data: Payload) throws(HaloError) -> Data {
        do {
            let dataObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(data))
            var object: [String: Any] = ["kind": kind.rawValue, "v": version, "data": dataObject]
            if let op { object["op"] = op }
            if let opID { object["op_id"] = opID }
            let encoded = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            guard encoded.count <= maximumContentBytes else { throw HaloError.invalidInput("INTERACTIVE_TOO_LARGE") }
            return encoded
        } catch let error as HaloError {
            throw error
        } catch {
            throw .invalidInput("INTERACTIVE_ENCODING")
        }
    }

    /// Decodes an envelope's `data` into a kind's type; nil when it doesn't match.
    public static func data<Value: Decodable>(_ type: Value.Type, from envelope: InteractiveEnvelope) -> Value? {
        try? JSONDecoder().decode(type, from: envelope.data)
    }

    /// `<category>.<type>`: lowercase letters, digits and `_`, two non-empty parts.
    static func isValidKind(_ kind: String) -> Bool {
        let parts = kind.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, kind.count <= 64 else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" }
        }
    }

    /// The typed fields of the object; `JSONDecoder` keeps numbers, booleans and strings apart on every platform.
    private struct Header: Decodable {
        let kind: String
        let version: Int
        let operation: String?
        let operationID: String?
        enum CodingKeys: String, CodingKey { case kind, version = "v", operation = "op", operationID = "op_id" }
    }
}
