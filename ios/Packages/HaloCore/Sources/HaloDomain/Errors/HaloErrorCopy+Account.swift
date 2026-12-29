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
            coreString("This account is already on this device. Choose it in the account list.")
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

    static func qrSignIn(_ error: HaloError, approving: Bool) -> String {
        switch error {
        case .invalidInput("QR_CODE"):
            coreString("That isn't a sign-in code. Scan the code your other device shows for linking.")
        case .invalidInput("QR_OTHER_SIGNED_OUT"):
            coreString("The other device isn't signed in either. Use one that already has your account.")
        case .invalidInput("QR_OTHER_SIGNED_IN"):
            coreString("The other device is already signed in. Scan the code of the device you want to add.")
        case .invalidInput("QR_EXPIRED"):
            coreString("The code expired: from the code to the approval, you have about a minute. Start again with both devices ready.")
        case .invalidInput("QR_OTHER_ACCOUNT"):
            coreString("The new device didn't sign in to this account. If the approval page shows another account, switch to this one there, then try again.")
        case .invalidInput("QR_APPROVAL_PAGE"):
            coreString("The approval page doesn't belong to your server, so Halo didn't open it. Nothing was approved.")
        case .crypto(.verificationFailed):
            coreString("The two devices couldn't confirm each other. Start again and check the two digits.")
        case .crypto(.unverifiedDevice):
            coreString("This device can't approve others until it's verified. Verify it first, then try again.")
        case .crypto(.missingKeys):
            coreString("This device doesn't have all your encryption keys, so it can't approve others. Use another verified device, or sign in on the new one with your recovery key.")
        case .forbidden:
            coreString("The sign-in wasn't approved.")
        case .cancelled:
            coreString("The sign-in was cancelled.")
        case .unsupported("ACCOUNT_ALREADY_ADDED"):
            coreString("This account is already on this device. Choose it in the account list.")
        case .unsupported:
            coreString("This server doesn't support signing in with a QR code.")
        case .network, .storage:
            message(for: error)
        default:
            approving
                ? coreString("The new device couldn't be linked. Try again.")
                : coreString("Signing in with a QR code didn't work. Try again, or sign in another way.")
        }
    }

    static func registration(_ error: HaloError) -> String {
        switch error {
        case .invalidInput("USERNAME_TAKEN"):
            coreString("That username is already taken. Try a different one.")
        case .invalidInput("USERNAME_INVALID"):
            coreString("Usernames can use lowercase letters, numbers, dots, underscores, hyphens, equals, slashes, and plus signs.")
        case .invalidInput("NEW_PASSWORD"):
            coreString("The server didn't accept that password. Choose a longer or less common one.")
        case .invalidInput("REGISTRATION_TOKEN"):
            coreString("That registration token isn't valid. Check it and try again.")
        case .invalidInput("EMAIL_IN_USE"):
            coreString("That email address is already linked to an account.")
        case .invalidInput("EMAIL_INVALID"):
            coreString("Enter a valid email address and try again.")
        case .invalidInput("EMAIL_NOT_VERIFIED"):
            coreString("Confirm the link in your email before continuing.")
        case .forbidden:
            coreString("This server isn't accepting new accounts right now.")
        case .unsupported("NO_OIDC_REGISTRATION"):
            coreString("This server doesn't support creating an account through the browser from Halo.")
        case .unsupported("NO_REGISTRATION_TOKEN"):
            coreString("This server can't verify registration tokens.")
        case .unsupported("ACCOUNT_ALREADY_ADDED"):
            coreString("This account is already on this device. Choose it in the account list.")
        case .unsupported:
            coreString("This server requires a sign-up step Halo doesn't support.")
        default:
            message(for: error)
        }
    }

    static func deactivation(_ error: HaloError) -> String {
        switch error {
        case .invalidInput("CURRENT_PASSWORD"):
            coreString("That password is wrong. Your account was not deactivated.")
        case .unsupported("ACCOUNT_MANAGED_EXTERNALLY"):
            coreString("Manage and deactivate this account on your server provider's website.")
        case .network:
            coreString("Can't reach the server. Your account was not deactivated; try again.")
        default:
            coreString("Your account couldn't be deactivated. Try again.")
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
