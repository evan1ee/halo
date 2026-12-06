import Foundation

/// Which interactive objects the search lanes copy into the derived index (docs/ARCHITECTURE_RATIONALE.md, ADR-0030). Pure; works on Linux.
public enum InteractiveIndexPolicy {
    /// Kinds whose events the index keeps for a cross-room view. Cards only for now.
    public static let indexedKinds: Set<InteractiveKind> = [.card]

    /// `envelope` when its kind is indexed, else nil.
    public static func indexed(_ envelope: InteractiveEnvelope?) -> InteractiveEnvelope? {
        guard let envelope, indexedKinds.contains(envelope.kind) else { return nil }
        return envelope
    }

    /// The indexed Halo object of an `m.room.message`'s decrypted content JSON (the live lane); nil for any other message.
    /// A cheap substring check comes before any parsing, so ordinary messages cost nothing.
    public static func envelope(ofMessageContent json: String) -> InteractiveEnvelope? {
        guard json.contains(InteractiveCodec.contentKey),
              let content = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        else { return nil }
        return indexed(InteractiveCodec.decode(type: "m.room.message", content: content))
    }
}
