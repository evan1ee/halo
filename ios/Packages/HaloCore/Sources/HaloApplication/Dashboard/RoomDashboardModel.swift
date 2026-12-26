import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Where one chat's dashboard reads from, wired by the composition root. Everything here is read-only.
public struct RoomDashboardSources: Sendable {
    /// Nil until the account's index is open.
    public var index: @MainActor @Sendable () -> (any CardIndexPort & ListIndexPort)?
    public var repairer: (any CardIndexRepairPort)?
    public var openPolls: @Sendable () async throws(HaloError) -> any RoomPollSession
    public typealias ReadBadges = @MainActor @Sendable () async throws(HaloError) -> HaloBadgeGrants?
    /// Nil until the account is open; what it returns reads nil when no badge was ever given in the chat.
    public var badges: @MainActor @Sendable () -> ReadBadges?
    /// New streams each time they are called: one yields when the index was written, the other when the chat changed.
    public var indexChanges: @MainActor @Sendable () -> AsyncStream<Void>
    public var roomChanges: @MainActor @Sendable () -> AsyncStream<Void>

    public init(index: @escaping @MainActor @Sendable () -> (any CardIndexPort & ListIndexPort)?, repairer: (any CardIndexRepairPort)?,
                openPolls: @escaping @Sendable () async throws(HaloError) -> any RoomPollSession,
                badges: @escaping @MainActor @Sendable () -> ReadBadges?,
                indexChanges: @escaping @MainActor @Sendable () -> AsyncStream<Void>, roomChanges: @escaping @MainActor @Sendable () -> AsyncStream<Void>) {
        self.index = index
        self.repairer = repairer
        self.openPolls = openPolls
        self.badges = badges
        self.indexChanges = indexChanges
        self.roomChanges = roomChanges
    }
}

/// One chat's dashboard, followed while the chat or its details page is on screen. The pill and the Dashboard tab share one.
@MainActor @Observable
public final class RoomDashboardModel {
    public enum Status: Sendable, Equatable {
        case loading, loaded
        /// Can't be read now (the phone is locked).
        case locked
        case failed(HaloError)
    }

    public let room: RoomID
    public let me: UserID
    /// What the last good reads found: it stays while a later read fails.
    public private(set) var dashboard = RoomDashboard()
    /// Lists, expenses and cards.
    public private(set) var itemsStatus = Status.loading
    public private(set) var pollsStatus = Status.loading
    public private(set) var badgesStatus = Status.loading
    /// History that wasn't searched for polls yet.
    public private(set) var hasOlderPolls = true
    public private(set) var isLookingForPolls = false

    static let maximum = 200
    static let resyncLimit = 25

    private let sources: RoomDashboardSources
    private let pause: @Sendable () async -> Void
    private let now: @Sendable () -> Date
    @ObservationIgnored private var entries: [ListCollection.Entry] = []
    @ObservationIgnored private var cards: [CollectedCard] = []
    @ObservationIgnored private var polls: [RoomPoll] = []
    @ObservationIgnored private var grants: HaloBadgeGrants?
    @ObservationIgnored private var requests: [CardResyncRequest] = []
    @ObservationIgnored private var session: (any RoomPollSession)?
    @ObservationIgnored private var following: [Task<Void, Never>] = []

    /// `pause` runs between two reads: a sync writes the index many times in a row.
    public init(room: RoomID, me: UserID, sources: RoomDashboardSources, pause: @escaping @Sendable () async -> Void = {
        try? await Task.sleep(for: .seconds(1))  // best-effort: cancelled when the chat closes
    }, now: @escaping @Sendable () -> Date = { Date() }) {
        self.room = room
        self.me = me
        self.sources = sources
        self.pause = pause
        self.now = now
    }

    isolated deinit { for task in following { task.cancel() } }

    /// Reads everything this device already has, then follows it. Does nothing the second time.
    public func start() {
        guard following.isEmpty else { return }
        following = [
            follow(sources.indexChanges(), status: { $0.itemsStatus }, read: { await $0.readItems() }),
            follow(sources.roomChanges(), status: { $0.badgesStatus }, read: { await $0.readBadges() }),
            followPolls(),
        ]
    }

    /// The Dashboard tab opened: also asks the server for steps this device missed, and looks for polls further back.
    public func open() async {
        start()
        async let resync: Void = resync()
        async let older: Void = lookForOlderPolls(onlyFirstTime: true)
        _ = await (resync, older)
    }

    /// Reads everything again, and compares it with the server.
    public func refresh() async {
        async let items: Void = readItems()
        async let badges: Void = readBadges()
        _ = await (items, badges)
        if case .failed = pollsStatus, !following.isEmpty {
            // Its task closes the old session.
            following.removeLast().cancel()
            session = nil
            pollsStatus = .loading
            following.append(followPolls())
        }
        await resync()
    }

    public func lookForOlderPolls() async { await lookForOlderPolls(onlyFirstTime: false) }

    private func lookForOlderPolls(onlyFirstTime: Bool) async {
        if onlyFirstTime {
            // The tab can open before the first read is back.
            while pollsStatus == .loading, !Task.isCancelled { await pause() }
            guard !lookedForOlderPolls else { return }
        }
        guard let session, hasOlderPolls, !isLookingForPolls else { return }
        lookedForOlderPolls = true
        isLookingForPolls = true
        defer { isLookingForPolls = false }
        do {
            hasOlderPolls = try await session.loadOlder()
            polls = try await session.polls()
            pollsStatus = .loaded
            rebuild()
        } catch { pollsStatus = Self.status(of: error) }
    }

    @ObservationIgnored private var lookedForOlderPolls = false

    // MARK: Reading

    private func follow(_ changes: AsyncStream<Void>, status: @escaping @MainActor (RoomDashboardModel) -> Status,
                        read: @escaping @MainActor (RoomDashboardModel) async -> Void) -> Task<Void, Never> {
        Task { [weak self, pause] in
            if let self { await read(self) }
            // Just launched, or locked: the files open a moment later, and nothing says when.
            while let now = self.map(status), now == .locked || now == .loading {
                await pause()
                guard !Task.isCancelled else { return }
                if let self { await read(self) }
            }
            for await _ in changes {
                await pause()
                guard let self, !Task.isCancelled else { return }
                await read(self)
            }
        }
    }

    private func readItems() async {
        guard let index = sources.index() else { return }
        do {
            let lists = try await index.listsAndLedgers(in: room, limit: Self.maximum)
            let found = try await index.cards(involving: me, in: room, after: nil, limit: Self.maximum)
            entries = ListCollection.entries(lists)
            cards = found.compactMap(\.card)
            requests = (lists + found).sorted { $0.root.timestamp > $1.root.timestamp }.map { CardResyncRequest(room: $0.room, root: $0.root.eventID, indexedSteps: $0.countedSteps) }
            itemsStatus = .loaded
            rebuild()
        } catch { itemsStatus = Self.status(of: error) }
    }

    private func readBadges() async {
        guard let read = sources.badges() else { return }
        do {
            grants = try await read()
            badgesStatus = .loaded
            rebuild()
        } catch { badgesStatus = Self.status(of: error) }
    }

    private func followPolls() -> Task<Void, Never> {
        Task { [weak self, openPolls = sources.openPolls] in
            let session: any RoomPollSession
            do throws(HaloError) { session = try await openPolls() } catch {
                if !Task.isCancelled { self?.pollsStatus = Self.status(of: error) }
                return
            }
            self?.session = session
            await self?.readPolls(session)
            for await _ in session.changes {
                guard let self, !Task.isCancelled else { break }
                await self.readPolls(session)
            }
            await session.close()
        }
    }

    private func readPolls(_ session: any RoomPollSession) async {
        do {
            polls = try await session.polls()
            pollsStatus = .loaded
            rebuild()
        } catch { pollsStatus = Self.status(of: error) }
    }

    private func resync() async {
        guard let repairer = sources.repairer else { return }
        while itemsStatus == .loading, !Task.isCancelled { await pause() }
        guard !requests.isEmpty else { return }
        guard let changed = try? await repairer.repair(Array(requests.prefix(Self.resyncLimit))), !changed.isEmpty else { return }  // best-effort: offline; the next refresh asks again
        await readItems()
    }

    private func rebuild() {
        let new = RoomDashboard(lists: entries, cards: cards, polls: polls, badges: grants, me: me, now: now())
        if new != dashboard { dashboard = new }
    }

    private static func status(of error: HaloError) -> Status {
        if case .storage(.unavailable) = error { .locked } else { .failed(error) }
    }
}
