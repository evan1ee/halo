import Foundation
import HaloFoundation

/// `play.wheel`: a Lucky Wheel (D197, docs/interactive-message/PROTOCOL.md §7, §11). The root holds the wheel; each spin is a
/// silent `wheel.spin` update. Pure; the same events give the same state on every client.
///
/// **Who decides the result.** No client does. A spin's result is drawn from
/// `SHA-256("halo.wheel.v1|" + wheel event ID + "|" + spin event ID)`, and the spin's event ID is assigned by the spinner's
/// homeserver when it accepts the event (in room versions 3 and later it is the hash of the event as the server built it,
/// with its `prev_events`, `depth` and `origin_server_ts`), so the spinning client cannot know or choose it before sending,
/// and every client computes the same result from the room's events. **Play limits** are enforced in the fold: a person's
/// spins are counted in the protocol's total order and those beyond `max_plays` win nothing, so double taps, a second
/// device or concurrent sends can't add plays; every client agrees which spins counted.
public enum WheelModule {
    public static let kind = InteractiveKind.wheel
    public static let version = 1
    public static let itemCountRange = 2...50
    public static let weightRange = 1...10_000
    public static let maxPlaysRange = 1...100
    public static let maximumTitleLength = 200
    public static let maximumLabelLength = 80
    public static let maximumDescriptionLength = 500

    public struct Item: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
        /// Relative chance (1…10 000); the probability is `weight / total`.
        public let weight: Int
        /// A "no prize" slot (Better luck next time): its result reads as a miss, not a win.
        public let lose: Bool?
        public init(id: String, label: String, weight: Int = 1, lose: Bool? = nil) {
            self.id = id; self.label = label; self.weight = weight; self.lose = lose == true ? true : nil
        }
        public var isLose: Bool { lose == true }
    }

    public struct Root: Codable, Sendable, Equatable {
        public let title: String
        public let description: String?
        public let items: [Item]
        /// Spins each person may make; nil is unlimited.
        public let maxPlays: Int?
        public init(title: String, description: String? = nil, items: [Item], maxPlays: Int? = 1) {
            self.title = title; self.description = description; self.items = items; self.maxPlays = maxPlays
        }
        enum CodingKeys: String, CodingKey { case title, description, items, maxPlays = "max_plays" }
    }

    /// One spin that counted.
    public struct Spin: Sendable, Equatable, Identifiable {
        /// The spin's event ID (the protocol's `spin_id`).
        public let id: EventID
        public let user: UserID
        public let itemID: String
        /// Where in its segment the pointer stops, 0…1, so every client's wheel lands on the same spot.
        public let offset: Double
        public let opID: String
        /// `origin_server_ts`, milliseconds (`played_at`).
        public let timestamp: Int64
    }

    public struct State: Sendable, Equatable {
        public let title: String
        public let description: String?
        public let items: [Item]
        public let maxPlays: Int?
        public let creator: UserID
        /// Spins that counted, in the protocol's order.
        public internal(set) var spins: [Spin] = []
        /// `op_id`s of spins that arrived after their sender had no plays left: they won nothing.
        public internal(set) var rejectedOpIDs: Set<String> = []

        public var totalWeight: Int { items.reduce(0) { $0 + $1.weight } }
        public func item(_ id: String) -> Item? { items.first { $0.id == id } }
        public func plays(by user: UserID) -> Int { spins.reduce(0) { $0 + ($1.user == user ? 1 : 0) } }
        /// Plays `user` has left; nil when unlimited.
        public func remaining(for user: UserID) -> Int? { maxPlays.map { max($0 - plays(by: user), 0) } }
        /// The probability of `item`, 0…1.
        public func probability(of item: Item) -> Double { WheelModule.probability(of: item, in: items) }
        public func spin(opID: String) -> Spin? { spins.first { $0.opID == opID } }
    }

    public enum Op: String, Sendable, CaseIterable { case spin = "wheel.spin" }

    // MARK: Reading

    public static func decodeRoot(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version,
              let root = InteractiveCodec.data(Root.self, from: envelope), isValid(root)
        else { return nil }
        return root
    }

    public static func isValid(_ root: Root) -> Bool {
        isValidText(root.title, limit: maximumTitleLength)
            && (root.description.map { $0.count <= maximumDescriptionLength } ?? true)
            && itemCountRange.contains(root.items.count)
            && Set(root.items.map(\.id)).count == root.items.count
            && root.items.allSatisfy { ListModule.isValidItemID($0.id) && isValidText($0.label, limit: maximumLabelLength) && weightRange.contains($0.weight) }
            && (root.maxPlays.map(maxPlaysRange.contains) ?? true)
    }

    static func isValidText(_ text: String, limit: Int) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= limit
    }

    /// The wheel after its spins (PROTOCOL §6 step 5). `operations` must come from `InteractiveReducer.operations`, which
    /// already dropped redacted and duplicate (`op_id`) ones and put the rest in the one order every client uses.
    public static func reduce(_ root: Root, wheel: EventID, creator: UserID, operations: [InteractiveEvent]) -> State {
        var state = State(title: root.title, description: root.description, items: root.items, maxPlays: root.maxPlays, creator: creator)
        var plays: [UserID: Int] = [:]
        for event in operations where event.envelope.op == Op.spin.rawValue {
            guard let opID = event.envelope.opID else { continue }
            if let limit = root.maxPlays, plays[event.sender, default: 0] >= limit {
                state.rejectedOpIDs.insert(opID)
                continue
            }
            plays[event.sender, default: 0] += 1
            let draw = draw(wheel: wheel, spin: event.eventID, items: root.items)
            state.spins.append(Spin(id: event.eventID, user: event.sender, itemID: root.items[draw.index].id, offset: draw.offset,
                                    opID: opID, timestamp: event.timestamp))
        }
        return state
    }

    /// The authoritative draw: which item a spin landed on and where in its segment (see the type's comment). The first 8 bytes
    /// of the digest pick a ticket in `0 ..< total weight` (bias below 2⁻⁴⁴ at the largest total), the next 8 the offset.
    public static func draw(wheel: EventID, spin: EventID, items: [Item]) -> (index: Int, offset: Double) {
        let digest = HaloSHA256.digest(Array("halo.wheel.v1|\(wheel.rawValue)|\(spin.rawValue)".utf8))
        func number(_ range: Range<Int>) -> UInt64 { digest[range].reduce(0) { $0 << 8 | UInt64($1) } }
        let total = UInt64(max(items.reduce(0) { $0 + max($1.weight, 0) }, 1))
        var ticket = number(0..<8) % total
        var index = items.count - 1
        for (at, item) in items.enumerated() {
            let weight = UInt64(max(item.weight, 0))
            if ticket < weight { index = at; break }
            ticket -= weight
        }
        // Keep clear of the segment's edges, so the pointer never looks like it sits on a line.
        let fraction = Double(number(8..<16) >> 11) / Double(UInt64(1) << 53)
        return (max(index, 0), 0.15 + 0.7 * fraction)
    }

    public static func probability(of item: Item, in items: [Item]) -> Double {
        let total = items.reduce(0) { $0 + $1.weight }
        return total > 0 ? Double(item.weight) / Double(total) : 0
    }

    // MARK: Writing

    /// What other clients show (English, D129): the wheel and each item's chance.
    public static func fallback(_ root: Root) -> String {
        let total = max(root.items.reduce(0) { $0 + $1.weight }, 1)
        let plays = root.maxPlays.map { $0 == 1 ? "1 spin each" : "\($0) spins each" } ?? "unlimited spins"  // l10n:exempt: message body sent to other clients
        var lines = ["🎡 Lucky Wheel: \(root.title) (\(plays))"]  // l10n:exempt: message body sent to other clients
        if let description = root.description, !description.isEmpty { lines.append(description) }
        lines += root.items.map { item in
            return "• \(item.label) (\(percentText(item.weight, of: total))%)"
        }
        return lines.joined(separator: "\n")
    }

    /// `weight / total` as a percentage with at most one decimal, the same on every platform ("12.5", "40").
    public static func percentText(_ weight: Int, of total: Int) -> String {
        guard total > 0 else { return "0" }
        let tenths = (weight * 1_000 + total / 2) / total
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }

    public static func outgoingRoot(_ root: Root) throws(HaloError) -> OutgoingInteractive {
        guard isValid(root) else { throw .invalidInput("WHEEL") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }

    /// A silent spin of the wheel at `wheel`. `opID` must be a fresh lowercase UUID; the result is drawn from the event ID the
    /// server gives it.
    public static func outgoingSpin(wheel: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        struct Empty: Encodable {}
        return OutgoingInteractive(role: .update, relatesTo: wheel,
                                   payload: try InteractiveCodec.encode(kind: kind, version: version, op: Op.spin.rawValue, opID: opID, data: Empty()))
    }
}
