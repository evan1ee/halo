import Foundation
import HaloFoundation

/// The shared part of interactive object reduction (steps 1–4). Each kind's module does step 5 (fold,
/// with its own validation and permissions), so every client derives the same state from the same events.
public enum InteractiveReducer {
    /// The operations that apply to `root`, in the one order every client uses: operations of this root and kind (step 1),
    /// without redacted ones, ones of another major version or ones nobody can tell the sender of (step 2), ordered by `(origin_server_ts, event_id)` (step 4),
    /// keeping the first of each `op_id` in that order (step 3). A doubtful event goes before step 3: with a copied `op_id` it
    /// would otherwise take the place of the real operation.
    public static func operations(for root: InteractiveEvent, in events: [InteractiveEvent]) -> [InteractiveEvent] {
        let candidates = events.filter { event in
            event.envelope.role != .root
                && event.envelope.relatesTo == root.eventID
                && event.envelope.kind == root.envelope.kind
                && event.envelope.version == root.envelope.version
                && !event.isRedacted
                && event.origin.counts
        }
        var seen = Set<String>()
        return candidates.sorted(by: precedes).filter { event in
            guard let opID = event.envelope.opID else { return false }
            return seen.insert(opID).inserted
        }
    }

    /// Kinds whose state other people act on: their root counts only from a sender who can be told. Dice, effects and Coin's
    /// notices have no operations, and show no more than a message does.
    public static let provenKinds: Set<InteractiveKind> = [CardModule.kind, ListModule.kind, LedgerModule.kind, WheelModule.kind]

    /// The protocol's total order: server timestamp, then event ID (bytewise) for ties.
    public static func precedes(_ lhs: InteractiveEvent, _ rhs: InteractiveEvent) -> Bool {
        if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
        return Array(lhs.eventID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.eventID.rawValue.utf8))
    }
}
