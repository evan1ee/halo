import Foundation
import HaloFoundation

/// What the person put behind one room's messages. Theirs alone, like a wallpaper: it stays on this device and is never sent
/// to the room, so nobody else's chat changes.
public enum RoomBackground: Sendable, Equatable {
    /// A built-in scene, by its catalogue name. A name this build doesn't know (written by a newer one) draws nothing.
    case scene(String)
    /// A picture the person chose, by the name `RoomBackgroundPort.addPhoto` gave it.
    case photo(String)
}

extension RoomBackground: Codable {
    private enum CodingKeys: String, CodingKey { case scene, photo }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let photo = try container.decodeIfPresent(String.self, forKey: .photo) {
            self = .photo(photo)
        } else {
            self = .scene(try container.decode(String.self, forKey: .scene))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .scene(let name): try container.encode(name, forKey: .scene)
        case .photo(let name): try container.encode(name, forKey: .photo)
        }
    }
}

/// Keeps one account's room backgrounds.
public protocol RoomBackgroundPort: Sendable {
    /// Every room's choice; pictures no room uses any more are dropped.
    func load() throws(HaloError) -> [String: RoomBackground]
    func save(_ backgrounds: [String: RoomBackground]) throws(HaloError)
    /// Shrinks the picture, strips its metadata (a photo can hold where it was taken) and keeps it; returns its name.
    func addPhoto(_ data: Data) async throws(HaloError) -> String
    func removePhoto(_ name: String)
    func photoURL(_ name: String) -> URL
}
