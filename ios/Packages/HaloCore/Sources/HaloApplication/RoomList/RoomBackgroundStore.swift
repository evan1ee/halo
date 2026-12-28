import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in account's room backgrounds (per-room overrides plus an optional global default),
/// and its per-room message colours, shared by the chat, its threads, Settings and the pickers so a choice shows at once.
@MainActor @Observable
public final class RoomBackgroundStore {
    private var port: (any RoomBackgroundPort)?
    private var backgrounds: [String: RoomBackground] = [:]
    private var colors: [String: String] = [:]
    /// Nothing may be saved over an index that couldn't be read: that would drop every other room's choice.
    @ObservationIgnored private var loaded = false
    /// Tells a picture that finished after its account signed out, or after a newer choice for the key, that it is stale.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var latest: [String: Int] = [:]

    public init() {}

    public func attach(_ port: any RoomBackgroundPort) {
        detach()
        self.port = port
        try? loadIfNeeded(port)  // best-effort: rooms show the plain background, and the next change reads again and reports it
    }

    /// The account signed out: its backgrounds leave the screen and nothing more is written for it.
    public func detach() {
        port = nil
        backgrounds = [:]
        colors = [:]
        loaded = false
        latest = [:]
    }

    // MARK: Queries

    /// The account-wide default background applied to rooms without an explicit override.
    public var defaultBackground: RoomBackground? {
        guard let stored = backgrounds[RoomBackground.defaultKey], stored != .plain else { return nil }
        return stored
    }

    /// The explicit per-room override (`nil` = following `defaultBackground`, `.plain` = explicitly plain).
    public func override(for room: RoomID) -> RoomBackground? {
        backgrounds[room.rawValue]
    }

    /// What should actually be drawn behind `room`.
    public func background(for room: RoomID) -> RoomBackground? {
        switch backgrounds[room.rawValue] {
        case .plain: nil
        case let choice?: choice
        case nil: defaultBackground
        }
    }

    public func photoURL(_ name: String) -> URL? { port?.photoURL(name) }

    // MARK: Message colours

    /// The stored name of `room`'s own message colours; `nil` while it follows the account-wide choice.
    public func messageColors(for room: RoomID) -> String? { colors[room.rawValue] }

    public func setMessageColors(_ name: String?, for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        var next = colors
        next[room.rawValue] = name
        try port.saveMessageColors(next)
        colors = next
    }

    // MARK: Per-room mutations

    public func setScene(_ name: String, showsPattern: Bool = true, for room: RoomID) throws(HaloError) {
        try set(.scene(name, showsPattern: showsPattern), forKey: room.rawValue)
    }

    /// Explicitly sets `room` to plain. If there is no global default, clears the override so the index stays clean.
    public func setPlain(for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        if defaultBackground != nil {
            try set(.plain, forKey: room.rawValue)
        } else {
            try clear(room)
        }
    }

    /// Removes the per-room override so `room` inherits `defaultBackground` (or plain if none is set).
    public func clear(_ room: RoomID) throws(HaloError) {
        guard let port else { return }
        try loadIfNeeded(port)
        begin(key: room.rawValue)
        guard backgrounds[room.rawValue] != nil else { return }
        try set(nil, forKey: room.rawValue)
    }

    public func setPhoto(_ data: Data, adjustments: PhotoBackgroundAdjustments = .default, for room: RoomID) async throws(HaloError) {
        try await setPhoto(data, adjustments: adjustments, forKey: room.rawValue)
    }

    public func updatePhotoAdjustments(_ adjustments: PhotoBackgroundAdjustments, for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .photo(let name, _) = backgrounds[room.rawValue] else { return }
        try set(.photo(name, adjustments: adjustments), forKey: room.rawValue)
    }

    public func setShowsPattern(_ showsPattern: Bool, for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .scene(let name, _) = background(for: room) else { return }
        try set(.scene(name, showsPattern: showsPattern), forKey: room.rawValue)
    }

    public func setGraphic(_ name: String, style: GraphicBackgroundStyle = .default, for room: RoomID) throws(HaloError) {
        try set(.graphic(name, style: style), forKey: room.rawValue)
    }

    public func updateGraphicStyle(_ style: GraphicBackgroundStyle, for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .graphic(let name, _) = background(for: room) else { return }
        try set(.graphic(name, style: style), forKey: room.rawValue)
    }

    // MARK: Global default mutations

    public func setDefaultScene(_ name: String, showsPattern: Bool = true) throws(HaloError) {
        try set(.scene(name, showsPattern: showsPattern), forKey: RoomBackground.defaultKey)
    }

    public func setDefaultPhoto(_ data: Data, adjustments: PhotoBackgroundAdjustments = .default) async throws(HaloError) {
        try await setPhoto(data, adjustments: adjustments, forKey: RoomBackground.defaultKey)
    }

    public func updateDefaultPhotoAdjustments(_ adjustments: PhotoBackgroundAdjustments) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .photo(let name, _) = backgrounds[RoomBackground.defaultKey] else { return }
        try set(.photo(name, adjustments: adjustments), forKey: RoomBackground.defaultKey)
    }

    public func setDefaultShowsPattern(_ showsPattern: Bool) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .scene(let name, _) = defaultBackground else { return }
        try set(.scene(name, showsPattern: showsPattern), forKey: RoomBackground.defaultKey)
    }

    public func setDefaultGraphic(_ name: String, style: GraphicBackgroundStyle = .default) throws(HaloError) {
        try set(.graphic(name, style: style), forKey: RoomBackground.defaultKey)
    }

    public func updateDefaultGraphicStyle(_ style: GraphicBackgroundStyle) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        guard case .graphic(let name, _) = defaultBackground else { return }
        try set(.graphic(name, style: style), forKey: RoomBackground.defaultKey)
    }

    public func clearDefault() throws(HaloError) {
        guard let port else { return }
        try loadIfNeeded(port)
        begin(key: RoomBackground.defaultKey)
        guard backgrounds[RoomBackground.defaultKey] != nil else { return }
        try set(nil, forKey: RoomBackground.defaultKey)
    }

    // MARK: Internals

    @discardableResult
    private func begin(key: String) -> Int {
        generation += 1
        latest[key] = generation
        return generation
    }

    private func loadIfNeeded(_ port: any RoomBackgroundPort) throws(HaloError) {
        guard !loaded else { return }
        let storedColors = try port.loadMessageColors()
        backgrounds = try port.load()
        colors = storedColors
        loaded = true
    }

    private func setPhoto(_ data: Data, adjustments: PhotoBackgroundAdjustments, forKey key: String) async throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        let request = begin(key: key)
        let name = try await port.addPhoto(data)
        guard latest[key] == request else { return port.removePhoto(name) }
        do {
            try set(.photo(name, adjustments: adjustments), forKey: key)
        } catch {
            port.removePhoto(name)
            throw error
        }
    }

    private func set(_ background: RoomBackground?, forKey key: String) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        begin(key: key)
        let previous = backgrounds[key]
        var next = backgrounds
        next[key] = background
        try port.save(next)
        backgrounds = next
        // Only delete an old photo when no room or default entry still references that filename
        // (updating blur/dim adjustments keeps the same filename).
        if case .photo(let old, _) = previous, !Self.referencesPhoto(old, in: next) {
            port.removePhoto(old)
        }
    }

    private static func referencesPhoto(_ name: String, in map: [String: RoomBackground]) -> Bool {
        map.values.contains {
            if case .photo(let other, _) = $0 { return other == name }
            return false
        }
    }
}
