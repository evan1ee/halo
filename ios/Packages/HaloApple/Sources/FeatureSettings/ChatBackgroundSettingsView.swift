import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Settings → Appearance & Effects → Chat background: sets the account-wide default behind every chat
/// that hasn't chosen its own background.
struct ChatBackgroundSettingsView: View {
    let store: RoomBackgroundStore
    let preferences: PreferencesStore
    @State private var isAddingPhoto = false
    @State private var error: String?

    static func name(of background: RoomBackground?) -> String {
        switch background {
        case .scene(let name, _): RoomBackdropScene(rawValue: name)?.title ?? String(localized: "None", bundle: .module)
        case .graphic(let name, _): RoomBackdropGraphic(rawValue: name)?.title ?? String(localized: "None", bundle: .module)
        case .photo: String(localized: "Photo", bundle: .module)
        case .plain, nil: String(localized: "None", bundle: .module)
        }
    }

    private func backdropGraphicStyle(from style: GraphicBackgroundStyle) -> RoomBackdropGraphicStyle {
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

    private func storedGraphicStyle(from style: RoomBackdropGraphicStyle) -> GraphicBackgroundStyle {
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

    private func backdrop(from stored: RoomBackground?) -> RoomBackdrop? {
        switch stored {
        case .scene(let name, let showsPattern):
            RoomBackdropScene(rawValue: name).map { .scene($0, showsPattern: showsPattern) }
        case .graphic(let name, let style):
            RoomBackdropGraphic(rawValue: name).map { .graphic($0, style: backdropGraphicStyle(from: style)) }
        case .photo(let name, let adjustments):
            store.photoURL(name).map {
                .photo($0, style: .init(blur: adjustments.blur, dim: adjustments.dim, autoDimInDarkMode: adjustments.autoDimInDarkMode))
            }
        case .plain, nil:
            nil
        }
    }

    private var currentSelection: ChatBackgroundPickerView.Selection {
        switch store.defaultBackground {
        case .plain, nil:
            return .plain
        case .scene(let name, let showsPattern):
            guard let scene = RoomBackdropScene(rawValue: name) else { return .plain }
            return .scene(scene, showsPattern: showsPattern)
        case .graphic(let name, let style):
            guard let graphic = RoomBackdropGraphic(rawValue: name) else { return .plain }
            return .graphic(graphic, style: backdropGraphicStyle(from: style))
        case .photo(let name, let adjustments):
            guard let url = store.photoURL(name) else { return .plain }
            return .photo(url, style: .init(blur: adjustments.blur, dim: adjustments.dim, autoDimInDarkMode: adjustments.autoDimInDarkMode))
        }
    }

    var body: some View {
        ChatBackgroundPickerView(
            scope: .global,
            selection: currentSelection,
            effectiveBackdrop: backdrop(from: store.defaultBackground),
            error: error,
            isAddingPhoto: isAddingPhoto,
            onSelectPlain: {
                apply { () throws(HaloError) in try store.clearDefault() }
            },
            onSelectScene: { scene, showsPattern in
                apply { () throws(HaloError) in try store.setDefaultScene(scene.rawValue, showsPattern: showsPattern) }
            },
            onTogglePattern: { showsPattern in
                apply { () throws(HaloError) in try store.setDefaultShowsPattern(showsPattern) }
            },
            onSelectGraphic: { graphic, style in
                apply { () throws(HaloError) in
                    try store.setDefaultGraphic(graphic.rawValue, style: storedGraphicStyle(from: style))
                }
            },
            onUpdateGraphicStyle: { style in
                apply { () throws(HaloError) in
                    try store.updateDefaultGraphicStyle(storedGraphicStyle(from: style))
                }
            },
            onPickPhoto: { data in
                await addPhoto(data)
            },
            onUpdatePhotoStyle: { style in
                apply { () throws(HaloError) in
                    try store.updateDefaultPhotoAdjustments(
                        PhotoBackgroundAdjustments(blur: style.blur, dim: style.dim, autoDimInDarkMode: style.autoDimInDarkMode)
                    )
                }
            },
            onRemovePhoto: {
                apply { () throws(HaloError) in try store.clearDefault() }
            },
            onApplyBubbleTheme: { theme in
                preferences.bubbleTheme = theme.rawValue
            },
            accessibilityID: "chatBackgroundSettings"
        )
        .settingsSubpageChrome(title: String(localized: "Chat background", bundle: .module))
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
            try await store.setDefaultPhoto(data)
            error = nil
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .readPicture)
        }
    }
}
