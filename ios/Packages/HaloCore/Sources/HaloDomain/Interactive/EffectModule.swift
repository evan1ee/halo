import Foundation
import HaloFoundation

/// `express.effect`: an immutable message that plays a full-screen effect on live arrival (docs/interactive-message/PROTOCOL.md §7).
public enum EffectModule {
    public static let kind = InteractiveKind.effect
    public static let version = 1
    public static let maximumTextLength = 200

    public enum Effect: String, Codable, Sendable, CaseIterable {
        case heart, celebration, fireworks, firecrackers

        var emoji: String {
            switch self {
            case .heart: "❤️"
            case .celebration: "🎉"
            case .fireworks: "🎆"
            case .firecrackers: "🧨"
            }
        }

        /// The sentence used when the sender typed nothing (English, D129).
        var defaultSentence: String {
            switch self {
            case .heart: "sent love"  // l10n:exempt: message body sent to other clients
            case .celebration: "is celebrating"  // l10n:exempt: message body sent to other clients
            case .fireworks: "sent fireworks"  // l10n:exempt: message body sent to other clients
            case .firecrackers: "set off firecrackers"  // l10n:exempt: message body sent to other clients
            }
        }
    }

    public struct Root: Codable, Sendable, Equatable {
        public let effect: Effect
        public let text: String?
        /// Chosen by the sender when the message is made, so every client draws, sounds and buzzes the same show (D157).
        /// Roots from before it have none: clients then derive one from the event ID, which every client also shares.
        public let seed: UInt32?
        public init(effect: Effect, text: String? = nil, seed: UInt32? = nil) { self.effect = effect; self.text = text; self.seed = seed }
    }

    /// The show's seed: the root's own, else FNV-1a of the event ID (the same on every launch and device).
    public static func seed(of root: Root, eventID: EventID) -> UInt64 {
        if let seed = root.seed { return UInt64(seed) }
        return eventID.rawValue.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
    }

    /// The effect in a root, or nil when it is unknown or too long (a newer effect name renders as its fallback text).
    public static func decode(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version,
              let root = InteractiveCodec.data(Root.self, from: envelope),
              (root.text?.count ?? 0) <= maximumTextLength
        else { return nil }
        return root
    }

    /// What other clients show (English, D129).
    public static func fallback(_ root: Root) -> String {
        let text = root.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "\(root.effect.emoji) \(text.isEmpty ? root.effect.defaultSentence : text)"
    }

    public static func outgoing(_ effect: Effect, text: String?, seed: UInt32 = .random(in: .min ... .max)) throws(HaloError) -> OutgoingInteractive {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = Root(effect: effect, text: trimmed?.isEmpty == false ? trimmed : nil, seed: seed)
        guard (root.text?.count ?? 0) <= maximumTextLength else { throw .invalidInput("EFFECT_TEXT") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }
}
