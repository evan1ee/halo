import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// Reads the Halo object of interactive events from timeline items (ADR-0028, docs/interactive-message/ARCHITECTURE.md §5).
/// Only remote text/notice messages and the custom update type are candidates; their raw JSON is read once per event and
/// cached, so mapping a snapshot again costs a dictionary lookup (IMV-4).
enum InteractiveEventExtractor {
    private static let cache = Mutex(Cache())

    private struct Cache {
        var entries: [String: InteractiveEnvelope?] = [:]
        var order: [String] = []
        static let capacity = 4_000

        mutating func insert(_ value: InteractiveEnvelope?, for key: String) {
            if entries.updateValue(value, forKey: key) == nil { order.append(key) }
            if order.count > Self.capacity {
                let dropped = order.prefix(order.count - Self.capacity / 2)
                for key in dropped { entries.removeValue(forKey: key) }
                order.removeFirst(dropped.count)
            }
        }
    }

    static func envelope(of event: EventTimelineItem) -> InteractiveEnvelope? {
        // Local echoes have no raw JSON (audit row 11): the coordinator tracks own pending objects instead.
        guard case .eventId(let id) = event.eventOrTransactionId, isCandidate(event.content) else { return nil }
        let isEdited = if case .msgLike(let msgLike) = event.content, case .message(let message) = msgLike.kind { message.isEdited } else { false }
        let key = isEdited ? id + "#edited" : id
        if let cached = cache.withLock({ $0.entries[key] }) { return cached }
        // An own message the server confirmed has its event ID before its raw JSON (that comes with sync): read it again later.
        guard case .read(let envelope) = read(event, isEdited: isEdited) else { return nil }
        cache.withLock { $0.insert(envelope, for: key) }
        return envelope
    }

    /// Forgets every read object, as a new process would (contract tests that restart a session in the same process).
    static func clearCache() { cache.withLock { $0 = Cache() } }

    static func isCandidate(_ content: TimelineItemContent) -> Bool {
        guard case .msgLike(let msgLike) = content else { return false }
        switch msgLike.kind {
        case .message(let message):
            switch message.msgType {
            case .text, .notice: return true
            default: return false
            }
        case .other(let eventType):
            return eventType.description == InteractiveCodec.updateEventType
        default:
            return false
        }
    }

    private enum Reading {
        case noJSONYet
        /// The object the event holds, if any.
        case read(InteractiveEnvelope?)
    }

    private static func read(_ event: EventTimelineItem, isEdited: Bool) -> Reading {
        let provider = event.lazyProvider
        // Edited: only the original payload counts (PROTOCOL §8, "Halo never edits"). The latest JSON of an edited event is the edit
        // itself, whose top-level content its sender wrote freely: read as the object, an edit could change a card's recipient, title
        // or expiry after the other party acted on it. Rare, so the costlier debug read is fine.
        if isEdited {
            guard let original = provider.debugInfo().originalJson else { return .noJSONYet }
            return .read(original.contains(InteractiveCodec.contentKey) ? InteractiveCodec.decode(event: Data(original.utf8)) : nil)
        }
        guard let json = provider.latestJson() else { return .noJSONYet }
        return .read(json.contains(InteractiveCodec.contentKey) ? InteractiveCodec.decode(event: Data(json.utf8)) : nil)
    }
}
