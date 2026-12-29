import Foundation

/// Small copies of people's photos that the app leaves for the notification extension, one account's. The extension only
/// reads them; it never downloads a photo.
public protocol NotificationAvatarPort: Sendable {
    /// Whether a copy is stored; asking counts as a use, so a photo still in use outlives an older one.
    func has(_ avatar: MediaRef) -> Bool
    /// The photo shrunk to what a notification shows; `nil` when `data` isn't a picture.
    func prepare(_ data: Data) async -> Data?
    /// Stores what `prepare` returned. Stores nothing while App Lock is on.
    func save(_ prepared: Data, for avatar: MediaRef)
}
