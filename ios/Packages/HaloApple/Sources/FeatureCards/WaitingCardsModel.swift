import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// How many cards wait for the signed-in person's answer, for the chat list's collections row. Read again each time the
/// index changes; each read also schedules the reminders of cards that expire, so they don't wait for the Cards page to open.
@MainActor @Observable
public final class WaitingCardsModel {
    public private(set) var count = 0
    public private(set) var latestActivity: Date?
    @ObservationIgnored private var following: Task<Void, Never>?
    private let pause: @Sendable () async -> Void

    /// `pause` runs between two reads: a sync writes the index many times in a row, and each read goes through every card.
    public init(pause: @escaping @Sendable () async -> Void = {
        try? await Task.sleep(for: .seconds(1))  // best-effort: cancelled when the account goes away
    }) {
        self.pause = pause
    }

    public func start(coordinator: CardCoordinator, me: UserID, changes: AsyncStream<Void>, reminders: (any LocalReminderPort)? = nil,
                      now: @escaping @Sendable () -> Date = { Date() }) {
        stop()
        following = Task { [weak self, pause] in
            await self?.read(coordinator, me: me, reminders: reminders, now: now())
            for await _ in changes {
                await pause()
                guard !Task.isCancelled else { return }
                await self?.read(coordinator, me: me, reminders: reminders, now: now())
            }
        }
    }

    public func stop() {
        following?.cancel()
        following = nil
        count = 0
        latestActivity = nil
    }

    private func read(_ coordinator: CardCoordinator, me: UserID, reminders: (any LocalReminderPort)?, now: Date) async {
        guard let cards = try? await coordinator.collection(for: me),  // best-effort: a locked phone can't read the index; the last count stays
              !Task.isCancelled else { return }
        let time = Int64((now.timeIntervalSince1970 * 1000).rounded())
        let waiting = CardCollection.waitingCount(cards, me: me, at: time)
        if waiting != count { count = waiting }
        let latest = CardCollection.waitingLatestActivity(cards, me: me, at: time).map { Date(timeIntervalSince1970: Double($0) / 1000) }
        if latest != latestActivity { latestActivity = latest }
        await reminders?.replace(.card, with: CardCoordinator.expiryReminders(cards, me: me, at: time))
    }
}
