import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Where a report goes and who to write to when that admin does nothing (M20-7, D141).
public struct ReportContext: Sendable, Equatable {
    /// The host of the user's own homeserver, whose admin receives every report.
    public let homeserverHost: String
    /// Halo's support address; `nil` omits the "write to us" line. Halo runs no report inbox.
    public let supportAddress: String?

    public init(homeserverHost: String, supportAddress: String?) {
        self.homeserverHost = homeserverHost
        let trimmed = supportAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.supportAddress = trimmed.flatMap { $0.isEmpty || $0.hasPrefix("$(") ? nil : $0 }
    }

    /// The context for the signed-in account: its homeserver is the part of the user ID after the colon.
    public init?(account: UserID?, supportAddress: String?) {
        guard let raw = account?.rawValue, let colon = raw.firstIndex(of: ":") else { return nil }
        let host = String(raw[raw.index(after: colon)...])
        guard !host.isEmpty else { return nil }
        self.init(homeserverHost: host, supportAddress: supportAddress)
    }
}

/// The report sheet's logic: what is reported, why, and the optional follow-up (block the sender, leave the room).
@MainActor @Observable
public final class ReportModel: Identifiable {
    public enum Subject: Sendable, Equatable {
        case message(EventID)
        case room
    }

    /// The reasons offered. `reportLabel` is the stable English text that is sent to the admin.
    public enum Reason: CaseIterable, Sendable, Identifiable {
        case spam, harassment, inappropriate, other
        public var id: Self { self }
        public var reportLabel: String {
            // l10n:exempt: report text sent to the homeserver admin, never shown in the app
            switch self {
            case .spam: "Spam"  // l10n:exempt: sent to the admin
            case .harassment: "Harassment or hate"  // l10n:exempt: sent to the admin
            case .inappropriate: "Inappropriate content"  // l10n:exempt: sent to the admin
            case .other: "Other"  // l10n:exempt: sent to the admin
            }
        }
    }

    public enum Phase: Equatable {
        case editing
        case sending
        /// The report was sent. `followUpError` is set when the optional block/leave step then failed.
        case sent(followUpError: String?)
    }

    /// The optional second step of a report: ignoring the sender, or leaving the room.
    public struct FollowUp {
        /// Who gets blocked (a display name or ID) for the toggle's label; unused for leaving.
        public let name: String?
        let activity: HaloErrorCopy.Activity
        let run: @MainActor () async throws(HaloError) -> Void

        public init(name: String?, activity: HaloErrorCopy.Activity, run: @escaping @MainActor () async throws(HaloError) -> Void) {
            self.name = name
            self.activity = activity
            self.run = run
        }
    }

    public let subject: Subject
    public let context: ReportContext
    public let followUp: FollowUp?
    public var reason: Reason?
    public var otherText = ""
    /// "Also block <sender>" / "Also leave the room"; off unless the person turns it on.
    public var alsoFollowUp = false
    public private(set) var phase: Phase = .editing
    public private(set) var error: String?

    private let room: RoomID
    private let rooms: any RoomPort

    public init(subject: Subject, room: RoomID, rooms: any RoomPort, context: ReportContext, followUp: FollowUp?) {
        self.subject = subject
        self.room = room
        self.rooms = rooms
        self.context = context
        self.followUp = followUp
    }

    /// A room report needs a reason; a message report may go without one.
    public var canSubmit: Bool {
        guard phase == .editing else { return false }
        if case .room = subject { return reason != nil }
        return true
    }

    public var isSending: Bool { phase == .sending }

    /// The reason text sent: the label, plus the free text of "Other" when given.
    var reasonText: String? {
        guard let reason else { return nil }
        let detail = reason == .other ? otherText.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return detail.isEmpty ? reason.reportLabel : "\(reason.reportLabel): \(detail)"
    }

    private var activity: HaloErrorCopy.Activity {
        if case .room = subject { .reportRoom } else { .reportMessage }
    }

    public func submit() async {
        guard canSubmit else { return }
        phase = .sending
        error = nil
        do throws(HaloError) {
            switch subject {
            case .message(let event): try await rooms.reportMessage(event, in: room, reason: reasonText)
            case .room: try await rooms.reportRoom(room, reason: reasonText ?? "")
            }
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: activity)
            phase = .editing
            return
        }
        var followUpError: String?
        if alsoFollowUp, let followUp {
            do throws(HaloError) { try await followUp.run() } catch {
                followUpError = HaloErrorCopy.message(for: error, during: followUp.activity)
            }
        }
        phase = .sent(followUpError: followUpError)
    }
}
