import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// Which messages the SDK's send queue still holds, room by room, for the chat list.
///
/// `Room.latestEvent()` alone can't say it. The SDK keeps unsent messages for it in a memory buffer that starts empty on each
/// launch, so the first incoming message hides one that failed before; and it follows a room only once a sync has named it,
/// so after an offline launch it follows none. The queue itself is durable, and this reads it: nothing is stored here.
///
/// The queue's updates carry only transaction IDs. What a message says and whether it failed for good comes from a timeline's
/// local echoes, so a room gets a timeline only when needed: messages left from an earlier run, or a failed send.
struct UnsentLedger: Sendable {
    /// An own message in a timeline that the server hasn't confirmed.
    struct Echo: Sendable, Equatable {
        let transactionID: String
        let hasFailed: Bool
        let preview: LatestMessagePreview
    }

    private struct RoomEntry: Sendable {
        var queued: Set<String> = []
        var needsEchoes = false
        var echoes: [Echo] = []
        /// How the last message left the queue: sent, or cancelled by the user.
        var lastWasSent = false
    }

    private var rooms: [String: RoomEntry] = [:]
    /// Whether the queue's content is known. Until then its silence about a room means nothing.
    var isLive = false

    mutating func apply(_ update: RoomSendQueueUpdate, in room: String) {
        var entry = rooms[room] ?? RoomEntry()
        switch update {
        case .newLocalEvent(let id):
            entry.queued.insert(id)
            // Replayed at the start: left from an earlier run, and the update doesn't say whether it had failed.
            if !isLive { entry.needsEchoes = true }
        case .sendError: entry.needsEchoes = true
        case .sentEvent(let id, _): leave(id, sent: true, &entry)
        case .cancelledLocalEvent(let id): leave(id, sent: false, &entry)
        case .retryEvent, .replacedLocalEvent, .mediaUpload: break
        }
        rooms[room] = entry
    }

    private func leave(_ id: String, sent: Bool, _ entry: inout RoomEntry) {
        entry.queued.remove(id)
        entry.lastWasSent = sent
        if entry.queued.isEmpty {
            entry.needsEchoes = false
            entry.echoes = []
        }
    }

    mutating func setEchoes(_ echoes: [Echo], in room: String) {
        guard rooms[room]?.needsEchoes == true else { return }  // a late update of a timeline already let go
        rooms[room]?.echoes = echoes
    }

    func needsEchoes(_ room: String) -> Bool { rooms[room]?.needsEchoes == true }

    /// The preview to show, given the one made from the SDK's latest event.
    func resolve(_ latest: LatestMessagePreview?, in room: String) -> LatestMessagePreview? {
        guard isLive else { return latest }
        let entry = rooms[room] ?? RoomEntry()
        let echoes = entry.echoes.filter { entry.queued.contains($0.transactionID) }
        // The timeline knows better than the latest event, which keeps "cannot be sent" from an earlier run through a retry.
        // A message that failed for good blocks the ones after it, so the newest one isn't sent either.
        if let newest = echoes.last {
            return newest.preview.sending(echoes.contains(where: \.hasFailed) ? .failed(recoverable: false) : .sending)
        }
        guard let latest, latest.sendState != .sent else { return latest }
        if !entry.queued.isEmpty { return latest }
        // The SDK still has the message as unsent but the queue doesn't: it went out a moment ago, or it was cancelled and
        // must not look sent. The next sync brings the room's real newest message.
        return entry.lastWasSent ? latest.sending(.sent) : nil
    }
}

/// Follows the send queue of one client for as long as the room list is subscribed.
final class UnsentMessages: Sendable {
    /// What is kept alive for a room: dropping a handle ends its updates.
    private struct Watch: Sendable {
        let timeline: Timeline
        let handle: TaskHandle
    }

    private let ledger = Mutex(UnsentLedger())
    private let mirrors = Mutex<[String: SDKTimelineMirror<UnsentLedger.Echo?>]>([:])
    private let onChange: @Sendable (String) -> Void

    /// `onChange` runs on the SDK's thread with the room whose row may look different now.
    init(onChange: @escaping @Sendable (String) -> Void) { self.onChange = onChange }

    func resolve(_ latest: LatestMessagePreview?, in room: String) -> LatestMessagePreview? {
        ledger.withLock { $0.resolve(latest, in: room) }
    }

    /// Reads what the queue holds now, then follows it in the returned task until that is cancelled. If the queue can't be
    /// read, previews stay as the SDK's latest event has them.
    func start(_ client: Client) async -> Task<Void, Never>? {
        let (touched, continuation) = AsyncStream<String>.makeStream(bufferingPolicy: .unbounded)
        let listener = QueueListener { [weak self] room, update in
            if case .mediaUpload = update { return }  // progress only
            guard let self else { return }
            ledger.withLock { $0.apply(update, in: room) }
            continuation.yield(room)
            onChange(room)
        }
        guard let queue = try? await client.subscribeToSendQueueUpdates(listener: listener) else { return nil }  // best-effort: a read; the rows then follow the SDK's latest event alone
        ledger.withLock { $0.isLive = true }
        return Task { [weak self] in
            var infos: [String: TaskHandle] = [:]
            var watches: [String: Watch] = [:]
            // The callback must not call back into the SDK, so rooms are opened here.
            for await room in touched {
                guard let self, !Task.isCancelled else { break }
                // The SDK works out its latest event after telling us about the queue; its room info says when that is done.
                if infos[room] == nil, let sdkRoom = try? client.getRoom(roomId: room) {  // best-effort: a read; the row then waits for the next sync
                    infos[room] = sdkRoom.subscribeToRoomInfoUpdates(listener: InfoListener { [onChange] in onChange(room) })
                }
                let needed = ledger.withLock { $0.needsEchoes(room) }
                if needed, watches[room] == nil {
                    watches[room] = await watch(room, client)
                } else if !needed, let watch = watches.removeValue(forKey: room) {
                    watch.handle.cancel()
                    mirrors.withLock { $0[room] = nil }
                }
            }
            queue.cancel()
            infos.values.forEach { $0.cancel() }
            watches.values.forEach { $0.handle.cancel() }
        }
    }

    private func watch(_ room: String, _ client: Client) async -> Watch? {
        guard let sdkRoom = try? client.getRoom(roomId: room),  // best-effort: a read; the row then follows the SDK's latest event alone
              let timeline = try? await sdkRoom.timelineWithConfiguration(configuration: MatrixTimelinePort.liveConfiguration()) else { return nil }  // best-effort: as above
        let mirror = SDKTimelineMirror<UnsentLedger.Echo?>(changed: { [weak self] in self?.echoesChanged(room) }, convert: Self.echo)
        mirrors.withLock { $0[room] = mirror }
        return Watch(timeline: timeline, handle: await timeline.addListener(listener: mirror))
    }

    private func echoesChanged(_ room: String) {
        guard let mirror = mirrors.withLock({ $0[room] }) else { return }
        let echoes = mirror.peek { $0.compactMap(\.self) }
        ledger.withLock { $0.setEchoes(echoes, in: room) }
        onChange(room)
    }

    /// `nil` for everything but an own message still in the queue. One without a preview (a tick on a shared list) has no row
    /// in the chat either, so the list doesn't speak of it.
    static func echo(_ item: MatrixRustSDK.TimelineItem) -> UnsentLedger.Echo? {
        guard let event = item.asEvent(), case .transactionId(let id) = event.eventOrTransactionId else { return nil }
        let state = TimelineMapper.sendState(of: event.localSendState)
        guard state != .sent, let preview = MatrixRoomListPort.preview(
            .local(timestamp: event.timestamp, sender: event.sender, profile: event.senderProfile, content: event.content, state: .isSending)
        ) else { return nil }
        return UnsentLedger.Echo(transactionID: id, hasFailed: state == .failed(recoverable: false), preview: preview)
    }
}

private final class QueueListener: SendQueueRoomUpdateListener {
    private let onUpdate: @Sendable (String, RoomSendQueueUpdate) -> Void
    init(_ onUpdate: @escaping @Sendable (String, RoomSendQueueUpdate) -> Void) { self.onUpdate = onUpdate }
    func onUpdate(roomId: String, update: RoomSendQueueUpdate) { onUpdate(roomId, update) }
}

private final class InfoListener: RoomInfoListener {
    private let onUpdate: @Sendable () -> Void
    init(_ onUpdate: @escaping @Sendable () -> Void) { self.onUpdate = onUpdate }
    func call(roomInfo: RoomInfo) { onUpdate() }
}
