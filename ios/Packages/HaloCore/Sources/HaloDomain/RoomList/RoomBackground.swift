import Foundation
import HaloFoundation

/// Adjustments the person applied to a custom chat background photo, stored on this device only.
public struct PhotoBackgroundAdjustments: Sendable, Equatable, Hashable {
    public static let blurRange: ClosedRange<Double> = 0...24
    public static let dimRange: ClosedRange<Double> = 0...0.65

    public var blur: Double
    public var dim: Double
    public var autoDimInDarkMode: Bool

    public static let `default` = PhotoBackgroundAdjustments()

    public init(blur: Double = 0, dim: Double = 0.12, autoDimInDarkMode: Bool = true) {
        self.blur = Self.clamp(blur, to: Self.blurRange, fallback: 0)
        self.dim = Self.clamp(dim, to: Self.dimRange, fallback: 0.12)
        self.autoDimInDarkMode = autoDimInDarkMode
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

extension PhotoBackgroundAdjustments: Codable {
    private enum CodingKeys: String, CodingKey { case blur, dim, autoDimInDarkMode }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let blur = try container.decodeIfPresent(Double.self, forKey: .blur) ?? Self.default.blur
        let dim = try container.decodeIfPresent(Double.self, forKey: .dim) ?? Self.default.dim
        let autoDimInDarkMode = try container.decodeIfPresent(Bool.self, forKey: .autoDimInDarkMode) ?? Self.default.autoDimInDarkMode
        self.init(blur: blur, dim: dim, autoDimInDarkMode: autoDimInDarkMode)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(blur, forKey: .blur)
        try container.encode(dim, forKey: .dim)
        try container.encode(autoDimInDarkMode, forKey: .autoDimInDarkMode)
    }
}

/// Visual prominence of a graphic chat wallpaper's artwork.
public enum GraphicBackgroundIntensity: String, CaseIterable, Sendable, Equatable, Hashable, Codable {
    case subtle
    case balanced
    case vivid
}

/// How tiled graphic wallpapers render in Dark Mode.
public enum GraphicBackgroundDarkStyle: String, CaseIterable, Sendable, Equatable, Hashable, Codable {
    /// Deep obsidian canvas with the rich gradient masked through the graphic lines.
    case oledInk
    /// Deep tinted gradient canvas with luminous linework.
    case tintedCanvas
}

/// Per-wallpaper styling for a graphic background, stored on this device only.
public struct GraphicBackgroundStyle: Sendable, Equatable, Hashable {
    /// Optional palette override raw name; `nil` uses the graphic's default palette.
    public var palette: String?
    public var intensity: GraphicBackgroundIntensity
    public var darkStyle: GraphicBackgroundDarkStyle

    public static let `default` = GraphicBackgroundStyle()

    public init(
        palette: String? = nil,
        intensity: GraphicBackgroundIntensity = .balanced,
        darkStyle: GraphicBackgroundDarkStyle = .oledInk
    ) {
        self.palette = palette
        self.intensity = intensity
        self.darkStyle = darkStyle
    }
}

extension GraphicBackgroundStyle: Codable {
    private enum CodingKeys: String, CodingKey { case palette, intensity, darkStyle }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let palette = try container.decodeIfPresent(String.self, forKey: .palette)
        let rawIntensity = try container.decodeIfPresent(String.self, forKey: .intensity)
        let rawDarkStyle = try container.decodeIfPresent(String.self, forKey: .darkStyle)
        // Unknown enum strings from newer builds fall back cleanly instead of breaking the whole index.
        let intensity = rawIntensity.flatMap(GraphicBackgroundIntensity.init(rawValue:)) ?? Self.default.intensity
        let darkStyle = rawDarkStyle.flatMap(GraphicBackgroundDarkStyle.init(rawValue:)) ?? Self.default.darkStyle
        self.init(palette: palette, intensity: intensity, darkStyle: darkStyle)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(palette, forKey: .palette)
        if intensity != Self.default.intensity {
            try container.encode(intensity.rawValue, forKey: .intensity)
        }
        if darkStyle != Self.default.darkStyle {
            try container.encode(darkStyle.rawValue, forKey: .darkStyle)
        }
    }
}

/// What the person put behind one room's messages (or as their account-wide default). Theirs alone, like a wallpaper:
/// it stays on this device and is never sent to the room, so nobody else's chat changes.
public enum RoomBackground: Sendable, Equatable {
    /// Storage key for the account-wide default background. Matrix room IDs always begin with `!`, so this never collides.
    public static let defaultKey = "__default__"

    /// Explicitly plain for one room, overriding a non-nil account default.
    case plain
    /// A built-in soft scene, by its catalogue name. A name this build doesn't know (written by a newer one) draws nothing.
    case scene(String, showsPattern: Bool = true)
    /// A built-in graphic or scenic wallpaper, by its catalogue name. Unknown names draw nothing.
    case graphic(String, style: GraphicBackgroundStyle = .default)
    /// A picture the person chose, by the name `RoomBackgroundPort.addPhoto` gave it.
    case photo(String, adjustments: PhotoBackgroundAdjustments = .default)
}

extension RoomBackground: Codable {
    private enum CodingKeys: String, CodingKey { case plain, scene, showsPattern, graphic, style, photo, adjustments }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let photo = try container.decodeIfPresent(String.self, forKey: .photo) {
            let adjustments = try container.decodeIfPresent(PhotoBackgroundAdjustments.self, forKey: .adjustments) ?? .default
            self = .photo(photo, adjustments: adjustments)
        } else if let graphic = try container.decodeIfPresent(String.self, forKey: .graphic) {
            let style = try container.decodeIfPresent(GraphicBackgroundStyle.self, forKey: .style) ?? .default
            self = .graphic(graphic, style: style)
        } else if try container.decodeIfPresent(Bool.self, forKey: .plain) == true {
            self = .plain
        } else {
            let name = try container.decode(String.self, forKey: .scene)
            let showsPattern = try container.decodeIfPresent(Bool.self, forKey: .showsPattern) ?? true
            self = .scene(name, showsPattern: showsPattern)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .plain:
            try container.encode(true, forKey: .plain)
        case .scene(let name, let showsPattern):
            try container.encode(name, forKey: .scene)
            if !showsPattern { try container.encode(false, forKey: .showsPattern) }
        case .graphic(let name, let style):
            try container.encode(name, forKey: .graphic)
            if style != .default { try container.encode(style, forKey: .style) }
        case .photo(let name, let adjustments):
            try container.encode(name, forKey: .photo)
            if adjustments != .default { try container.encode(adjustments, forKey: .adjustments) }
        }
    }
}

/// Keeps one account's room backgrounds.
public protocol RoomBackgroundPort: Sendable {
    /// Every room's choice (and the optional account default under `RoomBackground.defaultKey`);
    /// pictures no entry uses any more are dropped.
    func load() throws(HaloError) -> [String: RoomBackground]
    func save(_ backgrounds: [String: RoomBackground]) throws(HaloError)
    /// The rooms with message colours of their own, by the colour pair's stored name. Theirs alone, like the backgrounds.
    func loadMessageColors() throws(HaloError) -> [String: String]
    func saveMessageColors(_ colors: [String: String]) throws(HaloError)
    /// Shrinks the picture, strips its metadata (a photo can hold where it was taken) and keeps it; returns its name.
    func addPhoto(_ data: Data) async throws(HaloError) -> String
    func removePhoto(_ name: String)
    func photoURL(_ name: String) -> URL
}
