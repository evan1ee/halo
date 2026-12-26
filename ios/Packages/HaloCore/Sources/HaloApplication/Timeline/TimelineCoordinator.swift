import HaloDomain
import HaloFoundation

/// Keeps the items of one room's timeline and back-pagination state.
public actor TimelineCoordinator {
    public struct Snapshot: Sendable, Equatable {
        public var items: [TimelineItem]
        public var isPaginating: Bool
        /// The start of the room's history has been loaded; pagination does nothing more.
        public var reachedStart: Bool
        /// The last back-pagination failed; shown with a retry button.
        public var paginationError: HaloError?
        /// Other people currently typing.
        public var typing: [UserID]
        /// Members whose identity changed and wasn't accepted.
        public var identityAlerts: [IdentityAlert] = []
        /// Whose events in `items` can't be told from the homeserver's word (`TimelineSession.unprovenSenders`).
        public var unprovenSenders: Set<UserID> = []
        /// The event the timeline is opened around; `nil` at the newest messages.
        public var focus: EventID?
        /// There is nothing newer than the loaded events of a focused timeline.
        public var reachedEnd = false

        public init(items: [TimelineItem], isPaginating: Bool, reachedStart: Bool, paginationError: HaloError?, typing: [UserID] = [], identityAlerts: [IdentityAlert] = []) {
            self.identityAlerts = identityAlerts
            self.typing = typing
            self.items = items
            self.isPaginating = isPaginating
            self.reachedStart = reachedStart
            self.paginationError = paginationError
        }
    }

    public enum Status: Sendable, Equatable {
        case idle
        case opening
        case live(Snapshot)
        /// Opening failed, or the list kept disagreeing with the port's diffs after `maximumResubscriptions` fresh starts.
        case failed(HaloError)
    }

    public static let maximumResubscriptions = 3

    public private(set) var status: Status = .idle {
        didSet { if status != oldValue { broadcaster.publish(status) } }
    }

    private let port: any TimelinePort
    private let room: RoomID
    /// The thread this timeline shows; `nil` for the room.
    public nonisolated let threadRoot: EventID?
    private var broadcaster = SnapshotBroadcaster<Status>()
    private var session: (any TimelineSession)?
    /// The timeline at the newest messages, kept while `session` is a focused one.
    private var liveSession: (any TimelineSession)?
    private var isPaginatingForwards = false
    private var subscription: Task<Void, Never>?
    private var generation = 0
    private var consecutiveFailures = 0
    private var diffsInSubscription = 0
    /// Snapshots published so far: each one makes the screen map the whole timeline again (tests).
    private(set) var publishCount = 0
    private var snapshot = Snapshot(items: [], isPaginating: false, reachedStart: false, paginationError: nil)
    private var typingSubscription: Task<Void, Never>?
    private var identitySubscription: Task<Void, Never>?
    private var senderSubscription: Task<Void, Never>?
    private var typingSentAt: ContinuousClock.Instant?
    private let now: @Sendable () -> ContinuousClock.Instant

    /// A typing notice is repeated at most this often while the user keeps typing.
    public static let typingInterval: Duration = .seconds(4)

    public init(port: any TimelinePort, room: RoomID, threadRoot: EventID? = nil, now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }) {
        self.port = port
        self.room = room
        self.threadRoot = threadRoot
        self.now = now
    }

    deinit {
        subscription?.cancel()
        typingSubscription?.cancel()
        identitySubscription?.cancel()
        senderSubscription?.cancel()
    }

    /// The current status, then its changes; latest value wins.
    public func statuses() -> AsyncStream<Status> { broadcaster.subscribe(current: status) }

    public func open() async {
        guard status == .idle else { return }
        status = .opening
        do {
            if let threadRoot {
                session = try await port.openThread(room: room, rootEvent: threadRoot)
            } else {
                session = try await port.open(room: room)
            }
        } catch {
            status = .failed(error)
            return
        }
        consecutiveFailures = 0
        subscribe()
        subscribeTyping()
        subscribeIdentity()
    }

    public func close() async {
        generation += 1
        subscription?.cancel()
        subscription = nil
        typingSubscription?.cancel()
        typingSubscription = nil
        identitySubscription?.cancel()
        identitySubscription = nil
        senderSubscription?.cancel()
        senderSubscription = nil
        if typingSentAt != nil { try? await session?.setTyping(false) }  // best-effort: typing notices and paging are not worth an error; the next one retries
        typingSentAt = nil
        let closing = session, live = liveSession
        session = nil
        liveSession = nil
        snapshot = Snapshot(items: [], isPaginating: false, reachedStart: false, paginationError: nil)
        status = .idle
        await closing?.close()
        await live?.close()
    }

    // MARK: Around an older event

    /// Shows the timeline around `event` instead of its newest messages. On failure what is shown stays. Not for threads.
    public func focus(on event: EventID) async throws(HaloError) {
        guard case .live = status, threadRoot == nil, session != nil else { throw .unsupported("FOCUS") }
        let current = generation
        let focused = try await port.openFocused(room: room, event: event)
        guard current == generation, let session else {
            await focused.close()
            throw .cancelled
        }
        let earlier = liveSession == nil ? nil : session
        if liveSession == nil { liveSession = session }
        self.session = focused
        start(focus: event)
        await earlier?.close()
    }

    public func returnToLive() async {
        guard let live = liveSession else { return }
        let focused = session
        session = live
        liveSession = nil
        start(focus: nil)
        await focused?.close()
    }

    /// Loads newer events of a focused timeline, once at a time.
    public func paginateForwards() async {
        guard case .live = status, let session, snapshot.focus != nil, !snapshot.reachedEnd, !isPaginatingForwards else { return }
        isPaginatingForwards = true
        defer { isPaginatingForwards = false }
        let current = generation
        guard let reachedEnd = try? await session.paginateForwards(count: 20), current == generation else { return }  // best-effort: typing notices and paging are not worth an error; the next one retries
        snapshot.reachedEnd = reachedEnd
        publish()
    }

    /// The rows on screen stay until the first items of the new session arrive.
    private func start(focus: EventID?) {
        let unproven = snapshot.unprovenSenders
        snapshot = Snapshot(items: [], isPaginating: false, reachedStart: false, paginationError: nil, typing: snapshot.typing, identityAlerts: snapshot.identityAlerts)
        snapshot.unprovenSenders = unproven
        snapshot.focus = focus
        consecutiveFailures = 0
        subscribe()
    }

    /// The session for sending: the timeline returns to the newest messages first, where the message will be. Callers send
    /// through it (`try await timeline.sendingSession().send(text:)`) instead of the coordinator forwarding every message type.
    /// Throws `.cancelled` when the timeline isn't open.
    public func sendingSession() async throws(HaloError) -> any TimelineSession {
        await returnToLive()
        guard let session, case .live = status else { throw .cancelled }
        return session
    }

    /// The session of the open timeline as shown (a focused one stays focused), for reactions, edits, pins, poll votes and
    /// the other actions on an event. Throws `.cancelled` when the timeline isn't open.
    public func openSession() throws(HaloError) -> any TimelineSession {
        guard let session, case .live = status else { throw .cancelled }
        return session
    }

    /// Loads older events once at a time. A failure is kept in the snapshot for a retry.
    public func paginateBackwards() async {
        guard case .live = status, let session, !snapshot.isPaginating, !snapshot.reachedStart else { return }
        snapshot.isPaginating = true
        snapshot.paginationError = nil
        publish()
        let current = generation
        do {
            let reachedStart = try await session.paginateBackwards(count: 20)
            guard current == generation else { return }
            snapshot.reachedStart = reachedStart
        } catch {
            guard current == generation else { return }
            snapshot.paginationError = error
        }
        snapshot.isPaginating = false
        publish()
    }

    /// The user started, kept up or stopped typing. `true` is sent at most every `typingInterval`; `false` goes out at
    /// once, but only if a `true` was sent. Failures are ignored: a missed typing notice isn't worth an error.
    public func setTyping(_ isTyping: Bool) async {
        guard let session, case .live = status else { return }
        if isTyping {
            let instant = now()
            if let last = typingSentAt, instant - last < Self.typingInterval { return }
            typingSentAt = instant
        } else {
            guard typingSentAt != nil else { return }
            typingSentAt = nil
        }
        try? await session.setTyping(isTyping)  // best-effort: typing notices and paging are not worth an error; the next one retries
    }

    public func pinnedEventIDs() async -> [EventID] {
        guard let session else { return [] }
        return await session.pinnedEventIDs()
    }

    /// The latest event ID in the room's timeline (including non-row events such as poll votes).
    public func latestEventID() async -> EventID? {
        guard let session, case .live = status else { return nil }
        return await session.latestEventID()
    }

    // MARK: Private

    private func subscribe() {
        guard let session else { return }
        subscription?.cancel()
        generation += 1
        diffsInSubscription = 0
        snapshot.items = []
        let current = generation
        let batches = session.itemBatches()
        subscription = Task { [weak self] in
            for await batch in batches {
                guard let self, await self.apply(batch, generation: current) else { return }
            }
        }
    }

    private func subscribeTyping() {
        guard let session else { return }
        let updates = session.typingUsers()
        typingSubscription = Task { [weak self] in
            for await users in updates { await self?.applyTyping(users) }
        }
    }

    private func subscribeIdentity() {
        guard let session else { return }
        let updates = session.identityAlerts()
        identitySubscription = Task { [weak self] in
            for await alerts in updates { await self?.applyIdentity(alerts) }
        }
        let senders = session.unprovenSenders()
        senderSubscription = Task { [weak self] in
            for await users in senders { await self?.applyUnproven(users) }
        }
    }

    private func applyUnproven(_ users: Set<UserID>) {
        guard session != nil, snapshot.unprovenSenders != users else { return }
        snapshot.unprovenSenders = users
        if case .live = status { publish() }
    }

    private func applyIdentity(_ alerts: [IdentityAlert]) {
        guard session != nil, snapshot.identityAlerts != alerts else { return }
        snapshot.identityAlerts = alerts
        if case .live = status { publish() }
    }

    private func applyTyping(_ users: [UserID]) {
        guard session != nil, snapshot.typing != users else { return }
        snapshot.typing = users
        if case .live = status { publish() }
    }

    /// Publishes once for the whole group: the screen maps every item per snapshot, and the states in between are never wanted.
    private func apply(_ batch: [TimelineDiff], generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        do {
            for diff in batch {
                try ListReducer.apply(diff, to: &snapshot.items)
                diffsInSubscription += 1
                if diffsInSubscription > 1 { consecutiveFailures = 0 }
            }
            publish()
            return true
        } catch {
            consecutiveFailures += 1
            if consecutiveFailures > Self.maximumResubscriptions {
                subscription = nil
                status = .failed(error)
            } else {
                // A fresh subscription starts from a `.reset`, which repairs the list.
                subscribe()
            }
            return false
        }
    }

    /// The room's first event is loaded once the SDK has put its `timelineStart` marker on top; that is the
    /// authoritative signal (the SDK's pagination result can still say "more" for one more call).
    private func publish() {
        if snapshot.items.first?.content == .virtual(.timelineStart) { snapshot.reachedStart = true }
        publishCount += 1
        status = .live(snapshot)
    }
}
