import PhotosUI
import SwiftUI

/// Shared polished chat background picker used by both `Chat info → Background` (per-room override)
/// and `Settings → Appearance & Effects → Chat background` (account-wide default).
public struct ChatBackgroundPickerView: View {
    public enum Scope: Equatable, Sendable {
        case room(hasDefault: Bool, defaultBackdrop: RoomBackdrop?)
        case global
    }

    public enum Selection: Equatable, Sendable {
        case useDefault
        case plain
        case scene(RoomBackdropScene, showsPattern: Bool)
        case graphic(RoomBackdropGraphic, style: RoomBackdropGraphicStyle)
        case photo(URL, style: RoomBackdrop.PhotoStyle)
    }

    private enum Filter: String, CaseIterable, Identifiable {
        case all, graphic, atmosphere, textured, illustrated, photo

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: String(localized: "All", bundle: .module)
            case .graphic: String(localized: "Graphic", bundle: .module)
            case .atmosphere: RoomBackdropScene.Category.atmosphere.title
            case .textured: RoomBackdropScene.Category.textured.title
            case .illustrated: RoomBackdropScene.Category.illustrated.title
            case .photo: String(localized: "Photo", bundle: .module)
            }
        }
    }

    private let scope: Scope
    private let selection: Selection
    private let effectiveBackdrop: RoomBackdrop?
    private let error: String?
    private let isAddingPhoto: Bool
    private let onSelectDefault: (() -> Void)?
    private let onSelectPlain: () -> Void
    private let onSelectScene: (RoomBackdropScene, Bool) -> Void
    private let onTogglePattern: (Bool) -> Void
    private let onSelectGraphic: (RoomBackdropGraphic, RoomBackdropGraphicStyle) -> Void
    private let onUpdateGraphicStyle: (RoomBackdropGraphicStyle) -> Void
    private let onPickPhoto: (Data?) async -> Void
    private let onUpdatePhotoStyle: (RoomBackdrop.PhotoStyle) -> Void
    private let onRemovePhoto: () -> Void
    private let onApplyBubbleTheme: ((HaloBubbleTheme) -> Void)?
    private let accessibilityID: String

    @State private var picked: PhotosPickerItem?
    @State private var filter: Filter = .all
    @State private var showsFullscreen = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.haloBubbleTheme) private var bubbleTheme
    @Environment(\.colorScheme) private var colorScheme

    public init(
        scope: Scope,
        selection: Selection,
        effectiveBackdrop: RoomBackdrop?,
        error: String? = nil,
        isAddingPhoto: Bool = false,
        onSelectDefault: (() -> Void)? = nil,
        onSelectPlain: @escaping () -> Void,
        onSelectScene: @escaping (RoomBackdropScene, Bool) -> Void,
        onTogglePattern: @escaping (Bool) -> Void,
        onSelectGraphic: @escaping (RoomBackdropGraphic, RoomBackdropGraphicStyle) -> Void = { _, _ in },
        onUpdateGraphicStyle: @escaping (RoomBackdropGraphicStyle) -> Void = { _ in },
        onPickPhoto: @escaping (Data?) async -> Void,
        onUpdatePhotoStyle: @escaping (RoomBackdrop.PhotoStyle) -> Void,
        onRemovePhoto: @escaping () -> Void,
        onApplyBubbleTheme: ((HaloBubbleTheme) -> Void)? = nil,
        accessibilityID: String = "roomBackgroundPicker"
    ) {
        self.scope = scope
        self.selection = selection
        self.effectiveBackdrop = effectiveBackdrop
        self.error = error
        self.isAddingPhoto = isAddingPhoto
        self.onSelectDefault = onSelectDefault
        self.onSelectPlain = onSelectPlain
        self.onSelectScene = onSelectScene
        self.onTogglePattern = onTogglePattern
        self.onSelectGraphic = onSelectGraphic
        self.onUpdateGraphicStyle = onUpdateGraphicStyle
        self.onPickPhoto = onPickPhoto
        self.onUpdatePhotoStyle = onUpdatePhotoStyle
        self.onRemovePhoto = onRemovePhoto
        self.onApplyBubbleTheme = onApplyBubbleTheme
        self.accessibilityID = accessibilityID
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), spacing: HaloSpacing.m)]
    }

    private var activeScene: RoomBackdropScene? {
        if case .scene(let scene, _) = effectiveBackdrop { return scene }
        return nil
    }

    private var activeGraphicStyle: RoomBackdropGraphicStyle {
        if case .graphic(_, let style) = effectiveBackdrop { return style }
        return .default
    }

    private var activeSuggestedBubbleTheme: HaloBubbleTheme? {
        switch effectiveBackdrop {
        case .scene(let scene, _): scene.suggestedBubbleTheme
        case .graphic(let graphic, _): graphic.suggestedBubbleTheme
        case .photo, nil: nil
        }
    }

    private var activeShowsPattern: Bool {
        if case .scene(_, let showsPattern) = effectiveBackdrop { return showsPattern }
        return true
    }

    private var patternBinding: Binding<Bool>? {
        guard activeScene != nil else { return nil }
        return Binding(
            get: { activeShowsPattern },
            set: { onTogglePattern($0) }
        )
    }

    private var scopeLabel: String {
        switch scope {
        case .global:
            String(localized: "All chats default", bundle: .module)
        case .room:
            if case .useDefault = selection {
                String(localized: "Following default", bundle: .module)
            } else {
                String(localized: "This chat only", bundle: .module)
            }
        }
    }

    private var filteredGraphics: [RoomBackdropGraphic] {
        switch filter {
        case .all, .graphic: RoomBackdropGraphic.allCases
        case .atmosphere, .textured, .illustrated, .photo: []
        }
    }

    private var filteredScenes: [RoomBackdropScene] {
        switch filter {
        case .all: RoomBackdropScene.allCases
        case .atmosphere: RoomBackdropScene.allCases.filter { $0.category == .atmosphere }
        case .textured: RoomBackdropScene.allCases.filter { $0.category == .textured }
        case .illustrated: RoomBackdropScene.allCases.filter { $0.category == .illustrated }
        case .graphic, .photo: []
        }
    }

    private var isPlainSelected: Bool {
        switch (scope, selection) {
        case (_, .plain): true
        case (.global, .useDefault): true
        case (.room(let hasDefault, _), .useDefault): !hasDefault
        default: false
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                previewHeader
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.top, HaloSpacing.s)
                    .padding(.bottom, HaloSpacing.m)
                Divider()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.m) {
                    if typeSize.isAccessibilitySize {
                        previewHeader
                    }

                    if let error {
                        Text(error)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                            .accessibilityIdentifier("background-error")
                    }

                    filterBar

                    if case .graphic(let graphic, let style) = selection {
                        graphicTuningCard(graphic: graphic, style: style)
                    } else if case .photo(let url, let style) = selection {
                        photoTuningCard(url: url, style: style)
                    }

                    gallerySections
                        .disabled(isAddingPhoto)

                    Text(footnoteText)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .padding(.top, HaloSpacing.xs)
                }
                .padding(HaloSpacing.l)
            }
        }
        .background(HaloColor.bgSecondary)
        .accessibilityIdentifier(accessibilityID)
        .haloFeedback(.reaction, trigger: effectiveBackdrop)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task { await handlePickedPhoto(item) }
        }
        #if canImport(UIKit)
        .fullScreenCover(isPresented: $showsFullscreen) {
            FullscreenBackdropPreview(backdrop: effectiveBackdrop) {
                showsFullscreen = false
            }
        }
        #else
        .sheet(isPresented: $showsFullscreen) {
            FullscreenBackdropPreview(backdrop: effectiveBackdrop) {
                showsFullscreen = false
            }
        }
        #endif
    }

    @ViewBuilder
    private var gallerySections: some View {
        let doodleGraphics = filteredGraphics.filter { $0.family == .doodle }
        let scenicGraphics = filteredGraphics.filter { $0.family == .scenic }

        switch filter {
        case .all:
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    if case .room(true, let defaultBackdrop) = scope, let onSelectDefault {
                        defaultTile(defaultBackdrop: defaultBackdrop, action: onSelectDefault)
                    }
                    photoTile
                    plainTile
                }
                if !doodleGraphics.isEmpty {
                    gallerySection(String(localized: "Signature doodles", bundle: .module)) {
                        graphicTiles(doodleGraphics)
                    }
                }
                if !scenicGraphics.isEmpty {
                    gallerySection(String(localized: "Scenic & editorial", bundle: .module)) {
                        graphicTiles(scenicGraphics)
                    }
                }
                if !filteredScenes.isEmpty {
                    gallerySection(String(localized: "Atmosphere & texture", bundle: .module)) {
                        sceneTiles(filteredScenes)
                    }
                }
            }
        case .graphic:
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                if !doodleGraphics.isEmpty {
                    gallerySection(String(localized: "Signature doodles", bundle: .module)) {
                        graphicTiles(doodleGraphics)
                    }
                }
                if !scenicGraphics.isEmpty {
                    gallerySection(String(localized: "Scenic & editorial", bundle: .module)) {
                        graphicTiles(scenicGraphics)
                    }
                }
            }
        case .photo:
            LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                photoTile
            }
        case .atmosphere, .textured, .illustrated:
            LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                sceneTiles(filteredScenes)
            }
        }
    }

    private func gallerySection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text(title)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .padding(.horizontal, HaloSpacing.xxs)
            LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                content()
            }
        }
    }

    private func graphicTiles(_ graphics: [RoomBackdropGraphic]) -> some View {
        ForEach(graphics) { graphic in
            let isSelected: Bool = if case .graphic(let current, _) = selection { current == graphic } else { false }
            let tileStyle: RoomBackdropGraphicStyle = isSelected
                ? activeGraphicStyle
                : RoomBackdropGraphicStyle(palette: nil, intensity: activeGraphicStyle.intensity, darkStyle: activeGraphicStyle.darkStyle)
            tile(graphic.title, id: "graphic-\(graphic.rawValue)", selected: isSelected) {
                RoomBackdropView(.graphic(graphic, style: tileStyle), tileScale: 0.58)
            } action: {
                onSelectGraphic(graphic, tileStyle)
            }
        }
    }

    private func sceneTiles(_ scenes: [RoomBackdropScene]) -> some View {
        ForEach(scenes) { scene in
            let selected: Bool = if case .scene(let current, _) = selection { current == scene } else { false }
            tile(scene.title, id: scene.rawValue, selected: selected) {
                let showPattern: Bool = if case .scene(scene, let flag) = selection { flag } else { activeShowsPattern }
                RoomBackdropView(.scene(scene, showsPattern: showPattern))
            } action: {
                onSelectScene(scene, activeShowsPattern)
            }
        }
    }

    private var previewHeader: some View {
        VStack(spacing: HaloSpacing.xs) {
            ChatLookPreview(
                backdrop: effectiveBackdrop,
                scopeLabel: scopeLabel,
                showsRichSample: true,
                showsPattern: patternBinding,
                onExpand: { showsFullscreen = true }
            )
            if let suggested = activeSuggestedBubbleTheme, let onApplyBubbleTheme {
                HStack(spacing: HaloSpacing.xs) {
                    Text("Pairs well with \(suggested.title) bubbles", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                    Spacer(minLength: HaloSpacing.xs)
                    if bubbleTheme == suggested {
                        Text("Active", bundle: .module)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.success)
                    } else {
                        Button {
                            onApplyBubbleTheme(suggested)
                        } label: {
                            Text("Try pair", bundle: .module)
                                .font(HaloTypography.captionEmphasis)
                                .foregroundStyle(HaloColor.accent)
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("bg-try-pair")
                    }
                }
                .padding(.horizontal, HaloSpacing.xs)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: HaloSpacing.xs) {
                ForEach(Filter.allCases) { item in
                    let isActive = filter == item
                    Button {
                        filter = item
                    } label: {
                        Text(item.title)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(isActive ? HaloColor.onAccent : HaloColor.textSecondary)
                            .padding(.horizontal, HaloSpacing.m)
                            .padding(.vertical, HaloSpacing.s)
                            .background(isActive ? HaloColor.accent : HaloColor.bgElevated, in: .capsule)
                            .overlay {
                                if !isActive {
                                    Capsule().strokeBorder(HaloColor.textSecondary.opacity(0.2), lineWidth: 0.5)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                    .accessibilityIdentifier("bg-filter-\(item.rawValue)")
                }
            }
            .padding(.vertical, HaloSpacing.xxs)
        }
    }

    private func graphicTuningCard(graphic: RoomBackdropGraphic, style: RoomBackdropGraphicStyle) -> some View {
        let intensityBinding = Binding<RoomBackdropGraphicStyle.Intensity>(
            get: { style.intensity },
            set: { next in
                var updated = style
                updated.intensity = next
                onUpdateGraphicStyle(updated)
            }
        )
        let darkStyleBinding = Binding<RoomBackdropGraphicStyle.DarkStyle>(
            get: { style.darkStyle },
            set: { next in
                var updated = style
                updated.darkStyle = next
                onUpdateGraphicStyle(updated)
            }
        )
        let activePalette = style.palette ?? graphic.defaultPalette
        let dark = colorScheme == .dark

        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            HStack(spacing: HaloSpacing.s) {
                Text("Graphic style", bundle: .module)
                    .font(HaloTypography.subheadline.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
                Spacer(minLength: HaloSpacing.xs)
                if style != .default {
                    Button {
                        onUpdateGraphicStyle(.default)
                    } label: {
                        Text("Reset", bundle: .module)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.accent)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("bg-graphic-reset")
                }
            }

            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Intensity", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                Picker(String(localized: "Intensity", bundle: .module), selection: intensityBinding) {
                    ForEach(RoomBackdropGraphicStyle.Intensity.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("bg-graphic-intensity")
            }

            if graphic.supportsCustomPalette {
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    Text("Color palette", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: HaloSpacing.s) {
                            ForEach(RoomBackdropPalette.allCases) { palette in
                                let selected = activePalette == palette
                                let colors = palette.swatchColors(dark: dark, darkStyle: style.darkStyle)
                                Button {
                                    var updated = style
                                    updated.palette = palette == graphic.defaultPalette ? nil : palette
                                    onUpdateGraphicStyle(updated)
                                } label: {
                                    VStack(spacing: HaloSpacing.xxs) {
                                        Capsule()
                                            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 60, height: 32)
                                            .overlay {
                                                Capsule()
                                                    .strokeBorder(
                                                        selected ? HaloColor.accent : HaloColor.textSecondary.opacity(0.22),
                                                        lineWidth: selected ? 2.5 : 0.75
                                                    )
                                            }
                                            .overlay {
                                                Capsule()
                                                    .inset(by: 1)
                                                    .strokeBorder(
                                                    LinearGradient(
                                                        colors: [HaloColor.mediaOverlayForeground.opacity(0.42), .clear],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    ),
                                                    lineWidth: 0.75
                                                )
                                            }
                                            .overlay {
                                                if selected {
                                                    Image(systemName: "checkmark")
                                                        .font(HaloTypography.captionEmphasis)
                                                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                                                        .shadow(color: HaloColor.mediaBackdrop.opacity(0.45), radius: 1.5, y: 0.5)
                                                }
                                            }
                                        Text(palette.title)
                                            .font(HaloTypography.caption)
                                            .foregroundStyle(selected ? HaloColor.textPrimary : HaloColor.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 68)
                                }
                                .buttonStyle(.haloPress)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("bg-palette-\(palette.rawValue)")
                            }
                        }
                        .padding(.vertical, HaloSpacing.xxs)
                    }
                }

                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    Text("Dark Mode style", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    Picker(String(localized: "Dark Mode style", bundle: .module), selection: darkStyleBinding) {
                        ForEach(RoomBackdropGraphicStyle.DarkStyle.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("bg-graphic-dark-style")
                }
            }
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgElevated, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.18), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func photoTuningCard(url: URL, style: RoomBackdrop.PhotoStyle) -> some View {
        let blurBinding = Binding<Double>(
            get: { style.blur },
            set: { next in
                var updated = style
                updated.blur = next
                onUpdatePhotoStyle(updated)
            }
        )
        let dimBinding = Binding<Double>(
            get: { style.dim },
            set: { next in
                var updated = style
                updated.dim = next
                onUpdatePhotoStyle(updated)
            }
        )
        let autoDimBinding = Binding<Bool>(
            get: { style.autoDimInDarkMode },
            set: { next in
                var updated = style
                updated.autoDimInDarkMode = next
                onUpdatePhotoStyle(updated)
            }
        )

        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            HStack(spacing: HaloSpacing.s) {
                Text("Photo tuning", bundle: .module)
                    .font(HaloTypography.subheadline.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
                Spacer(minLength: HaloSpacing.xs)
                PhotosPicker(selection: $picked, matching: .images) {
                    Text("Change", bundle: .module)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.accent)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.haloPressRow)
                .accessibilityIdentifier("bg-change-photo")

                Button(role: .destructive, action: onRemovePhoto) {
                    Text("Remove", bundle: .module)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.danger)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.haloPressRow)
                .accessibilityIdentifier("bg-remove-photo")
            }

            VStack(spacing: HaloSpacing.xs) {
                HStack {
                    Text("Blur", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    Spacer()
                    Text("\(Int(style.blur.rounded())) pt", bundle: .module)
                        .font(HaloTypography.codeMeta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Slider(value: blurBinding, in: RoomBackdrop.PhotoStyle.blurRange, step: 1)
                    .accessibilityLabel(String(localized: "Blur", bundle: .module))
                    .accessibilityIdentifier("bg-photo-blur")
            }

            VStack(spacing: HaloSpacing.xs) {
                HStack {
                    Text("Dim veil", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    Spacer()
                    Text("\(Int((style.dim * 100).rounded()))%", bundle: .module)
                        .font(HaloTypography.codeMeta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Slider(value: dimBinding, in: RoomBackdrop.PhotoStyle.dimRange, step: 0.02)
                    .accessibilityLabel(String(localized: "Dim veil", bundle: .module))
                    .accessibilityIdentifier("bg-photo-dim")
            }

            Toggle(isOn: autoDimBinding) {
                Text("Auto-dim in Dark Mode", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textPrimary)
            }
            .accessibilityIdentifier("bg-photo-autodim")
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgElevated, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.18), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .id(url)
    }

    private func defaultTile(defaultBackdrop: RoomBackdrop?, action: @escaping () -> Void) -> some View {
        let isSelected = selection == .useDefault
        return Button(action: action) {
            LookTile(title: String(localized: "Use default", bundle: .module), isSelected: isSelected) {
                ZStack {
                    if let defaultBackdrop {
                        RoomBackdropView(defaultBackdrop, maxPixel: ImagePipeline.Size.gridCell, tileScale: 0.58)
                    } else {
                        HaloColor.bgPrimary
                    }
                    Text("Default", bundle: .module)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, HaloSpacing.xxs)
                        .background(HaloColor.bgPrimary.opacity(0.76), in: .capsule)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("background-default")
    }

    private var plainTile: some View {
        tile(String(localized: "None", bundle: .module), id: "none", selected: isPlainSelected) {
            HaloColor.bgPrimary.overlay {
                Text("Plain", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        } action: {
            onSelectPlain()
        }
    }

    private var photoTile: some View {
        let photoInfo: PhotoTileLabel.Info? = if case .photo(let url, let style) = selection { .init(url: url, style: style) } else { nil }
        return PhotosPicker(selection: $picked, matching: .images) {
            PhotoTileLabel(photoInfo: photoInfo, isAddingPhoto: isAddingPhoto)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(photoInfo != nil ? .isSelected : [])
        .accessibilityIdentifier("background-photo")
    }

    private func tile(
        _ title: String, id: String, selected: Bool, @ViewBuilder picture: () -> some View, action: @escaping () -> Void
    ) -> some View {
        let picture = picture()
        return Button(action: action) { LookTile(title: title, isSelected: selected) { picture } }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("background-\(id)")
    }

    private var footnoteText: String {
        switch scope {
        case .global:
            String(localized: "Sets the default background for every chat on this device. You can still override individual chats.", bundle: .module)
        case .room:
            String(localized: "Only you see this background, on this device. Choosing a photo strips its location data.", bundle: .module)
        }
    }

    private func handlePickedPhoto(_ item: PhotosPickerItem) async {
        let data = try? await item.loadTransferable(type: Data.self)  // best-effort: nil lets the caller show the photo-load error message
        await onPickPhoto(data)
    }
}

private struct PhotoTileLabel: View {
    struct Info: Sendable {
        let url: URL
        let style: RoomBackdrop.PhotoStyle
    }

    let photoInfo: Info?
    let isAddingPhoto: Bool

    var body: some View {
        LookTile(title: String(localized: "Your photo", bundle: .module), isSelected: photoInfo != nil) {
            if let photoInfo {
                RoomBackdropView(.photo(photoInfo.url, style: photoInfo.style), maxPixel: ImagePipeline.Size.gridCell)
            } else {
                HaloColor.bgElevated.overlay {
                    Image(systemName: "photo.badge.plus")
                        .font(HaloTypography.title)
                        .foregroundStyle(HaloColor.accent)
                }
            }
        }
        .overlay {
            if isAddingPhoto {
                ProgressView().accessibilityLabel(String(localized: "Adding photo", bundle: .module))
            }
        }
    }
}

private struct FullscreenBackdropPreview: View {
    let backdrop: RoomBackdrop?
    let onClose: () -> Void

    var body: some View {
        ZStack {
            if let backdrop {
                RoomBackdropView(backdrop).ignoresSafeArea()
            } else {
                HaloColor.bgPrimary.ignoresSafeArea()
            }

            VStack(spacing: HaloSpacing.m) {
                Spacer()
                Text("Today", bundle: .module)
                    .font(HaloTypography.caption)
                    .haloBackdropPill()

                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(verbatim: "Sam")
                        .font(HaloTypography.caption)
                        .haloBackdropCaption()
                        .padding(.leading, HaloSpacing.xs)
                    sampleBubble(String(localized: "Morning! Still on for coffee?", bundle: .module), isOwn: false)
                    Text(verbatim: "9:24")
                        .font(HaloTypography.caption)
                        .haloBackdropCaption()
                        .padding(.leading, HaloSpacing.xs)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: HaloSpacing.xxs) {
                    sampleBubble(String(localized: "Yes, heading over in ten.", bundle: .module), isOwn: true)
                    Text(verbatim: "9:26")
                        .font(HaloTypography.caption)
                        .haloBackdropCaption()
                        .padding(.trailing, HaloSpacing.xs)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)

                sampleBubble(String(localized: "Grabbed the window table too.", bundle: .module), isOwn: false)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()
            }
            .padding(HaloSpacing.l)
            .haloRoomBackdropEnvironment(backdrop)
        }
        .overlay(alignment: .topLeading) {
            Button(action: onClose) {
                Text("Done", bundle: .module)
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.vertical, HaloSpacing.s)
                    .haloGlass(.regular.interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
            .padding(HaloSpacing.l)
            .accessibilityIdentifier("bg-fullscreen-done")
        }
    }

    private func sampleBubble(_ text: String, isOwn: Bool) -> some View {
        Text(text)
            .font(HaloTypography.body)
            .foregroundStyle(HaloColor.textPrimary)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s)
            .background(HaloBubbleFill(isOwn: isOwn), in: .rect(cornerRadius: HaloRadius.bubble, style: .continuous))
            .haloBackdropBase(cornerRadius: HaloRadius.bubble)
    }
}
