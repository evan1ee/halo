import Foundation
import HaloFoundation

/// A user's public profile.
public struct UserProfile: Sendable, Equatable {
    public let userID: UserID
    public let displayName: String?

    public init(userID: UserID, displayName: String?) {
        self.userID = userID
        self.displayName = displayName
    }
}

/// Profiles and ignored users. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol ProfilePort: Sendable {
    /// The signed-in user's display name; empty when none is set.
    func ownDisplayName() async throws(HaloError) -> String

    func setOwnDisplayName(_ name: String) async throws(HaloError)

    /// The signed-in user's avatar; `nil` when none is set.
    func ownAvatar() async throws(HaloError) -> MediaRef?

    /// Uploads `data` (already shrunk, `mimeType` such as image/jpeg) and sets it as the user's avatar.
    func setOwnAvatar(mimeType: String, data: Data) async throws(HaloError)

    func removeOwnAvatar() async throws(HaloError)

    /// Whether the homeserver stores the status field the status lives in; the UI offers no status when it doesn't.
    func isEmojiStatusSupported() async -> Bool

    /// The signed-in user's status as the server has it, ended or not; `nil` when none is set.
    func ownEmojiStatus() async throws(HaloError) -> EmojiStatus?

    /// Replaces the whole status with this status; `nil` removes the status.
    func setOwnEmojiStatus(_ status: EmojiStatus?) async throws(HaloError)

    /// Another user's status, ended or not; `nil` when they have none.
    func emojiStatus(of user: UserID) async throws(HaloError) -> EmojiStatus?

    /// Another user's profile from the homeserver. Throws `.notFound` for an unknown user.
    func profile(of user: UserID) async throws(HaloError) -> UserProfile

    func ignoredUsers() async throws(HaloError) -> [UserID]

    /// Ignores `user`: their messages disappear after the next sync.
    func ignore(_ user: UserID) async throws(HaloError)

    func unignore(_ user: UserID) async throws(HaloError)
}
