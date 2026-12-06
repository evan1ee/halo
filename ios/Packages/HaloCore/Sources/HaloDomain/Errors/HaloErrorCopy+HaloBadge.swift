import HaloFoundation

extension HaloErrorCopy {
    /// Halo Badge's own refusals (ADR-0033).
    public static func haloBadge(_ error: HaloError) -> String {
        switch error {
        case .forbidden:
            coreString("Only room admins can create, award or revoke badges.")
        case .invalidInput("BADGE_RECIPIENT_ALREADY_HOLDS"):
            coreString("Someone you picked already has this badge, or it's on its way to them.")
        case .invalidInput("BADGE_RECIPIENT_NOT_MEMBER"):
            coreString("Badges can only go to members of this room.")
        case .invalidInput("BADGE_RECIPIENT_ISSUER"):
            coreString("You can't award a badge to yourself.")
        case .invalidInput("BADGE_ARCHIVED"):
            coreString("This badge is archived and can't be awarded any more.")
        case .invalidInput("BADGE_NAME"):
            coreString("Give the badge a name.")
        case .invalidInput("BADGE_MESSAGE_LENGTH"), .invalidInput("BADGE_DESCRIPTION_LENGTH"), .invalidInput("BADGE_REASON_LENGTH"):
            coreString("That text is too long. Shorten it and try again.")
        case .notFound:
            coreString("This badge isn't in this room any more.")
        default:
            message(for: error)
        }
    }
}
