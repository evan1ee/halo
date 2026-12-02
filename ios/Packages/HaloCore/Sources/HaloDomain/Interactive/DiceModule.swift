import Foundation
import HaloFoundation

/// `play.dice`: an immutable roll made by the sender's client (docs/interactive-message/PROTOCOL.md §7; no fairness claim, IMQ-9).
public enum DiceModule {
    public static let kind = InteractiveKind.dice
    public static let version = 1
    public static let sidesRange = 4...100
    public static let countRange = 1...5

    public struct Roll: Codable, Sendable, Equatable {
        public let sides: Int
        public let values: [Int]
        public init(sides: Int, values: [Int]) { self.sides = sides; self.values = values }
        public var total: Int { values.reduce(0, +) }
    }

    /// The roll in a root, or nil when it breaks the limits.
    public static func decode(_ envelope: InteractiveEnvelope) -> Roll? {
        guard envelope.kind == kind, envelope.version == version,
              let roll = InteractiveCodec.data(Roll.self, from: envelope), isValid(roll)
        else { return nil }
        return roll
    }

    public static func isValid(_ roll: Roll) -> Bool {
        sidesRange.contains(roll.sides) && countRange.contains(roll.values.count) && roll.values.allSatisfy { (1...roll.sides).contains($0) }
    }

    /// Rolls `count` dice of `sides` sides with `generator` (`SystemRandomNumberGenerator` in the app; seeded in tests).
    public static func roll<Generator: RandomNumberGenerator>(count: Int, sides: Int, using generator: inout Generator) throws(HaloError) -> Roll {
        guard countRange.contains(count), sidesRange.contains(sides) else { throw .invalidInput("DICE") }
        return Roll(sides: sides, values: (0..<count).map { _ in Int.random(in: 1...sides, using: &generator) })
    }

    /// What other clients show (English, D129).
    public static func fallback(_ roll: Roll) -> String {
        let dice = roll.values.count == 1 ? "1 die" : "\(roll.values.count) dice"  // l10n:exempt: message body sent to other clients
        let shape = roll.sides == 6 ? "" : ", d\(roll.sides)"
        if roll.values.count == 1 { return "🎲 rolled \(roll.values[0]) (\(dice)\(shape))" }  // l10n:exempt: message body sent to other clients
        let values = roll.values.map(String.init).joined(separator: " + ")
        return "🎲 rolled \(values) = \(roll.total) (\(dice)\(shape))"  // l10n:exempt: message body sent to other clients
    }

    public static func outgoing(_ roll: Roll) throws(HaloError) -> OutgoingInteractive {
        OutgoingInteractive(role: .root, body: fallback(roll), payload: try InteractiveCodec.encode(kind: kind, version: version, data: roll))
    }
}
