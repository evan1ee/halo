import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Selecting several messages to copy, forward or delete together (MESSAGING FR-11, M20-16).
///
/// The selection is a set of event IDs, so it survives scrolling and new messages arriving; what is copied, forwarded or deleted is
/// worked out from the rows on screen at that moment, always in timeline order. A selected message that is no longer a message
/// (deleted by someone else) drops out of the count by itself.
@MainActor @Observable
public final class TimelineSelectionModel {
    /// The rows of the timeline, oldest first (set by `TimelineViewModel`).
    @ObservationIgnored var rows: @MainActor () -> [TimelineRow] = { [] }
    /// What the user may redact here, read from the room's power levels.
    @ObservationIgnored var loadPermissions: @MainActor () async -> RedactionPermissions = { .ownOnly }
    /// Deletes one message for everyone.
    @ObservationIgnored var deleteEvent: @MainActor (EventID) async throws(HaloError) -> Void = { _ in throw .unsupported("DELETE") }
    /// Whether forwarding is wired in this timeline.
    @ObservationIgnored var forwardingAvailable: @MainActor () -> Bool = { false }
    /// The forward sheet's model for these messages (oldest first); `nil` when forwarding isn't wired.
    @ObservationIgnored var makeForwardModel: @MainActor ([ForwardPayload]) -> ForwardViewModel? = { _ in nil }

    public private(set) var isSelecting = false
    public private(set) var selectedIDs: Set<EventID> = []
    public private(set) var permissions: RedactionPermissions = .ownOnly
    public private(set) var isDeleting = false
    /// What the last action said that the person must read: the selection limit, or how many deletions failed. Cleared by the next change.
    public private(set) var report: String?
    /// The delete confirmation is showing.
    public var confirmingDelete = false
    /// The forward sheet for the selection, while it is showing.
    public private(set) var forwardModel: ForwardViewModel?

    public init() {}

    // MARK: What is selected

    /// The selected messages that are still on screen, in timeline order.
    public var selectedRows: [TimelineRow] {
        rows().filter { $0.isSelectable && $0.eventID.map(selectedIDs.contains) == true }
    }

    public var count: Int { selectedRows.count }

    public func isSelected(_ row: TimelineRow) -> Bool { row.eventID.map(selectedIDs.contains) ?? false }

    /// The most messages one selection holds (shown to the person when they reach it).
    public nonisolated static var limit: Int { MessageSelectionPolicy.limit }

    // MARK: Entering, changing and leaving

    /// Starts selecting with `row` ticked (from its action sheet).
    public func begin(with row: TimelineRow) async {
        guard row.isSelectable, let id = row.eventID else { return }
        isSelecting = true
        selectedIDs = [id]
        report = nil
        permissions = await loadPermissions()
    }

    /// Ticks or unticks `row`. Reaching the limit leaves the selection as it is and says so.
    public func toggle(_ row: TimelineRow) {
        guard isSelecting, !isDeleting, row.isSelectable, let id = row.eventID else { return }
        report = nil
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else if MessageSelectionPolicy.canAdd(toCount: selectedIDs.count) {
            selectedIDs.insert(id)
        } else {
            report = String(localized: "You can select up to \(Self.limit) messages.", bundle: .module)
        }
    }

    /// Leaves selection mode and forgets the selection.
    public func cancel() {
        guard !isDeleting else { return }
        isSelecting = false
        selectedIDs = []
        report = nil
        confirmingDelete = false
        forwardModel = nil
    }

    // MARK: Copy

    /// The selected messages' text for the pasteboard, or `nil` when none has text (only photos or files, say).
    ///
    /// One message gives its text. Several from one person are joined by a line break. Several from more than one person each
    /// get a heading line with the sender and time, and a blank line between messages.
    public var copyText: String? { Self.copyText(for: selectedRows) }

    public var canCopy: Bool { copyText != nil }

    /// Hands the text to `write` and leaves selection mode.
    public func copy(_ write: (String) -> Void) {
        guard let text = copyText else { return }
        write(text)
        cancel()
    }

    nonisolated static func copyText(for rows: [TimelineRow]) -> String? {
        let items = rows.compactMap { row -> (row: TimelineRow, text: String)? in
            // A photo's "text" is its file name unless it has a caption: nothing worth copying.
            guard row.image == nil || row.showsText, let text = row.copyableText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return (row, text)
        }
        guard !items.isEmpty else { return nil }
        let senders = Set(items.map { $0.row.isOwn ? "" : ($0.row.senderID ?? $0.row.sender ?? "?") })
        if senders.count <= 1 { return items.map(\.text).joined(separator: "\n") }
        return items.map { item in
            let name = item.row.isOwn ? String(localized: "You", bundle: .module) : (item.row.sender ?? "?")
            let heading = item.row.time.map { "\(name), \($0)" } ?? name
            return "\(heading)\n\(item.text)"
        }.joined(separator: "\n\n")
    }

    // MARK: Forward

    /// Forward needs every selected message to be forwardable: a poll, say, can't be, and nothing is silently left out.
    public var canForward: Bool {
        let selected = selectedRows
        return forwardingAvailable() && !selected.isEmpty && !isDeleting && selected.allSatisfy(\.canForward)
    }

    /// Opens the forward sheet for the selected messages, in timeline order.
    public func beginForward() {
        guard canForward else { return }
        report = nil
        forwardModel = makeForwardModel(selectedRows.compactMap(\.forwardPayload))
    }

    /// The forward sheet closed; a cancel keeps the selection.
    public func endForward() { forwardModel = nil }

    /// The messages were forwarded: selection mode ends.
    public func forwardCompleted() { cancel() }

    // MARK: Delete

    /// Whether the user may delete one message here: their own, or another person's when the power levels allow it.
    public func canDelete(_ row: TimelineRow) -> Bool { permissions.allowsDeleting(isOwn: row.isOwn) }

    /// Delete is on only when every selected message may be deleted.
    public var canDelete: Bool {
        let selected = selectedRows
        return !selected.isEmpty && !isDeleting && selected.allSatisfy(canDelete)
    }

    /// Why Delete is off although something is selected, or `nil`.
    public var deleteBlockedReason: String? {
        let selected = selectedRows
        guard !selected.isEmpty, !selected.allSatisfy(canDelete) else { return nil }
        return String(localized: "You can't delete other people's messages in this chat.", bundle: .module)
    }

    /// Reads the power levels again, then asks for confirmation if Delete is still allowed.
    public func requestDelete() async {
        permissions = await loadPermissions()
        if canDelete { confirmingDelete = true }
    }

    /// Deletes the selected messages one after another, in timeline order. A failure doesn't stop the others; the messages that
    /// couldn't be deleted stay selected and one sentence says how many. When all went, selection mode ends.
    public func deleteSelected() async {
        confirmingDelete = false
        guard canDelete else { return }
        isDeleting = true
        report = nil
        defer { isDeleting = false }
        let targets = selectedRows.compactMap(\.eventID)
        var failures: [HaloError] = []
        for id in targets {
            do {
                try await deleteEvent(id)
                selectedIDs.remove(id)
            } catch {
                failures.append(error)
            }
        }
        guard let first = failures.first else {
            isSelecting = false
            selectedIDs = []
            return
        }
        report = failures.count == targets.count
            ? HaloErrorCopy.message(for: first, during: .deleteMessages)
            : String(localized: "Couldn't delete \(failures.count) of \(targets.count) messages. The others were deleted.", bundle: .module)
    }
}
