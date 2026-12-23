import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// What the Lists & Expenses collection needs to know about chats.
public struct ListCollectionEnvironment: Sendable {
    public var chatName: @Sendable (RoomID) async -> String?
    public var members: @Sendable (RoomID) async -> [RoomMember]
    /// A new stream each time it's called; yields whenever the index changed.
    public var changes: @MainActor @Sendable () -> AsyncStream<Void>

    public init(chatName: @escaping @Sendable (RoomID) async -> String? = { _ in nil },
                members: @escaping @Sendable (RoomID) async -> [RoomMember] = { _ in [] },
                changes: @escaping @MainActor @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }) {
        self.chatName = chatName
        self.members = members
        self.changes = changes
    }
}

/// Every to-do list, or every ledger, of every chat, derived from the index and reduced on each load.
@MainActor @Observable
public final class ListCollectionViewModel {
    public enum Content: Equatable {
        case loading, loaded
        /// The index can't be read now (the phone is locked).
        case locked
        case failed(String)
    }

    public enum Kind: Sendable { case todos, expenses }

    /// The most roots read, and the most compared with the server when the screen opens.
    static let maximum = 500
    static let resyncLimit = 25

    public let kind: Kind
    public private(set) var content = Content.loading
    public private(set) var entries: [ListCollection.Entry] = []
    public private(set) var chatNames: [RoomID: String] = [:]
    /// Members of the chats where you owe one person, to name them.
    private(set) var members: [RoomID: [RoomMember]] = [:]

    private let index: any ListIndexPort
    private let sender: any InteractiveSendPort
    private let repairer: (any CardIndexRepairPort)?
    private let me: UserID
    private let environment: ListCollectionEnvironment
    private let now: @Sendable () -> Date
    /// How long after a change the server is asked for it, in case the live lane doesn't follow that room.
    private let echoDelay: Duration
    @ObservationIgnored private var hosts: [EventID: ListCollectionHost] = [:]

    public init(kind: Kind, index: any ListIndexPort, sender: any InteractiveSendPort, repairer: (any CardIndexRepairPort)?, me: UserID,
                environment: ListCollectionEnvironment, echoDelay: Duration = .seconds(3), now: @escaping @Sendable () -> Date = { Date() }) {
        self.kind = kind
        self.index = index
        self.sender = sender
        self.repairer = repairer
        self.me = me
        self.environment = environment
        self.echoDelay = echoDelay
        self.now = now
    }

    /// The entries of the chosen kind, most recently changed first.
    public var visible: [ListCollection.Entry] {
        entries.filter { entry in
            switch entry.object {
            case .list: kind == .todos
            case .ledger: kind == .expenses
            default: false
            }
        }
    }

    /// The visible entries still to be dealt with; every ledger is one.
    public var unfinished: [ListCollection.Entry] { visible.filter { !Self.isDone($0) } }
    /// The visible to-dos with nothing left to do, shown apart.
    public var finished: [ListCollection.Entry] { visible.filter(Self.isDone) }

    private static func isDone(_ entry: ListCollection.Entry) -> Bool {
        if case .list(let state) = entry.object { state.isDone } else { false }
    }

    /// Where you stand in a ledger; nil for a to-do list.
    func standing(_ entry: ListCollection.Entry) -> LedgerModule.Standing? {
        guard case .ledger(let state) = entry.object else { return nil }
        return LedgerModule.standing(of: me, balances: state.balances)
    }

    /// The display name in that chat, else the user ID's local part.
    func name(_ user: UserID, in room: RoomID) -> String {
        members[room]?.first { $0.user == user }?.displayName ?? String(user.rawValue.dropFirst().prefix { $0 != ":" })
    }

    public func load() async {
        do {
            entries = ListCollection.entries(try await index.listsAndLedgers(limit: Self.maximum))
            content = .loaded
        } catch {
            if case .storage(.unavailable) = error { content = .locked } else { content = .failed(HaloErrorCopy.message(for: error)) }
            return
        }
        for host in hosts.values { host.update(entries) }
        for room in Set(entries.map(\.room)) where chatNames[room] == nil {
            if let name = await environment.chatName(room) { chatNames[room] = name }
        }
        for entry in entries where members[entry.room] == nil {
            guard case .owes(_, to: .some) = standing(entry) else { continue }
            let found = await environment.members(entry.room)
            if !found.isEmpty { members[entry.room] = found }
        }
    }

    /// Loads, compares the newest entries with the server, then loads again each time the index changes.
    public func run() async {
        let changes = environment.changes()
        await load()
        await resync(Array(entries.prefix(Self.resyncLimit)))
        for await _ in changes {
            if Task.isCancelled { return }
            await load()
        }
    }

    public func refresh() async {
        await load()
        await resync(Array(entries.prefix(Self.resyncLimit)))
    }

    private func resync(_ entries: [ListCollection.Entry]) async {
        guard let repairer, !entries.isEmpty else { return }
        let requests = entries.map { CardResyncRequest(room: $0.room, root: $0.id, indexedSteps: $0.steps) }
        guard let changed = try? await repairer.repair(requests), !changed.isEmpty else { return }  // best-effort: offline; the next load asks again
        await load()
    }

    /// The object that edits one entry; kept, so changes still on their way survive closing its sheet.
    func host(for entry: ListCollection.Entry) -> ListCollectionHost {
        if let host = hosts[entry.id] { return host }
        let room = entry.room, root = entry.id, sender = sender
        let messages = InteractiveMessageCoordinator(send: { [weak self] message throws(HaloError) in
            try await sender.send(message, to: room)
            await self?.sent(root)
        })
        let host = ListCollectionHost(entry: entry, me: me, messages: messages, now: now) { [environment] in await environment.members(room) }
        hosts[root] = host
        return host
    }

    private func sent(_ root: EventID) {
        let delay = echoDelay
        Task { [weak self] in
            try? await Task.sleep(for: delay)  // best-effort: cancelled with the app
            guard let self, let entry = entries.first(where: { $0.id == root }) else { return }
            await resync([entry])
        }
    }
}

/// One list or ledger of the collection, as its sheet sees it.
@MainActor @Observable
final class ListCollectionHost: InteractiveListHost {
    let interactive: TimelineInteractiveModel
    private(set) var members: [RoomMember] = []
    var senderNames: [UserID: String] { [:] }
    private var entry: ListCollection.Entry
    private let loadMembers: @Sendable () async -> [RoomMember]
    @ObservationIgnored private var membersRequested = false

    init(entry: ListCollection.Entry, me: UserID, messages: InteractiveMessageCoordinator, now: @escaping @Sendable () -> Date,
         loadMembers: @escaping @Sendable () async -> [RoomMember]) {
        self.entry = entry
        self.loadMembers = loadMembers
        interactive = TimelineInteractiveModel(messages: messages, now: now)
        interactive.ownUserID = me
    }

    func update(_ entries: [ListCollection.Entry]) {
        guard let new = entries.first(where: { $0.id == entry.id }) else { return }
        entry = new
        interactive.reconcile(new.operations)
    }

    func loadMembersIfNeeded() {
        guard !membersRequested else { return }
        membersRequested = true
        Task {
            members = await loadMembers()
            if members.isEmpty { membersRequested = false }
        }
    }

    func interactiveObject(_ root: EventID) -> InteractiveTimelineState.Object? { root == entry.id ? entry.object : nil }
}
