import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in account's message reminders: keeps them, has the device schedule them, and forgets what a deleted message said.
/// It never reads or changes read state (AGENTS.md, invariant 2).
@MainActor @Observable
public final class ReminderCoordinator {
    /// What the message a reminder is about is now, as the server says.
    public typealias Recheck = @Sendable (EventID, RoomID) async throws(HaloError) -> SearchRecheck

    /// Every reminder, soonest first.
    public private(set) var reminders: [MessageReminder] = []
    /// There is a store to keep reminders in; without one "Remind me" isn't offered.
    public private(set) var isAvailable = false
    /// The store was read: `reminders` being empty means there are none.
    public private(set) var isLoaded = false

    @ObservationIgnored private var store: (any MessageReminderPort)?
    @ObservationIgnored private var scheduler: (any LocalReminderPort)?
    @ObservationIgnored private var recheck: Recheck?
    @ObservationIgnored private var checkedAt: [String: Date] = [:]
    /// Goes up with every account change: an answer that arrives later belongs to nobody.
    @ObservationIgnored private var generation = 0
    private let now: @Sendable () -> Date

    /// How often one message is asked about.
    static let recheckInterval: TimeInterval = 3_600

    public init(now: @escaping @Sendable () -> Date = { Date() }) { self.now = now }

    public func attach(store: any MessageReminderPort, scheduler: any LocalReminderPort, recheck: Recheck? = nil) async {
        detach()
        self.store = store
        self.scheduler = scheduler
        self.recheck = recheck
        isAvailable = true
        await reload()
    }

    public func detach() {
        generation += 1
        store = nil
        scheduler = nil
        recheck = nil
        checkedAt = [:]
        reminders = []
        isAvailable = false
        isLoaded = false
    }

    public func reminder(for event: EventID, in room: RoomID) -> MessageReminder? {
        reminders.first { $0.event == event && $0.room == room }
    }

    /// Reminders whose time has come, oldest first.
    public func due(at date: Date) -> [MessageReminder] { reminders.filter { $0.fireAt <= date } }

    /// Sets the reminder, or replaces the one the message has.
    public func set(_ reminder: MessageReminder) async throws(HaloError) {
        guard let store else { throw .storage(.unavailable) }
        try await store.save(reminder)
        await reload()
    }

    public func move(_ reminder: MessageReminder, to date: Date) async throws(HaloError) { try await set(reminder.moved(to: date)) }

    /// Finished or not wanted any more.
    public func remove(event: EventID, in room: RoomID) async throws(HaloError) {
        guard let store else { throw .storage(.unavailable) }
        try await store.remove(event: event, in: room)
        await reload()
    }

    /// Reads the store and schedules again: at launch, on coming to the front, and when App Lock changed what a notification may say.
    public func reload() async {
        guard let store, let scheduler else { return }
        let started = generation
        guard let loaded = try? await store.all(), started == generation else { return }  // best-effort: a suspended or locked database; what is scheduled stays
        if loaded != reminders { reminders = loaded }
        if !isLoaded { isLoaded = true }
        await scheduler.replace(.message, with: loaded.map(\.local))
    }

    /// Asks the server whether the messages still exist and drops the text of deleted ones. Each is asked about at most once an hour.
    public func forgetDeletedMessages() async {
        guard let recheck else { return }
        let started = generation, time = now()
        for reminder in reminders where reminder.preview != nil {
            if let last = checkedAt[reminder.id], time.timeIntervalSince(last) < Self.recheckInterval { continue }
            guard let answer = try? await recheck(reminder.event, reminder.room) else { continue }  // best-effort: offline; asked again next time
            guard started == generation else { return }
            checkedAt[reminder.id] = time
            if answer == .gone { await messageDeleted(reminder.event, in: reminder.room) }
        }
    }

    /// The message was deleted: the reminder stays, without what it said, also in a notification already scheduled.
    public func messageDeleted(_ event: EventID, in room: RoomID) async {
        guard let store, let reminder = reminder(for: event, in: room), reminder.preview != nil || reminder.senderName != nil else { return }
        try? await store.save(reminder.withoutContent())  // best-effort: `forgetDeletedMessages` finds it again
        await reload()
    }
}
