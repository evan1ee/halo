import HaloFoundation

extension HaloErrorCopy {
    /// Halo Coin's own refusals (docs/coin/CLIENT.md §2, §6).
    static func coin(_ error: HaloError) -> String {
        switch error {
        case .invalidInput("COIN_ROOM_NOT_ENCRYPTED"):
            coreString("Points work only in encrypted chats.")
        case .invalidInput("COIN_ENTRY_IN_FLIGHT"):
            coreString("The last change is still on its way. Try again in a moment.")
        case .invalidInput("COIN_LEDGER_NOT_READY"):
            coreString("These points aren't fully loaded yet. Try again in a moment.")
        case .invalidInput("COIN_LEDGER_INCOMPLETE"):
            coreString("Some of these points' history can't be read yet, so nothing can be sent until it can.")
        default:
            message(for: error)
        }
    }
}
