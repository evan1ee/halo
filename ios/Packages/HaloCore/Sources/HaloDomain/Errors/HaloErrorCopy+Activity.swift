extension HaloErrorCopy {
    /// What the person was doing when it failed.
    public enum Activity: Sendable, Equatable, CaseIterable {
        // Signing in and encryption. `findServer` also covers what the sign-in screen says before any password was sent.
        case findServer, signIn, register, deactivateAccount, verifyWithRecoveryKey, setUpRecovery, resetIdentity
        /// The new device's and the signed-in device's side of a QR sign-in.
        case signInWithQR, linkDevice
        // People, rooms and lists.
        case startChat, viewProfile, changeRoom, changeRoomPhoto, loadMedia, searchMessages, shareToHalo
        case previewRoom, joinRoom, rejoinRoom, acceptInvitation, declineInvitation, requestToJoin, cancelJoinRequest
        case leaveRoom, forgetRoom, openRoomLink, startLinkedChat, loadSpace, manageSpace
        case removeMember, banMember, unbanMember, reportMessage, reportRoom
        case approveJoinRequest, declineJoinRequest, changeRole, changeRoomAccess, changeRoomAddress
        case enableEncryption, changeRoomDirectory, browsePublicRooms
        case upgradeRoom, changePowerLevels, changeServerACL, changeOwnRoomProfile
        // Inside a chat.
        case openTimeline, loadEditHistory, changeMessage, deleteMessages, openFile, openVideo, playAudio, pinMessage, unpinMessage
        case sendMessage, sendArticle, readPicture, sendPicture, prepareVideo, sendVideo, sendFile, sendPoll, votePoll, endPoll
        case sendLocation, sendSticker, sendGIF, forward
        case scheduleMessage, changeScheduledMessage
        /// Dice, an effect or another interactive message.
        case sendInteractive
        // The device's own check before App Lock opens, turns on or off.
        case appLock
        case useCoin
        case createPack, renamePack, addStickers, deleteSticker, deletePack
    }
}
