import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

public extension RoomBackgroundStore {
    /// Converts a stored `RoomBackground` into its renderable `RoomBackdrop`; `nil` for `.plain` or unknown names.
    func backdrop(from stored: RoomBackground?) -> RoomBackdrop? {
        switch stored {
        case .scene(let name, let showsPattern):
            RoomBackdropScene(rawValue: name).map { .scene($0, showsPattern: showsPattern) }
        case .graphic(let name, let style):
            RoomBackdropGraphic(rawValue: name).map {
                .graphic($0, style: Self.backdropGraphicStyle(from: style))
            }
        case .photo(let name, let adjustments):
            photoURL(name).map {
                .photo($0, style: .init(blur: adjustments.blur, dim: adjustments.dim, autoDimInDarkMode: adjustments.autoDimInDarkMode))
            }
        case .plain, nil:
            nil
        }
    }

    static func backdropGraphicStyle(from style: GraphicBackgroundStyle) -> RoomBackdropGraphicStyle {
        let intensity: RoomBackdropGraphicStyle.Intensity = switch style.intensity {
        case .subtle: .subtle
        case .balanced: .balanced
        case .vivid: .vivid
        }
        let darkStyle: RoomBackdropGraphicStyle.DarkStyle = switch style.darkStyle {
        case .oledInk: .oledInk
        case .tintedCanvas: .tintedCanvas
        }
        return RoomBackdropGraphicStyle(
            palette: style.palette.flatMap(RoomBackdropPalette.init(rawValue:)),
            intensity: intensity,
            darkStyle: darkStyle
        )
    }

    static func storedGraphicStyle(from style: RoomBackdropGraphicStyle) -> GraphicBackgroundStyle {
        let intensity: GraphicBackgroundIntensity = switch style.intensity {
        case .subtle: .subtle
        case .balanced: .balanced
        case .vivid: .vivid
        }
        let darkStyle: GraphicBackgroundDarkStyle = switch style.darkStyle {
        case .oledInk: .oledInk
        case .tintedCanvas: .tintedCanvas
        }
        return GraphicBackgroundStyle(
            palette: style.palette?.rawValue,
            intensity: intensity,
            darkStyle: darkStyle
        )
    }

    /// What to draw behind `room`; `nil` for the plain background, also for a scene or graphic this build doesn't have.
    func backdrop(for room: RoomID) -> RoomBackdrop? {
        backdrop(from: background(for: room))
    }

    /// `room`'s own message colours; `nil` while it follows Settings, also for a pair this build doesn't have.
    func bubbleTheme(for room: RoomID) -> HaloBubbleTheme? {
        messageColors(for: room).flatMap(HaloBubbleTheme.init(rawValue:))
    }

    /// The account-wide default backdrop, or `nil` when plain or unknown.
    var defaultBackdrop: RoomBackdrop? {
        backdrop(from: defaultBackground)
    }
}

/// Room info → Background: sticky live preview, 10 graphic wallpapers with palette/intensity/OLED tuning,
/// 12 soft scenes, category filters, photo tuning, and inheritance from the global default. A tap applies at once.
struct RoomBackgroundPicker: View {
    let store: RoomBackgroundStore
    let room: RoomID
    @State private var isAddingPhoto = false
    @State private var error: String?
    @Environment(\.haloBubbleTheme) private var globalTheme

    static func name(of background: RoomBackground?) -> String {
        switch background {
        case .scene(let name, _): RoomBackdropScene(rawValue: name)?.title ?? String(localized: "None", bundle: .module)
        case .graphic(let name, _): RoomBackdropGraphic(rawValue: name)?.title ?? String(localized: "None", bundle: .module)
        case .photo: String(localized: "Photo", bundle: .module)
        case .plain, nil: String(localized: "None", bundle: .module)
        }
    }

    private var currentSelection: ChatBackgroundPickerView.Selection {
        switch store.override(for: room) {
        case nil:
            return .useDefault
        case .plain:
            return .plain
        case .scene(let name, let showsPattern):
            guard let scene = RoomBackdropScene(rawValue: name) else { return .plain }
            return .scene(scene, showsPattern: showsPattern)
        case .graphic(let name, let style):
            guard let graphic = RoomBackdropGraphic(rawValue: name) else { return .plain }
            return .graphic(graphic, style: RoomBackgroundStore.backdropGraphicStyle(from: style))
        case .photo(let name, let adjustments):
            guard let url = store.photoURL(name) else { return .plain }
            return .photo(url, style: .init(blur: adjustments.blur, dim: adjustments.dim, autoDimInDarkMode: adjustments.autoDimInDarkMode))
        }
    }

    var body: some View {
        let defaultBackdrop = store.defaultBackdrop
        ChatBackgroundPickerView(
            scope: .room(hasDefault: defaultBackdrop != nil, defaultBackdrop: defaultBackdrop),
            selection: currentSelection,
            effectiveBackdrop: store.backdrop(for: room),
            error: error,
            isAddingPhoto: isAddingPhoto,
            onSelectDefault: {
                apply { () throws(HaloError) in try store.clear(room) }
            },
            onSelectPlain: {
                apply { () throws(HaloError) in try store.setPlain(for: room) }
            },
            onSelectScene: { scene, showsPattern in
                apply { () throws(HaloError) in try store.setScene(scene.rawValue, showsPattern: showsPattern, for: room) }
            },
            onTogglePattern: { showsPattern in
                apply { () throws(HaloError) in try store.setShowsPattern(showsPattern, for: room) }
            },
            onSelectGraphic: { graphic, style in
                apply { () throws(HaloError) in
                    try store.setGraphic(graphic.rawValue, style: RoomBackgroundStore.storedGraphicStyle(from: style), for: room)
                }
            },
            onUpdateGraphicStyle: { style in
                apply { () throws(HaloError) in
                    try store.updateGraphicStyle(RoomBackgroundStore.storedGraphicStyle(from: style), for: room)
                }
            },
            onPickPhoto: { data in
                await addPhoto(data)
            },
            onUpdatePhotoStyle: { style in
                apply { () throws(HaloError) in
                    try store.updatePhotoAdjustments(
                        PhotoBackgroundAdjustments(blur: style.blur, dim: style.dim, autoDimInDarkMode: style.autoDimInDarkMode),
                        for: room
                    )
                }
            },
            onRemovePhoto: {
                apply { () throws(HaloError) in try store.setPlain(for: room) }
            },
            onApplyBubbleTheme: { theme in
                apply { () throws(HaloError) in try store.setMessageColors(theme.rawValue, for: room) }
            },
            accessibilityID: "roomBackgroundPicker"
        )
        .environment(\.haloBubbleTheme, store.bubbleTheme(for: room) ?? globalTheme)
        .navigationTitle(String(localized: "Background", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func apply(_ change: () throws(HaloError) -> Void) {
        do throws(HaloError) {
            try change()
            error = nil
        } catch {
            self.error = HaloErrorCopy.message(for: error)
        }
    }

    private func addPhoto(_ data: Data?) async {
        isAddingPhoto = true
        defer { isAddingPhoto = false }
        guard let data else {
            error = String(localized: "That photo couldn't be loaded. Try another one.", bundle: .module)
            return
        }
        do throws(HaloError) {
            try await store.setPhoto(data, for: room)
            error = nil
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .readPicture)
        }
    }
}
