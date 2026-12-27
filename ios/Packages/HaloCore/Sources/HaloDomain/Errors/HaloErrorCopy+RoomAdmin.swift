import HaloFoundation

extension HaloErrorCopy {
    /// Administering a chat: requests to join, roles, who can join, history and addresses.
    static func roomAdmin(_ error: HaloError, _ activity: Activity) -> String {
        switch (activity, error) {
        case (_, .network), (_, .unauthorized): message(for: error)
        // The server answers the same way when the request was withdrawn or somebody else answered it.
        case (.approveJoinRequest, .forbidden):
            coreString("The server didn't allow this. You may not be allowed to approve people, or this person is already in the chat or banned.")
        case (.declineJoinRequest, .forbidden), (.declineJoinRequest, .notFound):
            coreString("The server didn't allow this. You may not be allowed to decline people, or the request is already gone.")
        case (.approveJoinRequest, _): coreString("Couldn't approve this request. Try again.")
        case (.declineJoinRequest, _): coreString("Couldn't decline this request. Try again.")
        case (_, .invalidInput("CHANGED_MEANWHILE")): coreString("Someone else changed this meanwhile. Check it and try again.")
        case (.changeRole, .forbidden): coreString("You aren't allowed to change this person's role.")
        case (.changeRole, _): coreString("Couldn't change the role. Try again.")
        case (.changeRoomAccess, .forbidden): coreString("You aren't allowed to change this setting.")
        case (.changeRoomAccess, _): coreString("Couldn't change this setting. Try again.")
        case (.changeRoomAddress, .invalidInput("ADDRESS_TAKEN")): coreString("That address is taken. Choose another one.")
        case (.changeRoomAddress, .invalidInput("ADDRESS_OTHER_SERVER")): coreString("New addresses can only be made on your own server.")
        case (.changeRoomAddress, .invalidInput): coreString("That can't be an address. Leave out spaces, # and :, and keep it short.")
        case (.changeRoomAddress, .forbidden): coreString("Your server didn't allow this change to the addresses.")
        case (.changeRoomAddress, _): coreString("Couldn't load or change the addresses. Try again.")
        case (.enableEncryption, .forbidden): coreString("You aren't allowed to turn on encryption in this chat.")
        case (.enableEncryption, _): coreString("Couldn't turn on encryption. Try again.")
        case (.changeRoomDirectory, .forbidden): coreString("Your server didn't allow changing the directory listing.")
        case (.changeRoomDirectory, _): coreString("Couldn't update the directory listing. Try again.")
        case (.upgradeRoom, .unsupported("ROOM_VERSION")), (.upgradeRoom, .invalidInput("ROOM_VERSION")):
            coreString("Your server doesn't support that room version.")
        case (.upgradeRoom, .forbidden): coreString("You aren't allowed to upgrade this chat.")
        case (.upgradeRoom, _): coreString("Couldn't upgrade this chat. Try again.")
        case (.changePowerLevels, .forbidden): coreString("You aren't allowed to change those permissions.")
        case (.changePowerLevels, _): coreString("Couldn't load or save permissions. Try again.")
        case (.changeServerACL, .invalidInput("ACL_EMPTY_ALLOW")):
            coreString("At least one allowed server rule is required, or nobody can use this chat.")
        case (.changeServerACL, .invalidInput("ACL_LOCKS_OUT_OWN_SERVER")):
            coreString("These rules would block your own server from this chat.")
        case (.changeServerACL, .invalidInput("ACL_INVALID_PATTERN")):
            coreString("Server rules can't be empty or contain spaces.")
        case (.changeServerACL, .forbidden): coreString("You aren't allowed to change server access rules.")
        case (.changeServerACL, _): coreString("Couldn't load or save server access rules. Try again.")
        case (.changeOwnRoomProfile, .forbidden): coreString("You aren't allowed to change your profile in this chat.")
        case (.changeOwnRoomProfile, _): coreString("Couldn't update your profile in this chat. Try again.")
        default: didNotWork
        }
    }
}
