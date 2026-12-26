import Foundation
import HaloFoundation

/// Durable storage of one account's message reminders. Implemented by `HaloPersistence`; faked in `HaloTestSupport`.
public protocol MessageReminderPort: Sendable {
    /// Every reminder, soonest first.
    func all() async throws(HaloError) -> [MessageReminder]
    /// Adds it, or replaces the one the message already has.
    func save(_ reminder: MessageReminder) async throws(HaloError)
    func remove(event: EventID, in room: RoomID) async throws(HaloError)
}

/// Schedules one account's local reminders on this device. Implemented in `HaloPlatform` over `UNUserNotificationCenter`.
public protocol LocalReminderPort: Sendable {
    /// Replaces the account's reminders of `kind`. When there are more than iOS keeps, the soonest are scheduled; call again
    /// whenever Halo runs, so the later ones follow.
    func replace(_ kind: LocalReminder.Kind, with reminders: [LocalReminder]) async
}
