import HaloDomain
import HaloFoundation
import Observation

/// What the list and ledger sheets need from whoever shows them: an open chat, or the Lists & Expenses collection.
@MainActor
protocol InteractiveListHost: AnyObject, Observable {
    /// Sends the changes and holds the ones still on their way.
    var interactive: TimelineInteractiveModel { get }
    var members: [RoomMember] { get }
    var senderNames: [UserID: String] { get }
    func loadMembersIfNeeded()
    /// The list or ledger at `root` with its changes applied; nil when it isn't loaded.
    func interactiveObject(_ root: EventID) -> InteractiveTimelineState.Object?
}

extension TimelineViewModel: InteractiveListHost {
    var members: [RoomMember] { composer.members }

    func interactiveObject(_ root: EventID) -> InteractiveTimelineState.Object? {
        guard case .live(let rows, _, _, _) = content else { return nil }
        return rows.last { $0.eventID == root }?.interactive
    }
}
