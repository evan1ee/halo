import Foundation

/// The one unconfirmed thing a chat's row says in place of its newest message.
public enum ChatRowStatus: Sendable, Equatable {
    /// A message failed for good and waits for the user; what can be done about it is offered in the chat.
    case notSent
    /// Text typed but not sent.
    case draft(String)
    /// A message goes out once there is a connection.
    case waitingToSend
    case sending

    /// Picks the status, most urgent first; `nil` shows the normal preview.
    ///
    /// A failure comes first because nothing else will tell the user. A draft never covers what others wrote and the user
    /// hasn't read. It only chooses what the row says: unread state, counts and the order of the list don't depend on it.
    public static func of(sendState: SendState, draft: String?, hasUnread: Bool, isOffline: Bool) -> ChatRowStatus? {
        if sendState == .failed(recoverable: false) { return .notSent }
        if !hasUnread, let draft, !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .draft(draft) }
        // A recoverable failure retries by itself, so it is still on its way.
        if sendState == .sent { return nil }
        return isOffline ? .waitingToSend : .sending
    }
}
