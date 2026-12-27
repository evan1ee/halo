import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `RoomThreadSession` over the SDK's `ThreadListService`.
///
/// It gives what the server said for each page. The service also keeps its items up to date, but adds one reply for every
/// change to a thread, edits included, so its later counts are too high.
actor MatrixRoomThreadSession: RoomThreadSession {
    private var service: ThreadListService?
    private var given = 0

    init(service: ThreadListService) { self.service = service }

    func nextPage() async throws(HaloError) -> RoomThreadPage {
        guard let service else { return RoomThreadPage(threads: [], hasMore: false) }
        do { try await service.paginate() } catch { throw ErrorMapper.map(error) }
        let items = service.items()
        let fresh = items.dropFirst(given)
        given = items.count
        let hasMore = if case .idle(let endReached) = service.paginationState() { !endReached } else { true }
        return RoomThreadPage(threads: fresh.compactMap(Self.thread), hasMore: hasMore)
    }

    func close() async { service = nil }

    /// `nil` for a thread without replies: its only ones were deleted.
    static func thread(_ item: ThreadListItem) -> RoomThread? {
        guard item.numReplies > 0, let id = try? EventID(item.rootEvent.eventId), let root = message(item.rootEvent) else { return nil }
        return RoomThread(id: id, root: root, latestReply: item.latestEvent.flatMap(message), replies: Int(item.numReplies))
    }

    private static func message(_ event: ThreadListItemEvent) -> RoomThread.Message? {
        guard let sender = try? UserID(event.sender) else { return nil }
        var name: String?, avatar: MediaRef?
        if case .ready(let displayName, _, let avatarURL, _, _) = event.senderProfile {
            name = displayName
            avatar = MatrixRoomListPort.avatar(avatarURL)
        }
        return RoomThread.Message(
            sender: sender, senderName: name, senderAvatar: avatar,
            text: event.content.flatMap(MatrixRoomListPort.previewText), timestamp: TimelineMapper.date(event.timestamp))
    }
}
