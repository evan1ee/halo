import Foundation

/// Which interactive objects the search lanes copy into the derived index (docs/ARCHITECTURE_RATIONALE.md, ADR-0030). Pure; works on Linux.
public enum InteractiveIndexPolicy {
    /// Kinds whose events the index keeps for a cross-room view: cards, and the Lists & Expenses collection.
    public static let indexedKinds: Set<InteractiveKind> = [.card, .list, .ledger]

    public static func indexed(_ envelope: InteractiveEnvelope?) -> InteractiveEnvelope? {
        guard let envelope, indexedKinds.contains(envelope.kind) else { return nil }
        return envelope
    }

    /// The indexed Halo object of an `m.room.message`'s decrypted content JSON (the live lane); nil for any other message.
    /// A cheap substring check comes before any parsing, so ordinary messages cost nothing.
    public static func envelope(ofMessageContent json: String) -> InteractiveEnvelope? {
        envelope(type: "m.room.message", content: json)
    }

    /// The same for the silent update type, which carries a tick, an added item or an expense.
    public static func envelope(ofUpdateContent json: String) -> InteractiveEnvelope? {
        envelope(type: InteractiveCodec.updateEventType, content: json)
    }

    private static func envelope(type: String, content json: String) -> InteractiveEnvelope? {
        guard json.contains(InteractiveCodec.contentKey),
              let content = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        else { return nil }
        return indexed(InteractiveCodec.decode(type: type, content: content))
    }
}
