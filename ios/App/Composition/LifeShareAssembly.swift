import FeatureLifeShare
import FeatureTimeline
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import HaloPlatform
import SwiftUI

/// LifeShare wiring (ADR-0029, docs/features/LIFESHARE.md §8): the coordinator lives for the signed-in account, over
/// HealthKit, the SDK's send queue and the account's `halo.sqlite`.
extension AppRoot {
    /// Builds the coordinator when the account's database opens.
    func attachLifeShare(database: HaloDatabase, account: UserID) {
        lifeShare = LifeShareCoordinator(
            health: HealthKitDataSource(),
            sender: MatrixLifeSharePort(session: matrixSession),
            store: LifeShareStore(database: database, account: account))
    }

    func detachLifeShare() { lifeShare = nil }

    /// - Parameter targetRoom: the chat whose Share tab it serves (D163); shares go only there.
    func makeLifeShare(targetRoom: RoomID? = nil) -> LifeShareViewModel? {
        guard let lifeShare else { return nil }
        let rooms = roomCoordinator
        return LifeShareViewModel(coordinator: lifeShare, rooms: {
            await rooms.rooms
                .filter { $0.membership == .joined }
                .map { LifeShareRoom(id: $0.id, name: $0.name ?? $0.id.rawValue, isEncrypted: $0.isEncrypted, isDirect: $0.isDirect) }
        }, targetRoom: targetRoom)
    }

    /// The Share tab's LifeShare for one chat (D163): one view model per open room, a view per signal. Nil without a
    /// signed-in database, so the tab offers location alone.
    func makeLifeSharePanel(room: RoomID) -> LifeSharePanel? {
        guard let model = makeLifeShare(targetRoom: room) else { return nil }
        return { signal, close in AnyView(LifeShareSignalPanel(model: model, signal: signal, onShared: close)) }
    }

    /// One pass of opt-in automatic sharing (FR-A1…A6): on foreground and in background refresh. It does nothing unless the
    /// person turned automatic sharing on for at least one chat; what it shares is in the SDK's send queue when it returns.
    func runLifeShareAutomation() async {
        guard let lifeShare, await sessionIsReady() else { return }
        let report = await lifeShare.runAutomaticSharing()
        // Counts only; never what was shared or where (AGENTS §4.6).
        if !report.failures.isEmpty { log.info("lifeshare.automatic.retry_pending", error: report.failures.first?.error) }
    }
}

/// The LifeShare page pushed from the chat list's More menu.
struct LifeShareScreen: View {
    @State private var model: LifeShareViewModel?

    init(root: AppRoot) { _model = State(initialValue: root.makeLifeShare()) }

    var body: some View {
        if let model {
            LifeShareDashboardView(model: model)
        } else {
            ContentUnavailableView("LifeShare isn't available", systemImage: "heart.text.square",
                                   description: Text("Halo couldn't open its local storage. Restart Halo and try again."))
        }
    }
}

