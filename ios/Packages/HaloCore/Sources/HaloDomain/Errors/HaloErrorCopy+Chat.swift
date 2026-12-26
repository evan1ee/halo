import HaloFoundation

extension HaloErrorCopy {
    static func reading(_ error: HaloError, _ activity: Activity) -> String {
        let offline = error == .network(retryable: true)
        return switch activity {
        case .openTimeline:
            error == .notFound ? coreString("This room isn't available.") : coreString("The messages couldn't be loaded.")
        case .loadEditHistory:
            offline ? coreString("Can't reach the server.") : coreString("The edit history isn't available.")
        case .changeMessage:
            if case .network = error { message(for: error) } else if error == .forbidden {
                coreString("You can only change your own messages.")
            } else {
                didNotWork
            }
        case .deleteMessages:
            if case .network = error { message(for: error) } else if error == .forbidden {
                coreString("You don't have permission to delete these messages.")
            } else {
                coreString("The messages couldn't be deleted.")
            }
        case .openFile:
            offline ? coreString("Can't reach the server. The file wasn't opened.") : coreString("The file couldn't be opened.")
        case .openVideo:
            offline ? coreString("Can't reach the server. The video wasn't opened.") : coreString("The video couldn't be opened.")
        case .playAudio:
            if offline { coreString("Can't reach the server.") } else if case .invalidInput = error {
                coreString("This audio file is too large to play here.")
            } else {
                coreString("Couldn't load audio.")
            }
        case .pinMessage:
            offline ? coreString("Can't reach the server. Pin change wasn't saved.") : coreString("Couldn't pin this message.")
        default:
            offline ? coreString("Can't reach the server. Pin change wasn't saved.") : coreString("Couldn't unpin this message.")
        }
    }

    static func sending(_ error: HaloError, _ activity: Activity) -> String {
        if let refused = refusedContent(error, activity) { return refused }
        let words = sendWords(activity)
        // A vote or a poll's end is a small change: any network failure is "not sent". The rest say so only when a retry can work.
        if case .network(let retryable) = error, retryable || activity == .votePoll || activity == .endPoll {
            return words.offline
        }
        return words.failed
    }

    /// What is wrong with the content itself, when that is the reason.
    private static func refusedContent(_ error: HaloError, _ activity: Activity) -> String? {
        guard case .invalidInput(let reason) = error else { return nil }
        return switch (activity, reason) {
        case (_, "DEVICE_NOT_VERIFIED"): message(for: error)
        case (.scheduleMessage, "SCHEDULE_DATE"): coreString("Pick another time.")
        case (.scheduleMessage, "SCHEDULE_COUNT"): coreString("Your server doesn't take more scheduled messages. Cancel one, or wait until one is sent.")
        case (.readPicture, "NOT_AN_IMAGE"), (.sendPicture, "NOT_AN_IMAGE"): coreString("That file isn't a picture.")
        case (.readPicture, "IMAGE_TOO_LARGE"), (.sendPicture, "IMAGE_TOO_LARGE"): coreString("That picture is too large to send.")
        case (.prepareVideo, "FILE_TOO_LARGE"): coreString("That video is too large to send.")
        case (.prepareVideo, "EMPTY_FILE"): coreString("That video is empty.")
        case (.sendFile, "FILE_TOO_LARGE"): coreString("That file is too large to send.")
        case (.sendFile, "EMPTY_FILE"): coreString("That file is empty.")
        case (.sendFile, _): coreString("That file can't be sent.")
        case (.sendPoll, "POLL_DUPLICATE_ANSWERS"): coreString("Two answers are the same.")
        case (.sendPoll, _): coreString("A poll needs a question and at least two answers.")
        case (.sendInteractive, "EFFECT_TEXT"): coreString("The text is too long (200 characters at most).")
        case (.sendInteractive, "DICE"): coreString("Roll 1 to 5 dice with 4 to 100 sides.")
        case (.sendInteractive, "LEDGER"): coreString("Give the ledger a name and a three-letter currency.")
        case (.sendInteractive, "LEDGER_EXPENSE"): coreString("Check the amount, the description and how it's split.")
        case (.sendInteractive, "LEDGER_SETTLEMENT"): coreString("A payment needs an amount and two different people.")
        case (.sendInteractive, "LIST"): coreString("Give the list a title and at most 100 items.")
        case (.sendInteractive, "CARD"): coreString("A card needs a title (80 characters at most) and a description of 500 at most.")
        case (.sendInteractive, "CARD_SELF"): coreString("Choose someone else to give the card to.")
        case (.sendInteractive, "CARD_EXPIRED"): coreString("Pick an expiry date in the future.")
        case (.sendInteractive, "CARD_NOTE"): coreString("The note is too long (200 characters at most).")
        case (.sendInteractive, "CARD_NOT_ALLOWED"): coreString("That isn't possible for this card any more.")
        case (.sendInteractive, "CARD_STEP_PENDING"): coreString("Wait until the last step has been sent.")
        default: nil
        }
    }

    private static func sendWords(_ activity: Activity) -> (offline: String, failed: String) {
        switch activity {
        case .sendMessage:
            (coreString("Can't reach the server. Your message was kept."), coreString("The message couldn't be sent."))
        case .scheduleMessage:
            (coreString("Can't reach the server. The message wasn't scheduled; your text was kept."), coreString("The message couldn't be scheduled. Your text was kept."))
        case .changeScheduledMessage:
            (coreString("Can't reach the server. The message is still scheduled."), coreString("That didn't work. The message is still scheduled."))
        case .sendArticle:
            (coreString("Can't reach the server. Your article was kept."), coreString("The article couldn't be sent."))
        case .readPicture:
            (coreString("That picture couldn't be read."), coreString("That picture couldn't be read."))
        case .sendPicture:
            (coreString("Can't reach the server. The picture wasn't sent."), coreString("The picture couldn't be sent."))
        case .prepareVideo:
            (coreString("That video couldn't be prepared."), coreString("That video couldn't be prepared."))
        case .sendVideo:
            (coreString("Can't reach the server. The video wasn't sent."), coreString("The video couldn't be sent."))
        case .sendFile:
            (coreString("Can't reach the server. The file wasn't sent."), coreString("The file couldn't be sent."))
        case .sendPoll:
            (coreString("Can't reach the server. The poll wasn't sent."), coreString("The poll couldn't be sent."))
        case .votePoll:
            (coreString("Can't reach the server. Your vote wasn't sent."), coreString("Couldn't send your vote."))
        case .endPoll:
            (coreString("Can't reach the server. The poll wasn't ended."), coreString("Couldn't end this poll."))
        case .sendLocation:
            (coreString("Can't reach the server. The location wasn't sent."), coreString("The location couldn't be sent."))
        case .sendSticker:
            (coreString("Can't reach the server. The sticker wasn't sent."), coreString("The sticker couldn't be sent."))
        case .sendGIF:
            (coreString("Can't reach the server. The GIF wasn't sent."), coreString("The GIF couldn't be sent."))
        case .sendInteractive:
            (coreString("Can't reach the server. It wasn't sent."), coreString("That couldn't be sent."))
        default:
            (coreString("Can't reach the server. Nothing was forwarded."), coreString("The message couldn't be forwarded."))
        }
    }

    static func stickerPack(_ error: HaloError, _ activity: Activity) -> String {
        switch error {
        case .invalidInput("EMPTY_PACK_NAME"):
            coreString("Enter a pack name.")
        case .invalidInput("NOT_AN_IMAGE"):
            coreString("One of the files isn't a picture.")
        case .invalidInput("IMAGE_TOO_LARGE"):
            coreString("One of the pictures is too large (5 MB at most after shrinking).")
        case .invalidInput("TOO_MANY_IMAGES"):
            coreString("A pack can hold at most \(ImagePackBuilder.maximumImages) stickers.")
        case .network(retryable: true):
            activity == .createPack ? coreString("Can't reach the server. Nothing was created; try again.") : message(for: error)
        case .forbidden:
            activity == .createPack ? coreString("The server doesn't allow creating sticker packs.")
                : coreString("You don't have permission to edit this pack.")
        default:
            switch activity {
            case .createPack: coreString("The pack couldn't be created.")
            case .renamePack: coreString("The pack couldn't be renamed.")
            case .addStickers: coreString("The stickers couldn't be added.")
            case .deleteSticker: coreString("The sticker couldn't be deleted.")
            default: coreString("The pack couldn't be deleted.")
            }
        }
    }
}
