import HaloFoundation

extension HaloErrorCopy {
    static func account(_ error: HaloError, signingIn: Bool) -> String {
        switch error {
        case .unauthorized(soft: false) where signingIn:
            coreString("That username or password didn't work. Check them and try again.")
        case .notFound:
            coreString("No Matrix homeserver found at that address.")
        case .invalidInput:
            coreString("Check the address and try again.")
        case .unsupported("ACCOUNT_ALREADY_ADDED"):
            coreString("This account is already on this iPhone. Choose it in the account list.")
        case .unsupported("NO_SLIDING_SYNC"):
            coreString("This server doesn't support the sync Halo needs.")
        case .unsupported:
            coreString("This server doesn't offer a sign-in method Halo supports.")
        case .storage(.unavailable):
            coreString("Secure storage isn't available yet. Unlock the device and try again.")
        case .storage(.corrupted):
            coreString("Halo's saved data on this phone can't be opened.")
        default:
            message(for: error)
        }
    }

    static func encryption(_ error: HaloError, _ activity: Activity) -> String {
        switch activity {
        case .verifyWithRecoveryKey:
            switch error {
            case .invalidInput("RECOVERY_KEY"): coreString("That recovery key doesn't match. Check it and try again.")
            case .network: message(for: error)
            default: coreString("This device couldn't be verified. Try again.")
            }
        case .setUpRecovery:
            if error.code.hasSuffix("RECOVERY_BACKUP_EXISTS") {
                coreString("A key backup from another session already exists on your account. A new recovery key replaces it: messages that are only in the old backup can't be restored afterwards.")
            } else if case .network = error {
                message(for: error)
            } else {
                coreString("The recovery key couldn't be created. Try again.")
            }
        default:
            switch error {
            case .invalidInput("PASSWORD"): coreString("Enter your account password.")
            case .unauthorized: coreString("That password doesn't match, or the approval wasn't completed. Nothing was changed.")
            case .network: coreString("Can't reach the server. Nothing was changed; try again.")
            default: coreString("The identity couldn't be reset. Try again.")
            }
        }
    }
}
