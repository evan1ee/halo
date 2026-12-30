import Foundation

/// Small copies of people's photos that the app leaves for the notification extension, one account's. The extension only
/// reads them; it never downloads a photo.
public protocol NotificationAvatarPort: Sendable {
    /// How many photos are kept; storing more drops the ones unused for longest.
    var capacity: Int { get }
    /// Whether a copy is stored; asking counts as a use, so a photo still in use outlives an older one.
    func has(_ avatar: MediaRef) async -> Bool
    /// The photo shrunk to what a notification shows; `nil` when `data` isn't a picture.
    func prepare(_ data: Data) async -> Data?
    /// Stores what `prepare` returned, and says whether it did. Stores nothing while App Lock is on. It doesn't suspend, so
    /// a caller can check that the account is still signed in and write in one step.
    func save(_ prepared: Data, for avatar: MediaRef) -> Bool
    /// Drops what is beyond `capacity`.
    func trim() async
}
