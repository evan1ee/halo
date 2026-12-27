import HaloFoundation

extension HaloErrorCopy {
    static func browsing(_ error: HaloError, _ activity: Activity) -> String {
        switch (activity, error) {
        case (.searchMessages, .storage(.unavailable)): coreString("Search isn't ready yet. Try again in a moment.")
        case (.searchMessages, _): coreString("Search couldn't complete.")
        case (.shareToHalo, .invalidInput("SHARE_TOO_LARGE")): coreString("That is too large to send. The limit is 50 MB.")
        case (.shareToHalo, .invalidInput("SHARE_EMPTY")): coreString("Halo can share text, links, photos and files.")
        case (.shareToHalo, _), (_, .network): message(for: error)
        case (.startChat, .forbidden): coreString("You can't do that on this server.")
        case (.viewProfile, .notFound): coreString("This profile couldn't be found.")
        case (.changeRoomPhoto, .forbidden): coreString("You don't have permission to change this room's photo.")
        case (.changeRoomPhoto, .invalidInput): coreString("That photo couldn't be used. Try another one.")
        case (.changeRoom, .forbidden): message(for: error)
        case (.loadMedia, .forbidden): coreString("You don't have permission to view media in these rooms.")
        case (.loadMedia, .notFound): coreString("That media couldn't be found.")
        case (.browsePublicRooms, .invalidInput("SERVER_NAME")): coreString("Enter a valid server name, like matrix.org.")
        case (.browsePublicRooms, .forbidden): coreString("That server doesn't allow browsing its public rooms.")
        case (.browsePublicRooms, _): coreString("Couldn't load public rooms. Try again.")
        default: didNotWork
        }
    }

    /// Joining, leaving and the rest of a room's life cycle.
    static func roomState(_ error: HaloError, _ activity: Activity) -> String {
        let words = roomWords(activity)
        return switch error {
        case .notFound: coreString("That room wasn't found.")
        case .forbidden: words.refused
        case .network: words.offline
        case .unauthorized: message(for: error)
        default: words.failed
        }
    }

    private static func roomWords(_ activity: Activity) -> (refused: String, offline: String, failed: String) {
        switch activity {
        case .previewRoom:
            (coreString("You don't have permission to see this room. It may be invite-only, or you may be banned."),
             coreString("Couldn't load this room. Check your connection and try again."), coreString("Couldn't load this room. Try again."))
        case .joinRoom:
            (coreString("You don't have permission to join this room. It may be invite-only, or you may be banned."),
             coreString("Couldn't join this room. Check your connection and try again."), coreString("Couldn't join this room. Try again."))
        case .rejoinRoom:
            (coreString("You don't have permission to rejoin this room. It may be invite-only, or you may be banned."),
             coreString("Couldn't rejoin this room. Check your connection and try again."), coreString("Couldn't rejoin this room. Try again."))
        case .acceptInvitation:
            (coreString("You don't have permission to accept this invitation. It may have been withdrawn."),
             coreString("Couldn't accept this invitation. Check your connection and try again."),
             coreString("Couldn't accept this invitation. Try again."))
        case .declineInvitation:
            (coreString("You don't have permission to decline this invitation."),
             coreString("Couldn't decline this invitation. Check your connection and try again."),
             coreString("Couldn't decline this invitation. Try again."))
        case .requestToJoin:
            (coreString("You don't have permission to ask to join this room."),
             coreString("Couldn't send a join request. Check your connection and try again."),
             coreString("Couldn't send a join request. Try again."))
        case .cancelJoinRequest:
            (coreString("You don't have permission to cancel your request."),
             coreString("Couldn't cancel your request. Check your connection and try again."),
             coreString("Couldn't cancel your request. Try again."))
        case .leaveRoom:
            (coreString("You don't have permission to leave this room."),
             coreString("Couldn't leave this room. Check your connection and try again."), coreString("Couldn't leave this room. Try again."))
        case .loadSpace:
            (coreString("You don't have permission to view this space."),
             coreString("Couldn't load this space. Check your connection and try again."), coreString("Couldn't load this space. Try again."))
        case .manageSpace:
            (coreString("You don't have permission to change this space."),
             coreString("Couldn't update this space. Check your connection and try again."), coreString("Couldn't update this space. Try again."))
        default:
            (coreString("You don't have permission to forget this room."),
             coreString("Couldn't forget this room. Check your connection and try again."), coreString("Couldn't forget this room. Try again."))
        }
    }

    /// A Matrix link the person agreed to open.
    static func link(_ error: HaloError, joining: Bool) -> String {
        switch error {
        case .notFound: joining ? coreString("That room wasn't found.") : coreString("That person wasn't found.")
        case .forbidden: joining ? coreString("You can't join that room. The room may be invite-only.") : coreString("You can't start that chat.")
        case .network:
            joining ? coreString("Can't reach the server, so Halo couldn't join that room. Try again.")
                : coreString("Can't reach the server, so Halo couldn't start that chat. Try again.")
        case .unauthorized: message(for: error)
        default: joining ? coreString("Halo couldn't join that room.") : coreString("Halo couldn't start that chat.")
        }
    }

    /// Removing, banning and unbanning a member.
    static func moderation(_ error: HaloError, _ activity: Activity) -> String {
        switch error {
        case .network:
            message(for: error)
        case .forbidden:
            switch activity {
            case .removeMember: coreString("You don't have permission to remove this person from the room.")
            case .banMember: coreString("You don't have permission to ban this person from the room.")
            default: coreString("You don't have permission to unban this person.")
            }
        case .notFound:
            activity == .unbanMember ? coreString("That person isn't banned from this room.")
                : coreString("That person isn't in this room any more.")
        default:
            switch activity {
            case .removeMember: coreString("Couldn't remove this person. Try again.")
            case .banMember: coreString("Couldn't ban this person. Try again.")
            default: coreString("Couldn't unban this person. Try again.")
            }
        }
    }

    /// Reporting a message or a room to the homeserver's admin.
    static func report(_ error: HaloError, _ activity: Activity) -> String {
        let room = activity == .reportRoom
        switch error {
        case .network:
            return message(for: error)
        case .unsupported:
            return coreString("Your homeserver doesn't accept reports.")
        case .forbidden, .notFound:
            return room ? coreString("Your homeserver didn't accept the report for this room.")
                : coreString("Your homeserver didn't accept the report for this message.")
        default:
            return room ? coreString("Couldn't send the report for this room. Try again.")
                : coreString("Couldn't send the report for this message. Try again.")
        }
    }
}
