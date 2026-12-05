import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// Reads the snapshot of LifeShare messages (`m.room.message` with a `one.mbm.halo.life.*` msgtype, ADR-0029) from timeline
/// items. The live timeline admits every custom msgtype (`MatrixTimelinePort.filter()`), and the SDK hands them over as
/// `MessageType.other(msgtype:body:)` without their other fields, so the snapshot is read from the event's raw JSON once per
/// event and cached (as Interactive Messages do, but independently of them).
///
/// A local echo has no raw JSON yet: `MatrixLifeSharePort` registers what it queued, keyed by msgtype and body, so the own card
/// shows from the first frame instead of flashing from text to card when the server confirms it (LIFESHARE NFR-4).
enum LifeEventExtractor {
    private static let cache = Mutex(Cache())

    private struct Cache {
        var entries: [String: LifeTimelineContent?] = [:]
        var order: [String] = []
        /// Sent by this device and not yet confirmed: "msgtype\nbody" → content.
        var pending: [String: LifeTimelineContent] = [:]
        var pendingOrder: [String] = []
        static let capacity = 2_000
        static let pendingCapacity = 64

        mutating func insert(_ value: LifeTimelineContent?, for key: String) {
            if entries.updateValue(value, forKey: key) == nil { order.append(key) }
            if order.count > Self.capacity {
                let dropped = order.prefix(order.count - Self.capacity / 2)
                for key in dropped { entries.removeValue(forKey: key) }
                order.removeFirst(dropped.count)
            }
        }

        mutating func remember(_ value: LifeTimelineContent, for key: String) {
            if pending.updateValue(value, forKey: key) == nil { pendingOrder.append(key) }
            if pendingOrder.count > Self.pendingCapacity, let first = pendingOrder.first {
                pending.removeValue(forKey: first)
                pendingOrder.removeFirst()
            }
        }
    }

    /// The LifeShare msgtype of an item, when it is one.
    static func msgtype(of content: TimelineItemContent) -> (msgtype: String, body: String, isEdited: Bool)? {
        guard case .msgLike(let msgLike) = content, case .message(let message) = msgLike.kind,
              case .other(let msgtype, let body) = message.msgType, msgtype.hasPrefix(LifeShareCodec.msgtypePrefix)
        else { return nil }
        return (msgtype, body, message.isEdited)
    }

    static func content(of event: EventTimelineItem) -> LifeTimelineContent? {
        guard let (msgtype, body, isEdited) = msgtype(of: event.content) else { return nil }
        switch event.eventOrTransactionId {
        case .transactionId:
            return cache.withLock { $0.pending[pendingKey(msgtype: msgtype, body: body)] }
        case .eventId(let id):
            let key = isEdited ? id + "#edited" : id
            if let cached = cache.withLock({ $0.entries[key] }) { return cached }
            // Edited: only the original payload counts (snapshots are immutable, PROTOCOL §6). The latest JSON of an edited event
            // is the edit itself, whose top-level content its sender wrote freely: read as the snapshot, an edit could change the
            // numbers after the message was shared. Rare, so the costlier debug read is fine.
            let provider = event.lazyProvider
            guard let json = isEdited ? provider.debugInfo().originalJson : provider.latestJson() else {
                // An own message the server confirmed before its synced copy arrived: keep showing what was sent.
                return cache.withLock { $0.pending[pendingKey(msgtype: msgtype, body: body)] }
            }
            let value = map(LifeShareCodec.decode(event: Data(json.utf8)))
            cache.withLock { $0.insert(value, for: key) }
            return value
        }
    }

    /// Called by the send port once a message is queued.
    static func rememberSent(msgtype: String, body: String, content: LifeTimelineContent) {
        cache.withLock { $0.remember(content, for: pendingKey(msgtype: msgtype, body: body)) }
    }

    static func clearCache() { cache.withLock { $0 = Cache() } }

    static func map(_ decoded: LifeShareCodec.Decoded?) -> LifeTimelineContent? {
        switch decoded {
        case .snapshot(let snapshot): .snapshot(snapshot)
        case .newerVersion: .newerVersion
        case .invalid, nil: nil
        }
    }

    private static func pendingKey(msgtype: String, body: String) -> String { msgtype + "\n" + body }
}
