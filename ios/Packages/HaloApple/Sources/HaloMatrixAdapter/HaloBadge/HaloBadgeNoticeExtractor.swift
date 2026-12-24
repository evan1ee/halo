import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// Reads Halo Badge notices (`m.text` with `one.mbm.halo.badge.notify`, ADR-0033) from timeline items. Only remote, unedited text
/// messages are candidates; the raw JSON is read once per event and cached, as `InteractiveEventExtractor` does.
enum HaloBadgeNoticeExtractor {
    private static let cache = Mutex(BoundedCache<HaloBadgeNoticeRef?>(capacity: 4_000))

    static func notice(of event: EventTimelineItem) -> HaloBadgeNoticeRef? {
        guard case .eventId(let id) = event.eventOrTransactionId, case .msgLike(let msgLike) = event.content,
              case .message(let message) = msgLike.kind, case .text = message.msgType, !message.isEdited
        else { return nil }
        if let cached = cache.withLock({ $0[id] }) { return cached }
        // An own message the server confirmed has its event ID before its raw JSON (that comes with sync): read it again later.
        guard let json = event.lazyProvider.latestJson() else { return nil }
        let notice = json.contains(HaloBadgeEventType.notifyKey) ? HaloBadgeNoticeRef.decode(eventJSON: Data(json.utf8)) : nil
        cache.withLock { $0.insert(notice, for: id) }
        return notice
    }
}
