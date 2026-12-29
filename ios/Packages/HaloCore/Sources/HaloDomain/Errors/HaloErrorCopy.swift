import HaloFoundation

/// The only place a `HaloError` becomes words a person reads: short,
/// plain sentences that say what happened and what to do. `scripts/check_localisation.py` fails on a sentence chosen by
/// error case anywhere else. Reason codes stay in `HaloLog` and Diagnostics; they never reach the screen.
public enum HaloErrorCopy {
    /// The sentence for `error` when nothing more is known about what was being done.
    public static func message(for error: HaloError) -> String {
        switch error {
        case .network(retryable: true):
            coreString("Can't reach the server. Check your connection and try again.")
        case .network(retryable: false):
            coreString("The server couldn't complete this. Try again later.")
        case .unauthorized(soft: true):
            coreString("Your session expired. Sign in again to continue.")
        case .unauthorized(soft: false):
            coreString("Your session ended. Sign in again to continue.")
        case .forbidden:
            coreString("You don't have permission to do that.")
        case .notFound:
            coreString("That item could not be found.")
        case .crypto(.missingKeys):
            coreString("This message couldn't be decrypted yet. Verify this device to unlock older keys.")
        case .crypto(.unverifiedDevice):
            coreString("Verify this device first to continue.")
        case .crypto(.noBackup):
            coreString("Key backup isn't set up on this account yet.")
        case .crypto(.verificationFailed):
            coreString("Verification didn't match. Try again.")
        case .invalidInput("DEVICE_NOT_VERIFIED"):
            coreString("Verify this device first. Until then nobody can tell that what it sends comes from you.")
        case .invalidInput:
            coreString("Check what you entered and try again.")
        case .unsupported:
            coreString("This action isn't supported on your homeserver.")
        case .storage(.unavailable):
            coreString("Unlock your device and try again.")
        case .storage(.corrupted):
            coreString("Local data couldn't be read. Sign out and sign in again if this keeps happening.")
        case .storage(.migrationFailed):
            coreString("Halo couldn't update its local storage. Reinstall or sign in again.")
        case .cancelled:
            coreString("Cancelled.")
        case .internal:
            didNotWork
        }
    }

    /// The sentence for `error` while the person was doing `activity`: it says what happened to what they were doing, and
    /// falls back to the general sentence where that one already does.
    public static func message(for error: HaloError, during activity: Activity) -> String {
        switch activity {
        case .findServer, .signIn: account(error, signingIn: activity == .signIn)
        case .register: registration(error)
        case .signInWithQR, .linkDevice: qrSignIn(error, approving: activity == .linkDevice)
        case .deactivateAccount: deactivation(error)
        case .verifyWithRecoveryKey, .setUpRecovery, .resetIdentity: encryption(error, activity)
        case .startChat, .viewProfile, .changeRoom, .changeRoomPhoto, .loadMedia, .searchMessages, .shareToHalo, .browsePublicRooms:
            browsing(error, activity)
        case .previewRoom, .joinRoom, .rejoinRoom, .acceptInvitation, .declineInvitation, .requestToJoin, .cancelJoinRequest,
             .leaveRoom, .forgetRoom, .loadSpace, .manageSpace:
            roomState(error, activity)
        case .openRoomLink, .startLinkedChat: link(error, joining: activity == .openRoomLink)
        case .removeMember, .banMember, .unbanMember: moderation(error, activity)
        case .reportMessage, .reportRoom: report(error, activity)
        case .approveJoinRequest, .declineJoinRequest, .changeRole, .changeRoomAccess, .changeRoomAddress,
             .enableEncryption, .changeRoomDirectory,
             .upgradeRoom, .changePowerLevels, .changeServerACL, .changeOwnRoomProfile:
            roomAdmin(error, activity)
        case .openTimeline, .loadEditHistory, .changeMessage, .deleteMessages, .openFile, .openVideo, .playAudio, .pinMessage, .unpinMessage:
            reading(error, activity)
        case .sendMessage, .scheduleMessage, .changeScheduledMessage, .sendArticle, .readPicture, .sendPicture, .prepareVideo, .sendVideo, .sendFile, .sendPoll, .votePoll,
             .endPoll, .sendLocation, .sendSticker, .sendGIF, .forward, .sendInteractive:
            sending(error, activity)
        case .appLock: appLock(error)
        case .useCoin: coin(error)
        case .createPack, .renamePack, .addStickers, .deleteSticker, .deletePack: stickerPack(error, activity)
        }
    }

    static var didNotWork: String { coreString("That didn't work. Try again.") }
}
