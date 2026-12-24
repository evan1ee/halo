import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// Reads the Halo object of interactive events from timeline items (ADR-0028).
/// Only remote text/notice messages and the custom update type are candidates; their raw JSON is read once per event and
/// cached, so mapping a snapshot again costs a dictionary lookup.
///
/// Local echoes have no raw JSON yet: `InteractiveSend` registers queued root envelopes keyed by fallback body, so own
/// Halo Emoji and dice render from the first frame instead of flashing fallback text until the server confirms them.
enum InteractiveEventExtractor {
    private static let cache = Mutex(Cache())

    private struct Cache {
        var entries = BoundedCache<InteractiveEnvelope?>(capacity: 4_000)
        var nextToken: UInt64 = 0
        var pending: [String: (token: UInt64, envelope: InteractiveEnvelope)] = [:]
        var pendingOrder: [String] = []
        static let pendingCapacity = 64

        mutating func remember(_ envelope: InteractiveEnvelope, for body: String) -> UInt64 {
            nextToken &+= 1
            let token = nextToken
            pendingOrder.removeAll { $0 == body }
            pendingOrder.append(body)
            pending[body] = (token, envelope)
            if pendingOrder.count > Self.pendingCapacity {
                let evicted = pendingOrder.removeFirst()
                pending.removeValue(forKey: evicted)
            }
            return token
        }

        mutating func forget(body: String, token: UInt64) {
            guard pending[body]?.token == token else { return }
            pending.removeValue(forKey: body)
            pendingOrder.removeAll { $0 == body }
        }
    }

    static func envelope(of event: EventTimelineItem) -> InteractiveEnvelope? {
        guard isCandidate(event.content) else { return nil }
        switch event.eventOrTransactionId {
        case .transactionId:
            guard event.isOwn else { return nil }
            return uneditedTextBody(of: event.content).flatMap { pendingEnvelope(forBody: $0) }
        case .eventId(let id):
            let isEdited = if case .msgLike(let msgLike) = event.content, case .message(let message) = msgLike.kind { message.isEdited } else { false }
            let key = isEdited ? id + "#edited" : id
            if let cached = cache.withLock({ $0.entries[key] }) { return cached }
            // An own message the server confirmed has its event ID before its raw JSON (that comes with sync): show the
            // pending envelope without caching it, so the synced server JSON is decoded and cached once it arrives.
            guard case .read(let envelope) = read(event, isEdited: isEdited) else {
                guard event.isOwn, !isEdited else { return nil }
                return uneditedTextBody(of: event.content).flatMap { pendingEnvelope(forBody: $0) }
            }
            cache.withLock { $0.entries.insert(envelope, for: key) }
            return envelope
        }
    }

    @discardableResult
    static func rememberSent(body: String, envelope: InteractiveEnvelope) -> UInt64 {
        cache.withLock { $0.remember(envelope, for: body) }
    }

    static func forgetSent(body: String, token: UInt64) {
        cache.withLock { $0.forget(body: body, token: token) }
    }

    static func pendingEnvelope(forBody body: String) -> InteractiveEnvelope? {
        cache.withLock { $0.pending[body]?.envelope }
    }

    /// Forgets every read object and pending root, as a new process would (contract tests that restart a session in the same process).
    static func clearCache() { cache.withLock { $0 = Cache() } }

    private static func uneditedTextBody(of content: TimelineItemContent) -> String? {
        guard case .msgLike(let msgLike) = content, case .message(let message) = msgLike.kind,
              case .text = message.msgType, !message.isEdited
        else { return nil }
        return message.body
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

    private enum Reading {
        case noJSONYet
        case read(InteractiveEnvelope?)
    }

    private static func read(_ event: EventTimelineItem, isEdited: Bool) -> Reading {
        let provider = event.lazyProvider
        // Edited: only the original payload counts ("Halo never edits"). The latest JSON of an edited event is the edit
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
