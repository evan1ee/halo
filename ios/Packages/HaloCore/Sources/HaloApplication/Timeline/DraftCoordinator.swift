import Foundation
import HaloDomain
import HaloFoundation

/// Keeps the unsent text of each room. The text lives in memory at once and is written to the store as
/// soon as one is attached (the database is per account, so it only exists after sign-in). Storage errors never block typing.
public actor DraftCoordinator {
    /// All unsent text of one account.
    public struct Snapshot: Sendable, Equatable {
        /// Whose drafts these are; `nil` before an account's store is attached. A reader compares it with the account it
        /// shows: the same room can be in two accounts, and a snapshot may still be on its way while the account changes.
        public let account: UserID?
        /// Only rooms with something typed.
        public let drafts: [RoomID: String]

        public init(account: UserID?, drafts: [RoomID: String]) {
            self.account = account
            self.drafts = drafts
        }
    }

    private var store: (any DraftPort)?
    private var account: UserID?
    private var cache: [RoomID: String] = [:]
    private var observers: [UUID: AsyncStream<Snapshot>.Continuation] = [:]
    /// Bumped by `reset()`; a read still running for the previous account doesn't fill the cache.
    private var generation = 0
    /// The newest store write; the next one waits for it.
    private var lastWrite: Task<Void, Never>?

    public init(store: (any DraftPort)? = nil) { self.store = store }

    /// The drafts now and after every change. Only the newest snapshot waits for a slow reader.
    public func changes() -> AsyncStream<Snapshot> {
        let (stream, continuation) = AsyncStream<Snapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.dropObserver(id) } }
        continuation.yield(snapshot)
        return stream
    }

    private func dropObserver(_ id: UUID) { observers[id] = nil }
    private var snapshot: Snapshot { Snapshot(account: account, drafts: cache.filter { !$0.value.isEmpty }) }
    private func publish() {
        guard !observers.isEmpty else { return }
        let snapshot = snapshot
        for observer in observers.values { observer.yield(snapshot) }
    }

    /// Attaches the store of `account` once it is known; drafts typed before that are written to it, and the stored ones are read.
    public func attach(_ store: any DraftPort, account: UserID) async {
        self.store = store
        self.account = account
        let started = generation
        for (room, text) in cache { try? await store.save(text, for: room) }  // best-effort: drafts are best effort; the text stays in the composer and is saved again on the next change
        let stored = (try? await store.drafts()) ?? [:]  // best-effort: the list then shows only what is typed in this run; opening a chat reads its draft again
        guard generation == started else { return }
        for (room, text) in stored where cache[room] == nil { cache[room] = text }  // what was typed meanwhile is newer
        publish()
    }

    /// The draft of `room`: what was typed in this run, else what the store holds.
    public func draft(for room: RoomID) async -> String {
        if let text = cache[room] { return text }
        let started = generation
        guard let store, let text = try? await store.draft(for: room), generation == started else { return "" }  // best-effort: drafts are best effort; the text stays in the composer and is saved again on the next change
        cache[room] = text
        return text
    }

    /// Forgets the signed-out account's drafts and detaches its store; the next account's store is attached later.
    public func reset() {
        generation += 1
        store = nil
        account = nil
        cache = [:]
        publish()
    }

    /// Remembers `text` as the draft of `room`; blank text removes it. Writes are best effort, and reach the store in the
    /// order they were made: a slow write of older text can't land after a newer one (the actor is re-entrant at `await`).
    public func save(_ text: String, for room: RoomID) async {
        let blank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // An empty entry (not removal) so a read racing the store write can't bring the old text back.
        let kept = blank ? "" : text
        if cache[room] ?? "" != kept {
            cache[room] = kept
            publish()
        } else {
            cache[room] = kept
        }
        guard let store else { return }
        let previous = lastWrite
        let write = Task {
            await previous?.value
            try? await store.save(text, for: room)  // best-effort: drafts are best effort; the text stays in the composer and is saved again on the next change
        }
        lastWrite = write
        await write.value
    }
}
