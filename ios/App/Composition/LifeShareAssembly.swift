import FeatureLifeShare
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

    /// - Parameter targetRoom: the chat it was opened from (composer → More → LifeShare, D162); shares go only there.
    func makeLifeShare(targetRoom: RoomID? = nil) -> LifeShareViewModel? {
        guard let lifeShare else { return nil }
        let rooms = roomCoordinator
        return LifeShareViewModel(coordinator: lifeShare, rooms: {
            await rooms.rooms
                .filter { $0.membership == .joined }
                .map { LifeShareRoom(id: $0.id, name: $0.name ?? $0.id.rawValue, isEncrypted: $0.isEncrypted, isDirect: $0.isDirect) }
        }, targetRoom: targetRoom)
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

/// LifeShare for one chat, as a sheet from the composer's More tab (D162): the same dashboard, every share preselected to
/// this chat; it closes after a share so the person sees the new card.
struct LifeShareRoomSheet: View {
    @State private var model: LifeShareViewModel?
    private let close: @MainActor () -> Void

    init(root: AppRoot, room: RoomID, close: @escaping @MainActor () -> Void) {
        _model = State(initialValue: root.makeLifeShare(targetRoom: room))
        self.close = close
    }

    var body: some View {
        NavigationStack {
            if let model {
                LifeShareDashboardView(model: model, onClose: close)
                    .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView("LifeShare isn't available", systemImage: "heart.text.square",
                                       description: Text("Halo couldn't open its local storage. Restart Halo and try again."))
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { close() } } }
            }
        }
    }
}
