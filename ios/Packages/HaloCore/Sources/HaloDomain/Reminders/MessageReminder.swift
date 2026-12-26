import Foundation
import HaloFoundation

/// "Remind me about this message": a local intent of this device, never Matrix state. It stays until the person finishes or
/// removes it, also after its notification fired, so nothing is lost when a notification is swiped away.
public struct MessageReminder: Sendable, Equatable, Identifiable {
    public let room: RoomID
    public let event: EventID
    /// The thread the message is in, so opening the reminder lands there.
    public let threadRoot: EventID?
    public let senderName: String?
    /// The message's text when the reminder was set; `nil` once the message was deleted, or when it couldn't be kept encrypted.
    public let preview: String?
    public let fireAt: Date
    public let createdAt: Date

    public var id: String { "\(room.rawValue)::\(event.rawValue)" }

    /// The most of a message that is kept.
    public static let maximumPreviewLength = 200

    public init(room: RoomID, event: EventID, threadRoot: EventID? = nil, senderName: String?, preview: String?, fireAt: Date, createdAt: Date) {
        self.room = room
        self.event = event
        self.threadRoot = threadRoot
        self.senderName = senderName
        self.preview = preview.map { String($0.prefix(Self.maximumPreviewLength)) }
        self.fireAt = fireAt
        self.createdAt = createdAt
    }

    public func moved(to date: Date) -> MessageReminder {
        MessageReminder(room: room, event: event, threadRoot: threadRoot, senderName: senderName, preview: preview, fireAt: date, createdAt: createdAt)
    }

    /// The same reminder without anything the message said.
    public func withoutContent() -> MessageReminder {
        MessageReminder(room: room, event: event, threadRoot: threadRoot, senderName: nil, preview: nil, fireAt: fireAt, createdAt: createdAt)
    }

    /// What the device schedules for it. The time is part of the key: moving a reminder whose notification is still shown makes a new one.
    public var local: LocalReminder {
        LocalReminder(kind: .message, key: "\(event.rawValue)@\(Int64(fireAt.timeIntervalSince1970))", room: room, event: event, threadRoot: threadRoot, fireAt: fireAt,
                      content: .message(sender: senderName, preview: preview))
    }
}

/// The times offered for a reminder, in the person's own calendar and time zone.
public enum ReminderTime: String, Sendable, CaseIterable, Identifiable {
    case inOneHour, tonight, tomorrowMorning

    public static let eveningHour = 19
    public static let morningHour = 9

    public var id: String { rawValue }

    /// `nil` when the time doesn't make sense any more ("Tonight" in the evening).
    public func date(after now: Date, calendar: Calendar) -> Date? {
        switch self {
        case .inOneHour:
            return now.addingTimeInterval(3_600)
        case .tonight:
            guard let evening = Self.time(Self.eveningHour, on: now, calendar: calendar), evening > now else { return nil }
            return evening
        case .tomorrowMorning:
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
            return Self.time(Self.morningHour, on: tomorrow, calendar: calendar)
        }
    }

    /// `hour` on the day of `date`; the next time that exists when the clocks skip it.
    public static func time(_ hour: Int, on date: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.startOfDay(for: date), matchingPolicy: .nextTime)
    }
}

extension ReminderTime {
    public var title: String {
        switch self {
        case .inOneHour: coreString("In 1 hour")
        case .tonight: coreString("Tonight")
        case .tomorrowMorning: coreString("Tomorrow morning")
        }
    }
}

/// How a reminder's time is written.
public enum ReminderText {
    /// "Today at 7:00 PM", "Tomorrow at 9:00 AM" or "Jan 4, 2027 at 9:00 AM", in the person's language.
    public static func time(_ date: Date, calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}
