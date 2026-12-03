import Foundation
import HaloDomain
import HaloFoundation

/// Cards as the rooms deliver them, for tests of the views and view models: roots and steps built through the same writers the
/// app uses, decoded like the timeline decodes them (ADR-0030).
public enum CardFixtures {
    public static let room: RoomID = {
        do { return try RoomID("!cards:x.org") } catch { preconditionFailure("fixture room ID") }
    }()
    public static let alice = user("@alice:x.org")
    public static let bob = user("@bob:x.org")

    private static func user(_ raw: String) -> UserID {
        do { return try UserID(raw) } catch { preconditionFailure("fixture user ID") }
    }

    /// What the wire carries for `message`, as `InteractiveCodec` reads it.
    public static func envelope(of message: OutgoingInteractive) throws -> InteractiveEnvelope {
        var content: [String: Any] = ["msgtype": "m.text", "body": message.body]
        content[InteractiveCodec.contentKey] = try JSONSerialization.jsonObject(with: message.payload)
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        guard let envelope = InteractiveCodec.decode(type: "m.room.message", content: content) else { throw HaloError.invalidInput("FIXTURE") }
        return envelope
    }

    /// A card root from `issuer` to `recipient`.
    public static func root(id: String = "$card", at time: Int64 = 500_000, issuer: UserID = alice, recipient: UserID = bob,
                            title: String = "Breakfast in bed", description: String? = "Pancakes", category: CardModule.Category = .service,
                            artwork: String = "sunrise", emoji: String? = "🥞", expiresAt: Int64? = nil) throws -> InteractiveEvent {
        let root = CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: category, title: title,
                                   description: description, art: .init(template: artwork, emoji: emoji), recipient: recipient,
                                   expiresAt: expiresAt)
        let message = try CardModule.outgoingRoot(root, recipientName: "Bob")
        return InteractiveEvent(eventID: try EventID(id), sender: issuer, timestamp: time, envelope: try envelope(of: message))
    }

    /// One lifecycle step on `root` sent by `sender`.
    public static func step(_ op: CardModule.Op, on root: InteractiveEvent, by sender: UserID, at time: Int64, opID: String,
                            note: String? = nil, title: String = "Breakfast in bed") throws -> InteractiveEvent {
        let counterpart = sender == root.sender ? (try UserID(CardModule.decodeRoot(root.envelope)?.recipient ?? "")) : root.sender
        let message = try CardModule.outgoingOperation(op, title: title, note: note, counterpart: counterpart, rootEvent: root.eventID, opID: opID)
        return InteractiveEvent(eventID: try EventID("$\(opID)"), sender: sender, timestamp: time, envelope: try envelope(of: message))
    }

    /// The card after `steps`, each as `(op, sender, time)` in order.
    public static func state(root: InteractiveEvent? = nil, steps: [(CardModule.Op, UserID, Int64)] = []) throws -> CardModule.State {
        let root = try root ?? Self.root()
        var events: [InteractiveEvent] = [root]
        for (index, step) in steps.enumerated() {
            events.append(try Self.step(step.0, on: root, by: step.1, at: step.2, opID: "op-\(index)-00000"))
        }
        guard let state = CardModule.state(of: root, in: events) else { throw HaloError.invalidInput("FIXTURE") }
        return state
    }
}
