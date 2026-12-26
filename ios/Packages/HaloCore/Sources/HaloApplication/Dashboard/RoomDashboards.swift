import HaloDomain
import HaloFoundation

/// The dashboards of the chats on screen, kept only while something shows them: the pill in a chat and the Dashboard tab over it
/// read the same one.
@MainActor
public final class RoomDashboards {
    private struct Shown { weak var model: RoomDashboardModel? }
    private var shown: [RoomID: Shown] = [:]

    public init() {}

    public func model(for room: RoomID, me: UserID, make: () -> RoomDashboardModel) -> RoomDashboardModel {
        if let model = shown[room]?.model, model.me == me { return model }
        shown = shown.filter { $0.value.model != nil }
        let model = make()
        shown[room] = Shown(model: model)
        return model
    }
}
