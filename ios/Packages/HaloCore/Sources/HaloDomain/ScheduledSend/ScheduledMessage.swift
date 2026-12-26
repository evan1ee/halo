import Foundation
import HaloFoundation

/// A message the homeserver sends later (MSC4140, ADR-0042). A local intent of this device like the coin outbox, never a copy of
/// Matrix state: the timeline shows the message only once the server has sent it.
public struct ScheduledMessage: Sendable, Equatable, Identifiable {
    public enum State: Sendable, Equatable {
        /// Asked for, without a clear answer: the server may or may not have it.
        case scheduling
        /// The server confirmed it.
        case scheduled
        /// Cancelling was asked for, without a clear answer.
        case cancelling
        /// Gone from the server's list since this time: sent, dropped, or cancelled elsewhere.
        case checking(since: Date)
        case notSent(NotSentReason)
    }

    public enum NotSentReason: String, Sendable, Equatable, CaseIterable {
        /// The server had it, or never got it, and the message isn't in the chat.
        case missing
        /// The chat can't be read far enough to tell. It may have been sent.
        case unconfirmed
        /// The chat was encrypted after it was scheduled; it was cancelled because it would have gone out readable by the server.
        case chatNowEncrypted
    }

    public let id: UUID
    public let room: RoomID
    public let text: String
    public let mentions: [Mention]
    public let replyTo: EventID?
    public let replyToSender: UserID?
    /// Whether the content was encrypted when it was scheduled.
    public let isEncrypted: Bool
    public let sendAt: Date
    public let requestedAt: Date
    public var delayID: String?
    public var state: State

    public init(id: UUID = UUID(), room: RoomID, text: String, mentions: [Mention] = [], replyTo: EventID? = nil, replyToSender: UserID? = nil,
                isEncrypted: Bool, sendAt: Date, requestedAt: Date, delayID: String? = nil, state: State = .scheduling) {
        self.id = id
        self.room = room
        self.text = text
        self.mentions = mentions
        self.replyTo = replyTo
        self.replyToSender = replyToSender
        self.isEncrypted = isEncrypted
        self.sendAt = Self.wholeMilliseconds(sendAt)
        self.requestedAt = Self.wholeMilliseconds(requestedAt)
        self.delayID = delayID
        self.state = state
    }

    /// What the server is asked to wait. Kept to the millisecond: it also recognises the message in the server's list when the answer got lost.
    public var delayMilliseconds: Int64 { Int64((sendAt.timeIntervalSince(requestedAt) * 1000).rounded()) }

    /// As stored, so the delay is the same after a restart.
    private static func wholeMilliseconds(_ date: Date) -> Date { Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000) }

    public var isNotSent: Bool { if case .notSent = state { true } else { false } }
    /// The server may still send it.
    public var isWaiting: Bool { !isNotSent }
}

/// What the homeserver allows; there is none where it doesn't offer delayed events.
public struct ScheduledSendLimits: Sendable, Equatable {
    public let maximumDelay: TimeInterval
    public let maximumWaiting: Int

    /// Sooner than this isn't scheduling, and leaves no time to cancel.
    public static let minimumDelay: TimeInterval = 60

    public init?(maximumDelay: TimeInterval, maximumWaiting: Int) {
        guard maximumDelay >= Self.minimumDelay, maximumWaiting > 0 else { return nil }
        self.maximumDelay = maximumDelay
        self.maximumWaiting = maximumWaiting
    }

    public func allows(_ date: Date, now: Date) -> Bool {
        let delay = date.timeIntervalSince(now)
        return delay >= Self.minimumDelay && delay <= maximumDelay
    }
}

/// One entry of the server's list of messages it is still to send.
public struct WaitingDelayedEvent: Sendable, Equatable {
    public let delayID: String
    public let room: RoomID
    public let delayMilliseconds: Int64

    public init(delayID: String, room: RoomID, delayMilliseconds: Int64) {
        self.delayID = delayID
        self.room = room
        self.delayMilliseconds = delayMilliseconds
    }
}

public enum ScheduleOutcome: Sendable, Equatable {
    case accepted(delayID: String)
    case refused(HaloError)
    /// No answer that says whether the server has it.
    case unclear
}

/// Whether a message that is gone from the server's list is in the chat.
public enum DelayedEventProof: Sendable, Equatable {
    case sent
    case absent
    /// The chat couldn't be read back to when the message was scheduled.
    case unreadable
}

/// The decisions about a scheduled message, without any I/O.
public enum ScheduledMessagePolicy {
    /// How long after its time, or after it went missing, an absent message may still turn up: a server may send 30 s late.
    public static let settleTime: TimeInterval = 60

    public enum Step: Sendable, Equatable {
        case unchanged
        case update(ScheduledMessage)
        /// Gone from the server: whether it was sent has to be looked up in the chat.
        case lookUp(ScheduledMessage)
    }

    /// What the server's list says about `message`. `known` are the delay IDs other messages have.
    public static func compare(_ message: ScheduledMessage, with waiting: [WaitingDelayedEvent], known: Set<String>, now: Date) -> Step {
        if message.isNotSent { return .unchanged }
        var updated = message
        if let id = message.delayID {
            guard !waiting.contains(where: { $0.delayID == id }) else {
                if case .checking = message.state { updated.state = .scheduled }
                return updated == message ? .unchanged : .update(updated)
            }
        } else {
            let matches = waiting.filter {
                $0.room == message.room && $0.delayMilliseconds == message.delayMilliseconds && !known.contains($0.delayID)
            }
            if let match = matches.first {
                updated.delayID = match.delayID
                if message.state != .cancelling { updated.state = .scheduled }
                return .update(updated)
            }
        }
        if message.state == .scheduled { updated.state = .checking(since: now) }
        return .lookUp(updated)
    }

    /// What a look-up in the chat means; `nil` when the message is dealt with and its row goes.
    public static func conclude(_ message: ScheduledMessage, _ proof: DelayedEventProof, now: Date) -> ScheduledMessage? {
        var updated = message
        switch (message.state, proof) {
        case (.notSent, _): return message
        case (_, .sent): return nil
        case (.cancelling, _):
            // Gone before its time: cancelled, as asked. Around its time the server may have been faster.
            return now < message.sendAt || isSettled(message, now: now) ? nil : message
        case (_, .absent), (_, .unreadable):
            guard isSettled(message, now: now) else { return message }
            updated.state = .notSent(proof == .absent ? .missing : .unconfirmed)
            return updated
        }
    }

    static func isSettled(_ message: ScheduledMessage, now: Date) -> Bool {
        if now >= message.sendAt.addingTimeInterval(settleTime) { return true }
        return switch message.state {
        case .checking(let since): now >= since.addingTimeInterval(settleTime)
        case .scheduling: now >= message.requestedAt.addingTimeInterval(settleTime)
        case .scheduled, .cancelling, .notSent: false
        }
    }

    /// When to look again by itself; `nil` when there is nothing to wait for.
    public static func nextCheck(_ messages: [ScheduledMessage], now: Date) -> Date? {
        messages.compactMap { message -> Date? in
            switch message.state {
            case .notSent: nil
            case .scheduled: message.sendAt > now ? message.sendAt.addingTimeInterval(5) : now.addingTimeInterval(30)
            case .checking, .scheduling, .cancelling: now.addingTimeInterval(15)
            }
        }.min()
    }
}
