import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import PhotosUI
import SwiftUI

public extension RoomBackgroundStore {
    /// What to draw behind `room`; `nil` for the plain background, also for a scene this build doesn't have.
    func backdrop(for room: RoomID) -> RoomBackdrop? {
        switch background(for: room) {
        case .scene(let name): RoomBackdropScene(rawValue: name).map(RoomBackdrop.scene)
        case .photo(let name): photoURL(name).map(RoomBackdrop.photo)
        case nil: nil
        }
    }
}

/// Room info → Background: a preview, the built-in scenes and the person's own photo. A tap applies at once.
struct RoomBackgroundPicker: View {
    let store: RoomBackgroundStore
    let room: RoomID
    @State private var picked: PhotosPickerItem?
    @State private var isAddingPhoto = false
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    static func name(of background: RoomBackground?) -> String {
        switch background {
        case .scene(let name): RoomBackdropScene(rawValue: name)?.title ?? String(localized: "None", bundle: .module)
        case .photo: String(localized: "Photo", bundle: .module)
        case nil: String(localized: "None", bundle: .module)
        }
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), spacing: HaloSpacing.m)]
    }

    var body: some View {
        let current = store.backdrop(for: room)
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                ChatLookPreview(backdrop: current)
                if let error {
                    Text(error).font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                        .accessibilityIdentifier("background-error")
                }
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    photoTile(current)
                    tile(String(localized: "None", bundle: .module), id: "none", selected: current == nil) {
                        HaloColor.bgPrimary
                    } action: {
                        apply { () throws(HaloError) in try store.clear(room) }
                    }
                    ForEach(RoomBackdropScene.allCases) { scene in
                        tile(scene.title, id: scene.rawValue, selected: current == .scene(scene)) {
                            RoomBackdropView(.scene(scene))
                        } action: {
                            apply { () throws(HaloError) in try store.setScene(scene.rawValue, for: room) }
                        }
                    }
                }
                .disabled(isAddingPhoto)
                Text("Only you see this background, on this device.", bundle: .module)
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgSecondary)
        .navigationTitle(String(localized: "Background", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("roomBackgroundPicker")
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task { await addPhoto(item) }
        }
    }

    private func photoTile(_ current: RoomBackdrop?) -> some View {
        let url: URL? = if case .photo(let url) = current { url } else { nil }
        return PhotosPicker(selection: $picked, matching: .images) {
            LookTile(title: String(localized: "Your photo", bundle: .module), isSelected: url != nil) {
                if let url {
                    RoomBackdropView(.photo(url), maxPixel: ImagePipeline.Size.gridCell)
                } else {
                    HaloColor.bgElevated.overlay {
                        Image(systemName: "photo.badge.plus").font(HaloTypography.title).foregroundStyle(HaloColor.accent)
                    }
                }
            }
            .overlay {
                if isAddingPhoto {
                    ProgressView().accessibilityLabel(String(localized: "Adding photo", bundle: .module))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(url != nil ? .isSelected : [])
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

    private func apply(_ change: () throws(HaloError) -> Void) {
        do throws(HaloError) {
            try change()
            error = nil
        } catch {
            self.error = HaloErrorCopy.message(for: error)
        }
    }

    private func addPhoto(_ item: PhotosPickerItem) async {
        isAddingPhoto = true
        defer { isAddingPhoto = false }
        guard let data = try? await item.loadTransferable(type: Data.self) else {  // best-effort: reported just below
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
