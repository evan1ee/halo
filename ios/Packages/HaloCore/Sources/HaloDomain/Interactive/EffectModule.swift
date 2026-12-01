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
        public init(effect: Effect, text: String? = nil) { self.effect = effect; self.text = text }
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

    public static func outgoing(_ effect: Effect, text: String?) throws(HaloError) -> OutgoingInteractive {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = Root(effect: effect, text: trimmed?.isEmpty == false ? trimmed : nil)
        guard (root.text?.count ?? 0) <= maximumTextLength else { throw .invalidInput("EFFECT_TEXT") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }
}
