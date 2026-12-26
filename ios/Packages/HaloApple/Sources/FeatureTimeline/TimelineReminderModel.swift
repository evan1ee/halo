import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// "Remind me" for the messages of one timeline.
@MainActor @Observable
public final class TimelineReminderModel {
    /// What a timeline needs to offer reminders.
    public struct Environment {
        let coordinator: ReminderCoordinator
        let requestAlerts: @MainActor () async -> Bool
        let openSettings: @MainActor () -> Void

        /// - Parameters:
        ///   - requestAlerts: whether iOS lets Halo show notifications, asking the person when they were never asked.
        ///   - openSettings: Halo's notification settings in iOS.
        public init(coordinator: ReminderCoordinator, requestAlerts: @escaping @MainActor () async -> Bool, openSettings: @escaping @MainActor () -> Void) {
            self.coordinator = coordinator
            self.requestAlerts = requestAlerts
            self.openSettings = openSettings
        }
    }

    /// What happened to the last reminder, shown for a moment.
    public enum Notice: Equatable {
        case set(String)
        /// Kept, but nothing will show: notifications are off.
        case setWithoutAlert(String)
        case removed
        case failed(String)
    }

    public private(set) var notice: Notice?
    /// The message a time is being picked for.
    public private(set) var picking: TimelineRow?

    @ObservationIgnored private var environment: Environment?
    private let room: RoomID?
    private let threadRoot: EventID?
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    init(room: RoomID?, threadRoot: EventID?, calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date) {
        self.room = room
        self.threadRoot = threadRoot
        self.calendar = calendar
        self.now = now
    }

    func use(_ environment: Environment?) { self.environment = environment }

    /// Whether `row` can have a reminder: a sent message, with somewhere to keep it.
    public func canRemind(_ row: TimelineRow) -> Bool {
        room != nil && environment?.coordinator.isAvailable == true && row.eventID != nil && row.isConversation && row.style != .placeholder
    }

    public func reminder(for row: TimelineRow) -> MessageReminder? {
        guard let room, let event = row.eventID else { return nil }
        return environment?.coordinator.reminder(for: event, in: room)
    }

    /// The offered times that still lie ahead.
    public var times: [(time: ReminderTime, date: Date)] {
        let current = now()
        return ReminderTime.allCases.compactMap { time in time.date(after: current, calendar: calendar).map { (time, $0) } }
    }

    /// Where the time picker starts: the reminder's own time while that is ahead, or the next full hour.
    public func suggestedDate(for row: TimelineRow) -> Date {
        let current = now()
        if let set = reminder(for: row)?.fireAt, set > current { return set }
        return calendar.nextDate(after: current, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? current.addingTimeInterval(3_600)
    }

    /// The earliest time that can be picked.
    public var earliestDate: Date { now().addingTimeInterval(60) }

    /// `date`, or the earliest time allowed: another day can make the time of day one that has passed.
    public func pickable(_ date: Date) -> Date { max(date, earliestDate) }

    public func beginPicking(_ row: TimelineRow) { if canRemind(row) { picking = row } }
    public func cancelPicking() { picking = nil }
    public func dismissNotice() { notice = nil }
    public func openSettings() { environment?.openSettings() }

    public func set(_ row: TimelineRow, at date: Date) async {
        picking = nil
        guard canRemind(row), let environment, let room, let event = row.eventID else { return }
        let current = now()
        let sender = row.isOwn ? String(localized: "You", bundle: .module) : row.sender
        do {
            try await environment.coordinator.set(MessageReminder(
                room: room, event: event, threadRoot: threadRoot, senderName: sender, preview: row.shortPreview, fireAt: max(date, current.addingTimeInterval(1)),
                createdAt: current))
        } catch {
            notice = .failed(String(localized: "The reminder couldn't be saved. Try again.", bundle: .module))
            return
        }
        let time = ReminderText.time(date, calendar: calendar)
        notice = await environment.requestAlerts() ? .set(time) : .setWithoutAlert(time)
    }

    public func remove(_ row: TimelineRow) async {
        guard let environment, let room, let event = row.eventID else { return }
        do {
            try await environment.coordinator.remove(event: event, in: room)
            notice = .removed
        } catch {
            notice = .failed(String(localized: "The reminder couldn't be removed. Try again.", bundle: .module))
        }
    }

    /// Messages of this timeline were deleted: their reminders forget what they said.
    func noteDeleted(in items: [TimelineItem]) {
        guard let room, let coordinator = environment?.coordinator, coordinator.reminders.contains(where: { $0.room == room && $0.preview != nil }) else { return }
        for item in items {
            guard case .event(let event) = item.content, case .redacted = event.kind, let id = event.eventID,
                  coordinator.reminder(for: id, in: room)?.preview != nil else { continue }
            Task { await coordinator.messageDeleted(id, in: room) }
        }
    }
}

extension TimelineRow {
    /// One line for what the message is, where the message itself isn't shown.
    var shortPreview: String {
        if let location { return location.title }
        if let poll { return "📊 \(poll.question)" }
        if showsInteractiveCard { return text }
        if let video { return video.caption ?? String(localized: "Video", bundle: .module) }
        if let audio { return audio.isVoice ? String(localized: "Voice message", bundle: .module) : audio.name }
        if let file { return file.name }
        if isSticker { return String(localized: "Sticker", bundle: .module) }
        if image != nil, !showsText { return String(localized: "Photo", bundle: .module) }
        return text
    }
}
