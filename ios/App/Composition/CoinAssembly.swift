import FeatureCoin
import Foundation
import HaloApplication
import HaloDomain
import HaloMatrixAdapter
import SwiftUI

/// Halo Coin's composition (docs/coin/CLIENT.md §1): one adapter object reads ledgers, sends, and names this session's device;
/// the account's `CoinService` comes from the search engine once it is attached.
extension AppRoot {
    static func coin(_ transport: MatrixCoinTransport) -> MessageSearchEngine.Coin {
        MessageSearchEngine.Coin(source: transport, transport: transport, identity: { await transport.identity() },
                                  isMember: { await transport.isJoinedMember($0, in: $1) })
    }

    /// The wallet's view model; nil before the account's index is open.
    func makeCoinWallet() -> CoinWalletViewModel? {
        guard let service = search.coinService else { return nil }
        let rooms = roomCoordinator, members = roomPort, search = search
        let environment = CoinWalletEnvironment(
            displayName: { user, room in
                let known = try? await members.members(room, limit: 200)  // best-effort: the ID's first part shows instead
                return known?.first { $0.userID == user.rawValue }?.displayName
            },
            roomName: { room in await rooms.rooms.first { $0.id == room }?.name },
            encryptedRooms: {
                await rooms.rooms.filter { $0.membership == .joined && $0.isEncrypted }
                    .map { CoinRoomChoice(id: $0.id, name: $0.name ?? $0.id.rawValue) }
            },
            changes: {
                let writes = search.indexWrites()
                return AsyncStream { continuation in
                    let task = Task { for await _ in writes { continuation.yield() } }
                    continuation.onTermination = { _ in task.cancel() }
                }
            })
        return CoinWalletViewModel(service: service, environment: environment)
    }
}

/// The wallet page pushed from the chat list's More menu (debug builds, D190).
struct CoinScreen: View {
    @State private var model: CoinWalletViewModel?

    init(root: AppRoot) { _model = State(initialValue: root.makeCoinWallet()) }

    var body: some View {
        if let model {
            CoinWalletView(model: model)
        } else {
            ContentUnavailableView("Points aren't available", systemImage: "circle.hexagongrid",
                                   description: Text("Unlock your device or sign in again to see your points."))
        }
    }
}
