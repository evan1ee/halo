import Foundation
import HaloFoundation

/// An image of a pack being created, already prepared (STICKERS FR-7, D52: at most 512 px on the long side).
public struct NewStickerImage: Sendable, Equatable {
    public let data: Data
    public let mimeType: String
    public let width: Int?
    public let height: Int?
    /// Valid per `ShortcodeRules`; unique within the pack.
    public let shortcode: String
    public let body: String?

    public init(data: Data, mimeType: String, width: Int?, height: Int?, shortcode: String, body: String? = nil) {
        self.data = data
        self.mimeType = mimeType
        self.width = width
        self.height = height
        self.shortcode = shortcode
        self.body = body
    }
}

/// Creates a personal pack: an unencrypted private room holding one `m.room.image_pack` event (D48), enabled in the user's
/// `m.image_pack.rooms`. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol StickerPackCreationPort: Sendable {
    /// Uploads the images and writes the pack. `progress(done, total)` is called after each upload. Throws
    /// `.invalidInput` for no images or an invalid/duplicate shortcode.
    func createPack(name: String, images: [NewStickerImage], progress: @escaping @Sendable (Int, Int) -> Void) async throws(HaloError) -> PackRef
}

/// Pure builders for the events a created pack consists of. Content is a JSON object as `[String: Any]`.
public enum ImagePackBuilder {
    public static let maximumImages = 120
    public static let stateKey = "pack"

    /// The room name of a personal pack ("accepted", STICKERS §11).
    public static func roomName(for packName: String) -> String { "Sticker pack: \(packName)" }  // l10n:exempt: room name stored on the server

    /// Checks names and images; the message is a stable code for the UI.
    public static func validate(name: String, shortcodes: [String]) throws(HaloError) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .invalidInput("EMPTY_PACK_NAME") }
        guard !shortcodes.isEmpty else { throw .invalidInput("NO_IMAGES") }
        guard shortcodes.count <= maximumImages else { throw .invalidInput("TOO_MANY_IMAGES") }
        guard shortcodes.allSatisfy(ShortcodeRules.isValid) else { throw .invalidInput("BAD_SHORTCODE") }
        guard Set(shortcodes).count == shortcodes.count else { throw .invalidInput("DUPLICATE_SHORTCODE") }
    }

    /// The `m.room.image_pack` content. `uploaded` pairs each image with the `mxc://` URI it was uploaded to.
    public static func content(name: String, uploaded: [(image: NewStickerImage, url: String)]) -> [String: Any] {
        var images: [String: Any] = [:]
        for (image, url) in uploaded {
            var entry: [String: Any] = ["url": url, "body": image.body ?? image.shortcode]
            var info: [String: Any] = ["mimetype": image.mimeType, "size": image.data.count]
            if let w = image.width { info["w"] = w }
            if let h = image.height { info["h"] = h }
            entry["info"] = info
            images[image.shortcode] = entry
        }
        return ["images": images, "pack": ["display_name": name.trimmingCharacters(in: .whitespacesAndNewlines), "usage": ["sticker"]]]
    }

    /// Returns `content` with `pack.display_name` updated to `name`, preserving all images, pack metadata and unknown keys.
    public static func renaming(to name: String, in content: [String: Any]) throws(HaloError) -> [String: Any] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .invalidInput("EMPTY_PACK_NAME") }
        var updated = content
        var pack = updated["pack"] as? [String: Any] ?? [:]
        pack["display_name"] = trimmed
        updated["pack"] = pack
        return updated
    }

    /// Returns `content` with `uploaded` merged into `images`, preserving existing stickers, pack metadata and unknown keys.
    public static func adding(uploaded: [(image: NewStickerImage, url: String)], to content: [String: Any]) throws(HaloError) -> [String: Any] {
        guard !uploaded.isEmpty else { throw .invalidInput("NO_IMAGES") }
        var updated = content
        var images = updated["images"] as? [String: Any] ?? [:]
        guard images.count + uploaded.count <= maximumImages else { throw .invalidInput("TOO_MANY_IMAGES") }
        var seen = Set(images.keys)
        for (image, url) in uploaded {
            guard ShortcodeRules.isValid(image.shortcode) else { throw .invalidInput("BAD_SHORTCODE") }
            guard seen.insert(image.shortcode).inserted else { throw .invalidInput("DUPLICATE_SHORTCODE") }
            var entry: [String: Any] = ["url": url, "body": image.body ?? image.shortcode]
            var info: [String: Any] = ["mimetype": image.mimeType, "size": image.data.count]
            if let w = image.width { info["w"] = w }
            if let h = image.height { info["h"] = h }
            entry["info"] = info
            images[image.shortcode] = entry
        }
        updated["images"] = images
        return updated
    }

    /// Returns `content` with `shortcode` removed from `images`, or `nil` when `shortcode` is not present.
    public static func removing(shortcode: String, from content: [String: Any]) -> [String: Any]? {
        var updated = content
        guard var images = updated["images"] as? [String: Any], images[shortcode] != nil else { return nil }
        images[shortcode] = nil
        updated["images"] = images
        return updated
    }
}

/// Edits the account data that lists packs. Unknown properties are preserved (the spec requires it).
public enum PackRegistry {
    /// `m.image_pack.rooms` with `ref` added: `{ rooms: { roomId: { stateKey: {} } } }`.
    public static func enabling(_ ref: PackRef, in content: [String: Any]?) -> [String: Any] {
        var content = content ?? [:]
        var rooms = content["rooms"] as? [String: Any] ?? [:]
        var packs = rooms[ref.room.rawValue] as? [String: Any] ?? [:]
        if packs[ref.stateKey] == nil { packs[ref.stateKey] = [String: Any]() }
        rooms[ref.room.rawValue] = packs
        content["rooms"] = rooms
        return content
    }

    /// `m.image_pack.rooms` without `ref`; `nil` (leave it alone) when it isn't listed. A room left with no packs is removed.
    public static func disabling(_ ref: PackRef, in content: [String: Any]?) -> [String: Any]? {
        guard var content, var rooms = content["rooms"] as? [String: Any], var packs = rooms[ref.room.rawValue] as? [String: Any],
              packs[ref.stateKey] != nil else { return nil }
        packs[ref.stateKey] = nil
        rooms[ref.room.rawValue] = packs.isEmpty ? nil : packs
        content["rooms"] = rooms
        return content
    }

    /// The packs listed in `m.image_pack.rooms` or the legacy `im.ponies.emote_rooms` (same shape):
    /// `{ rooms: { roomId: { stateKey: {} } } }`, in a stable order. Malformed entries are skipped.
    public static func listedPacks(in content: [String: Any]?) -> [PackRef] {
        guard let rooms = content?["rooms"] as? [String: Any] else { return [] }
        var refs: [PackRef] = []
        for roomKey in rooms.keys.sorted() {
            guard let room = try? RoomID(roomKey), let keys = (rooms[roomKey] as? [String: Any])?.keys else { continue }
            refs += keys.sorted().map { PackRef(room: room, stateKey: $0) }
        }
        return refs
    }

    /// The rooms listed in `one.mbm.halo.sticker_rooms`. Content from a newer version, or malformed entries, yield what can be read.
    public static func packRooms(in content: [String: Any]?) -> Set<RoomID> {
        guard let ids = content?["rooms"] as? [String] else { return [] }
        return Set(ids.compactMap { try? RoomID($0) })
    }

    /// `one.mbm.halo.sticker_rooms` with `room` added: `{ version: 1, rooms: [roomId] }`; used to hide pack rooms from the
    /// room list. Returns `nil` when the stored content is from a newer version (leave it alone).
    public static func recordingPackRoom(_ room: RoomID, in content: [String: Any]?) -> [String: Any]? {
        var content = content ?? ["version": 1]
        guard (content["version"] as? Int ?? 1) <= 1 else { return nil }
        var rooms = content["rooms"] as? [String] ?? []
        if !rooms.contains(room.rawValue) { rooms.append(room.rawValue) }
        content["rooms"] = rooms
        content["version"] = 1
        return content
    }

    /// `one.mbm.halo.sticker_rooms` with `room` removed; `nil` when `room` is not listed or the stored content is from a newer version.
    public static func removingPackRoom(_ room: RoomID, in content: [String: Any]?) -> [String: Any]? {
        guard var content, (content["version"] as? Int ?? 1) <= 1,
              var rooms = content["rooms"] as? [String],
              rooms.contains(room.rawValue) else { return nil }
        rooms.removeAll { $0 == room.rawValue }
        content["rooms"] = rooms
        content["version"] = 1
        return content
    }
}
