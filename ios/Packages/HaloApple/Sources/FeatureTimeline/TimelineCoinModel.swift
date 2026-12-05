import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Halo Coin transfer notices in the open room (D190, amended; docs/coin/CLIENT.md §6a). A notice is only a notification: this
/// model asks the account's own verified copy of the ledger what it says about the notice, and again after every write to the
/// index, so a notice that arrives before its settlement turns to "settled" once the settlement is read. It never writes.
@MainActor @Observable
public final class TimelineCoinModel {
    /// This device's reduced ledger (nil: not known here). `nil` closure: no Coin for the account, every notice stays "checking".
    @ObservationIgnored public var ledger: (@Sendable (EventID, RoomID) async -> CoinLedgerState?)?
    /// Index writes; each one checks the notices again.
    @ObservationIgnored public var changes: (@MainActor () -> AsyncStream<Void>)?
    /// Opens the wallet at a ledger's entry (`seq`); `nil` hides "View in Wallet" (the wallet is in debug builds only, D190).
    @ObservationIgnored public var openWallet: (@MainActor (EventID, Int64) -> Void)?
    /// Sending points to someone in this chat, from the More tab (debug builds until the legal sign-off, D190); nil hides it.
    @ObservationIgnored public var sendPanel: CardDesignerPanel?

    /// By the notice's event ID.
    public private(set) var statuses: [EventID: CoinTransferModule.Status] = [:]
    private var notices: [EventID: (notice: CoinTransferModule.Notice, sender: UserID)] = [:]
    private(set) var room: RoomID?

    public init() {}

    public func attach(room: RoomID) { self.room = room }

    public func status(of event: EventID) -> CoinTransferModule.Status { statuses[event] ?? .checking }

    /// Checks one notice now and keeps it for the next index write.
    public func check(_ notice: CoinTransferModule.Notice, event: EventID, sender: UserID) async {
        notices[event] = (notice, sender)
        statuses[event] = await Self.status(of: notice, sender: sender, room: room, ledger: ledger)
    }

    @ObservationIgnored private var following: Task<Void, Never>?

    /// Checks every shown notice again after each index write, for as long as this model lives (or until `attach` again).
    public func follow() {
        following?.cancel()
        guard let changes else { return }
        let stream = changes()
        following = Task { [weak self] in
            for await _ in stream {
                guard let self, !Task.isCancelled else { return }
                await self.recheck()
            }
        }
    }

    func recheck() async {
        for (event, shown) in notices {
            statuses[event] = await Self.status(of: shown.notice, sender: shown.sender, room: room, ledger: ledger)
        }
    }

    isolated deinit { following?.cancel() }

    static func status(of notice: CoinTransferModule.Notice, sender: UserID, room: RoomID?,
                       ledger: (@Sendable (EventID, RoomID) async -> CoinLedgerState?)?) async -> CoinTransferModule.Status {
        guard let room, let ledger, let id = notice.ledgerID else { return .checking }
        return CoinTransferModule.verify(notice, sender: sender, ledger: await ledger(id, room))
    }
}
