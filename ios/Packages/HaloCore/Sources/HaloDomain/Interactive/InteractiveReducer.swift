import Foundation
import HaloFoundation

/// The shared part of reduction (docs/interactive-message/PROTOCOL.md §6, steps 1–4). Each kind's module does step 5 (fold,
/// with its own validation and permissions), so every client derives the same state from the same events.
public enum InteractiveReducer {
    /// The operations that apply to `root`, in the one order every client uses: operations of this root and kind (step 1),
    /// without redacted ones or ones of another major version (step 2), ordered by `(origin_server_ts, event_id)` (step 4),
    /// keeping the first of each `op_id` in that order (step 3).
    public static func operations(for root: InteractiveEvent, in events: [InteractiveEvent]) -> [InteractiveEvent] {
        let candidates = events.filter { event in
            event.envelope.role != .root
                && event.envelope.relatesTo == root.eventID
                && event.envelope.kind == root.envelope.kind
                && event.envelope.version == root.envelope.version
                && !event.isRedacted
        }
        var seen = Set<String>()
        return candidates.sorted(by: precedes).filter { event in
            guard let opID = event.envelope.opID else { return false }
            return seen.insert(opID).inserted
        }
    }

    /// The protocol's total order: server timestamp, then event ID (bytewise) for ties.
    public static func precedes(_ lhs: InteractiveEvent, _ rhs: InteractiveEvent) -> Bool {
        if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
        return Array(lhs.eventID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.eventID.rawValue.utf8))
    }
}
