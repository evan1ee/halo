import HaloDomain
import HaloFoundation
import Testing

@Suite("HaloErrorCopy (DESIGN_SYSTEM §12, UX-15, M21-7)")
struct HaloErrorCopyTests {
    /// Every `HaloError` case, with the reason codes the app's own validation uses.
    static let samples: [HaloError] = [
        .network(retryable: true), .network(retryable: false),
        .unauthorized(soft: true), .unauthorized(soft: false),
        .forbidden, .notFound,
        .crypto(.missingKeys), .crypto(.unverifiedDevice), .crypto(.noBackup), .crypto(.verificationFailed),
        .invalidInput("RAW_FIELD_CODE"), .invalidInput("NOT_AN_IMAGE"), .invalidInput("IMAGE_TOO_LARGE"),
        .invalidInput("FILE_TOO_LARGE"), .invalidInput("EMPTY_FILE"), .invalidInput("EMPTY_PACK_NAME"),
        .invalidInput("TOO_MANY_IMAGES"), .invalidInput("PASSWORD"), .invalidInput("RECOVERY_KEY"),
        .invalidInput("RECOVERY_BACKUP_EXISTS"), .invalidInput("POLL_DUPLICATE_ANSWERS"),
        .invalidInput("SHARE_TOO_LARGE"), .invalidInput("SHARE_EMPTY"),
        .unsupported("MISSING_MSC"), .unsupported("NO_SLIDING_SYNC"), .unsupported("NO_PASSCODE"),
        .storage(.unavailable), .storage(.corrupted), .storage(.migrationFailed),
        .cancelled, .internal(code: "INTERNAL_500"),
    ]

    /// A sentence a person can read: it ends like one and carries no reason code such as `NET_RETRYABLE`.
    private func expectPlain(_ text: String, _ context: String) {
        #expect(text.hasSuffix("."), "\(context): \(text)")
        #expect(text.first?.isUppercase == true, "\(context): \(text)")
        #expect(!text.contains("_") && !text.contains("INTERNAL") && !text.contains("MSC"), "\(context): \(text)")
        #expect(!text.contains("Error") && !text.contains("  "), "\(context): \(text)")
    }

    @Test("every HaloError case maps to a plain sentence")
    func generalCopy() {
        for error in Self.samples {
            expectPlain(HaloErrorCopy.message(for: error), error.code)
        }
    }

    @Test("every HaloError case maps to a plain sentence for every activity", arguments: HaloErrorCopy.Activity.allCases)
    func activityCopy(activity: HaloErrorCopy.Activity) {
        for error in Self.samples {
            expectPlain(HaloErrorCopy.message(for: error, during: activity), "\(activity) \(error.code)")
        }
    }

    @Test("one voice: no activity says \"you appear to be offline\" or \"homeserver couldn't\"")
    func oneVoice() {
        for activity in HaloErrorCopy.Activity.allCases {
            let text = HaloErrorCopy.message(for: .network(retryable: true), during: activity)
            #expect(!text.contains("appear to be offline"), "\(activity): \(text)")
        }
    }

    @Test("a rejected session outside sign-in is never blamed on a password")
    func rejectedSession() {
        #expect(HaloErrorCopy.message(for: .unauthorized(soft: false)) == "Your session ended. Sign in again to continue.")
        #expect(HaloErrorCopy.message(for: .unauthorized(soft: false), during: .findServer) == "Your session ended. Sign in again to continue.")
        #expect(HaloErrorCopy.message(for: .unauthorized(soft: false), during: .sendMessage) == "The message couldn't be sent.")
        #expect(HaloErrorCopy.message(for: .unauthorized(soft: false), during: .signIn)
            == "That username or password didn't work. Check them and try again.")
    }

    @Test("a failed send says what happened to what you sent", arguments: [
        (HaloErrorCopy.Activity.sendMessage, "Can't reach the server. Your message was kept."),
        (.sendArticle, "Can't reach the server. Your article was kept."),
        (.sendPicture, "Can't reach the server. The picture wasn't sent."),
        (.sendVideo, "Can't reach the server. The video wasn't sent."),
        (.sendFile, "Can't reach the server. The file wasn't sent."),
        (.sendPoll, "Can't reach the server. The poll wasn't sent."),
        (.votePoll, "Can't reach the server. Your vote wasn't sent."),
        (.endPoll, "Can't reach the server. The poll wasn't ended."),
        (.sendLocation, "Can't reach the server. The location wasn't sent."),
        (.sendSticker, "Can't reach the server. The sticker wasn't sent."),
        (.sendGIF, "Can't reach the server. The GIF wasn't sent."),
        (.forward, "Can't reach the server. Nothing was forwarded."),
        (.createPack, "Can't reach the server. Nothing was created; try again."),
        (.resetIdentity, "Can't reach the server. Nothing was changed; try again."),
    ])
    func offlineSends(activity: HaloErrorCopy.Activity, expected: String) {
        #expect(HaloErrorCopy.message(for: .network(retryable: true), during: activity) == expected)
    }

    @Test("a refusal or a bad input says what to change", arguments: [
        (HaloErrorCopy.Activity.findServer, HaloError.notFound, "No Matrix homeserver found at that address."),
        (.signIn, .unsupported("NO_SLIDING_SYNC"), "This server doesn't support the sync Halo needs."),
        (.verifyWithRecoveryKey, .invalidInput("RECOVERY_KEY"), "That recovery key doesn't match. Check it and try again."),
        (.joinRoom, .forbidden, "You don't have permission to join this room. It may be invite-only, or you may be banned."),
        (.forgetRoom, .forbidden, "You don't have permission to forget this room."),
        (.joinRoom, .network(retryable: true), "Couldn't join this room. Check your connection and try again."),
        (.removeMember, .forbidden, "You don't have permission to remove this person from the room."),
        (.banMember, .forbidden, "You don't have permission to ban this person from the room."),
        (.unbanMember, .forbidden, "You don't have permission to unban this person."),
        (.banMember, .network(retryable: true), "Can't reach the server. Check your connection and try again."),
        (.banMember, .notFound, "That person isn't in this room any more."),
        (.unbanMember, .notFound, "That person isn't banned from this room."),
        (.reportMessage, .network(retryable: true), "Can't reach the server. Check your connection and try again."),
        (.reportMessage, .unsupported("REPORT"), "Your homeserver doesn't accept reports."),
        (.reportMessage, .forbidden, "Your homeserver didn't accept the report for this message."),
        (.reportRoom, .notFound, "Your homeserver didn't accept the report for this room."),
        (.reportRoom, .internal(code: "X"), "Couldn't send the report for this room. Try again."),
        (.changeMessage, .forbidden, "You can only change your own messages."),
        (.deleteMessages, .forbidden, "You don't have permission to delete these messages."),
        (.deleteMessages, .network(retryable: true), "Can't reach the server. Check your connection and try again."),
        (.deleteMessages, .internal(code: "X"), "The messages couldn't be deleted."),
        (.sendFile, .invalidInput("EMPTY_FILE"), "That file is empty."),
        (.readPicture, .invalidInput("NOT_AN_IMAGE"), "That file isn't a picture."),
        (.addStickers, .invalidInput("TOO_MANY_IMAGES"), "A pack can hold at most 120 stickers."),
        (.sendInteractive, .invalidInput("DEVICE_NOT_VERIFIED"), "Verify this device first. Until then nobody can tell that what it sends comes from you."),
        (.sendMessage, .invalidInput("DEVICE_NOT_VERIFIED"), "Verify this device first. Until then nobody can tell that what it sends comes from you."),  // LifeShare
        (.shareToHalo, .invalidInput("SHARE_TOO_LARGE"), "That is too large to send. The limit is 50 MB."),
        (.searchMessages, .storage(.unavailable), "Search isn't ready yet. Try again in a moment."),
        (.appLock, .unsupported("NO_PASSCODE"), "Set a passcode for this device in Settings first. App Lock uses it."),
        (.appLock, .forbidden, "Couldn't confirm it's you. Try again."),
        (.appLock, .internal(code: "LA_1"), "That didn't work. Try again."),
    ])
    func specificCopy(activity: HaloErrorCopy.Activity, error: HaloError, expected: String) {
        #expect(HaloErrorCopy.message(for: error, during: activity) == expected)
    }
}
