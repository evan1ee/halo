import FeatureCoin
import FeatureTimeline
import HaloFoundation
import Foundation
import HaloApplication
import HaloDomain
import HaloMatrixAdapter
import SwiftUI

/// Halo Coin's composition (see `docs/ARCHITECTURE_RATIONALE.md`, ADR-0032): one adapter object reads ledgers, sends, and names this session's device;
/// the account's `CoinService` comes from the search engine once it is attached.
extension AppRoot {
    static func coin(_ transport: MatrixCoinTransport, identities: MatrixIdentityWatch) -> MessageSearchEngine.Coin {
        MessageSearchEngine.Coin(source: transport, transport: transport, identity: { await transport.identity() },
                                  isMember: { await transport.isJoinedMember($0, in: $1) }, identities: identities)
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
            },
            members: { room in
                let known = (try? await members.members(room, limit: 500)) ?? []  // best-effort: an empty list says no one to pick
                return known.compactMap { member in
                    guard !member.isMe, !member.isBanned, let id = try? UserID(member.userID) else { return nil }
                    return CoinMember(id: id, name: member.displayName ?? Self.localPart(of: id))
                }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            })
        return CoinWalletViewModel(service: service, environment: environment)
    }
}

extension AppRoot {
    /// What a chat's timeline needs for Coin transfer notices: this account's own ledger, read from its index, to
    /// check each notice against, and the index's writes to check again. "View in Wallet" only where the wallet is (debug builds).
    func configureCoin(_ model: TimelineViewModel, room: RoomID, openWallet: @escaping @MainActor (EventID, Int64) -> Void) {
        let search = search
        model.coin.ledger = { ledger, room in await search.coinService?.ledgerState(ledger, in: room) }
        model.coin.changes = {
            let writes = search.indexWrites()
            return AsyncStream { continuation in
                let task = Task { for await _ in writes { continuation.yield() } }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
        #if DEBUG
        model.coin.openWallet = openWallet
        model.coin.sendPanel = { [weak self] close in
            guard let wallet = self?.makeCoinWallet() else {
                return AnyView(ContentUnavailableView("Points aren't ready yet", systemImage: "circle.hexagongrid"))
            }
            return AnyView(CoinSendSheet(model: wallet, room: room, close: close))
        }
        #endif
        model.coin.attach(room: room)
        model.coin.follow()
    }
}

/// The wallet page pushed from the chat list's Points preset row (debug builds), or one ledger with an entry marked (a notice's
/// "View in Wallet").
struct CoinScreen: View {
    @State private var model: CoinWalletViewModel?
    private let focus: (ledger: EventID, seq: Int64)?

    init(root: AppRoot, focus: (EventID, Int64)? = nil) {
        _model = State(initialValue: root.makeCoinWallet())
        self.focus = focus.map { (ledger: $0.0, seq: $0.1) }
    }

    var body: some View {
        if let model, let focus {
            CoinLedgerPage(model: model, id: focus.ledger, focus: focus.seq)
        } else if let model {
            CoinWalletView(model: model)
        } else {
            ContentUnavailableView("Points aren't available", systemImage: "circle.hexagongrid",
                                   description: Text("Unlock your device or sign in again to see your points."))
        }
    }
}
