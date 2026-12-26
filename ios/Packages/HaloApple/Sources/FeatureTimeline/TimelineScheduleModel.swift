import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Scheduled Send in one chat (ADR-0042): the times, the chat's scheduled messages, and what happened last.
@MainActor @Observable
public final class TimelineScheduleModel {
    /// What a timeline needs to offer it.
    public struct Environment {
        let coordinator: ScheduledSendCoordinator
        let isEncryptedGroup: @MainActor () async -> Bool

        /// - Parameter isEncryptedGroup: whether somebody could join before the message is sent and not be able to read it.
        public init(coordinator: ScheduledSendCoordinator, isEncryptedGroup: @escaping @MainActor () async -> Bool) {
            self.coordinator = coordinator
            self.isEncryptedGroup = isEncryptedGroup
        }
    }

    public enum Sheet: String, Identifiable {
        case time, list
        public var id: String { rawValue }
    }

    /// What happened last, shown for a moment.
    public enum Notice: Equatable {
        case scheduled(String)
        /// The server's answer got lost; the list shows what comes of it.
        case unconfirmed
        case messageCancelled
        case alreadySent
        case checking
        /// Editing needs the message field, and something is in it.
        case composerInUse
        /// Back in the message field, but the message it answered isn't loaded.
        case replyNotKept
        case failed(String)
    }

    public internal(set) var notice: Notice?
    public var sheet: Sheet?
    public private(set) var isEncryptedGroup = false

    @ObservationIgnored private(set) var environment: Environment?
    /// `nil` in a thread, where nothing can be scheduled.
    let room: RoomID?
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    init(room: RoomID?, calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date) {
        self.room = room
        self.calendar = calendar
        self.now = now
    }

    func use(_ environment: Environment?) { self.environment = environment }

    public var isAvailable: Bool { room != nil && environment?.coordinator.isAvailable == true }

    /// This chat's messages, soonest first; also where the server stopped offering it.
    public var messages: [ScheduledMessage] { room.flatMap { environment?.coordinator.messages(in: $0) } ?? [] }

    func setReading(_ isReading: Bool) {
        if let room { environment?.coordinator.setReading(room, isReading) }
    }

    // MARK: Times

    /// The offered times that still lie ahead and that the server allows.
    public var times: [(time: ReminderTime, date: Date)] {
        let current = now()
        guard let limits = environment?.coordinator.limits else { return [] }
        return ReminderTime.allCases.compactMap { time in
            time.date(after: current, calendar: calendar).flatMap { limits.allows($0, now: current) ? (time, $0) : nil }
        }
    }

    /// What can be picked: whole minutes, with a minute to spare at both ends for the time spent choosing.
    public var pickableDates: ClosedRange<Date> {
        let current = now()
        let first = calendar.nextDate(after: current.addingTimeInterval(120), matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? current.addingTimeInterval(180)
        let last = current.addingTimeInterval((environment?.coordinator.limits?.maximumDelay ?? 0) - 60)
        return first...max(first, last)
    }

    /// Where the picker starts: tomorrow morning, or the closest the server allows.
    public var suggestedDate: Date {
        let range = pickableDates
        let morning = ReminderTime.tomorrowMorning.date(after: now(), calendar: calendar) ?? range.lowerBound
        return min(max(morning, range.lowerBound), range.upperBound)
    }

    func text(for date: Date) -> String { ReminderText.time(date, calendar: calendar) }

    /// Its time has passed, and the server still has it.
    func isLate(_ message: ScheduledMessage) -> Bool { message.state == .scheduled && message.sendAt < now() }

    // MARK: Actions

    public func beginPicking() {
        guard isAvailable else { return }
        sheet = .time
        Task { isEncryptedGroup = await environment?.isEncryptedGroup() ?? false }
    }

    public func openList() {
        sheet = .list
        Task { await environment?.coordinator.check() }
    }

    public func dismissNotice() { notice = nil }

    /// `true` when the server certainly doesn't send it any more.
    @discardableResult
    public func cancel(_ message: ScheduledMessage) async -> Bool {
        guard let coordinator = environment?.coordinator else { return false }
        do {
            switch try await coordinator.cancel(message.id) {
            case .cancelled:
                notice = message.isNotSent ? nil : .messageCancelled
                return true
            case .alreadySent: notice = .alreadySent
            case .unclear: notice = .checking
            }
        } catch { notice = .failed(HaloErrorCopy.message(for: error, during: .changeScheduledMessage)) }
        return false
    }

    public func sendNow(_ message: ScheduledMessage) async {
        do { try await environment?.coordinator.sendNow(message.id) } catch {
            notice = .failed(HaloErrorCopy.message(for: error, during: .changeScheduledMessage))
        }
    }
}

extension TimelineViewModel {
    /// Text only: the server takes a finished event, and a file would have to be uploaded and kept for it.
    public var canSchedule: Bool {
        scheduling.isAvailable && composer.canSend && composer.editing == nil && composer.pendingPhotos.isEmpty && composer.pendingVideos.isEmpty
            && composer.pendingFiles.isEmpty
    }

    /// Hands the draft to the server to send at `date`. The text leaves the message field only once it is kept as a scheduled message.
    public func schedule(at date: Date) async {
        scheduling.sheet = nil
        guard canSchedule, let room = scheduling.room, let coordinator = scheduling.environment?.coordinator else { return }
        let replied = composer.replyingTo
        composer.isSending = true
        composer.sendError = nil
        defer { composer.isSending = false }
        do {
            let message = try await coordinator.schedule(
                composer.draft, mentions: composer.pendingMentions, replyTo: replied?.eventID,
                replyToSender: replied?.isOwn == true ? nil : replied?.senderID.flatMap { try? UserID($0) }, in: room, at: date)  // best-effort: a reply without the mention still is one
            composer.replyingTo = nil
            composer.pendingMentions = []
            composer.draft = ""
            scheduling.notice = message.state == .scheduled ? .scheduled(scheduling.text(for: message.sendAt)) : .unconfirmed
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .scheduleMessage)
        }
    }

    /// Cancels a scheduled message and puts it back into the message field.
    public func editScheduled(_ message: ScheduledMessage) async {
        guard composer.draft.isEmpty, composer.editing == nil, composer.replyingTo == nil else {
            scheduling.notice = .composerInUse
            return
        }
        guard await scheduling.cancel(message) else { return }
        scheduling.sheet = nil
        scheduling.notice = nil
        // Something may have been typed while the server was asked.
        composer.draft = composer.draft.isEmpty ? message.text : message.text + "\n" + composer.draft
        composer.pendingMentions = message.mentions
        guard let event = message.replyTo else { return }
        if case .live(let rows, _, _, _) = content, let row = rows.first(where: { $0.eventID == event }) {
            composer.replyingTo = row
        } else {
            scheduling.notice = .replyNotKept
        }
    }
}
