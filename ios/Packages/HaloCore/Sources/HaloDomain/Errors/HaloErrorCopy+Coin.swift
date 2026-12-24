import HaloFoundation

extension HaloErrorCopy {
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
        case .invalidInput("COIN_DEVICE_NOT_VERIFIED"):
            coreString("Verify this device first. Until then nobody can tell that what it sends comes from you.")
        case .invalidInput("COIN_ROOM_HAS_LEDGER"):
            coreString("This chat already has its points. A chat can have only one kind.")
        case .invalidInput("COIN_NOT_MEMBER"):
            coreString("Points can only go to someone in this chat.")
        default:
            message(for: error)
        }
    }
}
