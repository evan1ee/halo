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
        default: didNotWork
        }
    }
}
