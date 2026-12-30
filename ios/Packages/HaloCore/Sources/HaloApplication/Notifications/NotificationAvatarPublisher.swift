import Foundation
import HaloDomain
import HaloFoundation

/// Keeps the notification extension's photos up to date for one account: the people of the direct chats at the top of the
/// list, and whoever's photo a chat on screen shows. Nobody else's photo is copied, and nothing is asked of the server for
/// people the person hasn't seen in Halo.
///
/// The chat list changes with every message, so it remembers what it has copied and what failed: a photo it knows costs no
/// file access and no download.
@MainActor
public final class NotificationAvatarPublisher {
    /// Where photos go now.
    public struct Target {
        let store: any NotificationAvatarPort
        let account: String
        let lockCount: Int

        /// - Parameter lockCount: how often App Lock was turned on; each time deletes the copies.
        public init(store: any NotificationAvatarPort, account: String, lockCount: Int) {
            self.store = store
            self.account = account
            self.lockCount = lockCount
        }
    }

    /// What is known about the copies of one target; forgotten as soon as they may have been deleted.
    private struct Memory {
        var account: String?
        var lockCount = 0
        /// Stored, and used since this memory began. Never more than the store keeps, so none of them has been dropped.
        var stored: Set<MediaRef> = []
        /// Photos that couldn't be copied, and when to try again.
        var retryAt: [MediaRef: Date] = [:]
        var loading: Set<MediaRef> = []
    }

    /// Leaves room in the store for people seen in groups.
    public static let directChatLimit = 50
    /// How long a photo that couldn't be copied is left alone; the phone may only have been offline.
    static let retryInterval: TimeInterval = 15 * 60
    /// The size the chat list loads its photos at, so both share one download.
    static let pixels = 96

    private let media: MediaLoader
    private let now: @Sendable () -> Date
    /// `nil` while signed out or with App Lock on. Read again after every wait: a photo that arrives after a sign-out must
    /// not be written behind the erase.
    private let target: @MainActor () -> Target?
    private var memory = Memory()
    /// Moves on whenever `memory` starts afresh, so a copy begun before doesn't count or get written after.
    private var epoch = 0

    public init(media: MediaLoader, now: @escaping @Sendable () -> Date = { Date() }, target: @escaping @MainActor () -> Target?) {
        self.media = media
        self.now = now
        self.target = target
    }

    /// Copies the photos of the people in the newest direct chats. Call it on sign-out and App Lock too, so it forgets them.
    public func update(rooms: [RoomSummary]) async {
        guard currentStore() != nil else { return }
        let avatars = rooms.lazy.filter { $0.membership == .joined && $0.isDirect }.compactMap(\.personPhoto).prefix(Self.directChatLimit)
        // One after another: this must not compete with the pictures on screen.
        for avatar in Array(avatars) {
            guard !Task.isCancelled else { return }
            await publish(avatar)
        }
    }

    /// Copies one photo unless it is stored already, being loaded, or failed a short while ago.
    public func publish(_ avatar: MediaRef) async {
        guard let store = currentStore(), !memory.stored.contains(avatar) else { return }
        if let retryAt = memory.retryAt[avatar], now() < retryAt { return }
        guard memory.loading.insert(avatar).inserted else { return }
        let started = epoch
        let isStored = await copy(avatar, to: store, started: started)
        guard isCurrent(started) else { return }
        memory.loading.remove(avatar)
        if isStored {
            memory.retryAt[avatar] = nil
            // Beyond the store's capacity the first ones may have been dropped: all are looked at again.
            if memory.stored.count >= store.capacity { memory.stored = [] }
            memory.stored.insert(avatar)
        } else {
            memory.retryAt[avatar] = now().addingTimeInterval(Self.retryInterval)
        }
    }

    private func copy(_ avatar: MediaRef, to store: any NotificationAvatarPort, started: Int) async -> Bool {
        if await store.has(avatar) { return true }
        guard isCurrent(started),
              let data = try? await media.thumbnail(avatar, width: Self.pixels, height: Self.pixels),  // best-effort: without a copy the notification shows no photo
              let prepared = await store.prepare(data),
              // Nothing may wait between this check and the write: signing out clears the target on this actor before it erases.
              isCurrent(started), store.save(prepared, for: avatar)
        else { return false }
        await store.trim()
        return true
    }

    private func isCurrent(_ started: Int) -> Bool { currentStore() != nil && epoch == started }

    /// The store to use now; starts a new memory when it isn't the one from before.
    private func currentStore() -> (any NotificationAvatarPort)? {
        let target = target()
        if target?.account != memory.account || (target?.lockCount ?? 0) != memory.lockCount {
            memory = Memory(account: target?.account, lockCount: target?.lockCount ?? 0)
            epoch += 1
        }
        return target?.store
    }
}
