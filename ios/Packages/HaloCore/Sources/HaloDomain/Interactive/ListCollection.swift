import Foundation
import HaloFoundation

/// The Lists & Expenses collection: every checklist, to-do and ledger of every chat, reduced from the derived index.
public enum ListCollection {
    public struct Entry: Sendable, Equatable, Identifiable {
        public let room: RoomID
        /// The root event.
        public let id: EventID
        /// `.list` or `.ledger`.
        public let object: InteractiveTimelineState.Object
        /// The newest of the root and its operations, in milliseconds.
        public let lastActivity: Int64
        /// What the index holds for this root: compared with the server by a resync.
        public let steps: Set<EventID>
        public let operations: [InteractiveEvent]
    }

    /// Entries with the most recently changed first; roots that aren't a valid list or ledger, or whose sender can't be told, are left out.
    public static func entries(_ found: [IndexedCardEvents]) -> [Entry] {
        found.compactMap { item -> Entry? in
            let id = item.root.eventID
            guard let object = InteractiveTimelineState([item.root] + item.operations)[id] else { return nil }
            switch object {
            case .list, .ledger: break
            default: return nil
            }
            let newest = item.operations.filter(\.origin.counts).map(\.timestamp).max() ?? item.root.timestamp
            return Entry(room: item.room, id: id, object: object, lastActivity: max(newest, item.root.timestamp),
                         steps: item.countedSteps, operations: item.operations)
        }
        .sorted { ($0.lastActivity, $0.id.rawValue) > ($1.lastActivity, $1.id.rawValue) }
    }
}
