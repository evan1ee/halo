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
        let envelope = read(event, isEdited: isEdited)
        cache.withLock { $0.insert(envelope, for: key) }
        return envelope
    }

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

    private static func read(_ event: EventTimelineItem, isEdited: Bool) -> InteractiveEnvelope? {
        let provider = event.lazyProvider
        if let json = provider.latestJson(), json.contains(InteractiveCodec.contentKey),
           let envelope = InteractiveCodec.decode(event: Data(json.utf8)) {
            return envelope
        }
        // Edited by another client: the card keeps the original payload (PROTOCOL §8). Rare, so the costlier debug read is fine.
        guard isEdited, let original = provider.debugInfo().originalJson, original.contains(InteractiveCodec.contentKey) else { return nil }
        return InteractiveCodec.decode(event: Data(original.utf8))
    }
}
