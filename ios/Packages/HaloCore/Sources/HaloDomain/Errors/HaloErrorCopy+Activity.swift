extension HaloErrorCopy {
    /// What the person was doing when it failed.
    public enum Activity: Sendable, Equatable, CaseIterable {
        // Signing in and encryption. `findServer` also covers what the sign-in screen says before any password was sent.
        case findServer, signIn, verifyWithRecoveryKey, setUpRecovery, resetIdentity
        // People, rooms and lists.
        case startChat, viewProfile, changeRoom, changeRoomPhoto, loadMedia, searchMessages, shareToHalo
        case previewRoom, joinRoom, rejoinRoom, acceptInvitation, declineInvitation, requestToJoin, cancelJoinRequest
        case leaveRoom, forgetRoom, openRoomLink, startLinkedChat
        case removeMember, banMember, unbanMember, reportMessage, reportRoom
        // Inside a chat.
        case openTimeline, loadEditHistory, changeMessage, deleteMessages, openFile, openVideo, playAudio, pinMessage, unpinMessage
        case sendMessage, sendArticle, readPicture, sendPicture, prepareVideo, sendVideo, sendFile, sendPoll, votePoll, endPoll
        case sendLocation, sendSticker, sendGIF, forward
        /// Dice, an effect or another interactive message (ADR-0028).
        case sendInteractive
        // The device's own check before App Lock opens, turns on or off (M20-15).
        case appLock
        // Halo Coin (ADR-0032).
        case useCoin
        // Sticker packs.
        case createPack, renamePack, addStickers, deleteSticker, deletePack
    }
}
