import FeatureMedia
import FeatureStickers
import HaloFoundation
import SwiftUI

struct PendingStickerSave: Identifiable {
    let id = UUID()
    let data: Data
    let filename: String
}

/// Keeps the global media gallery view model alive for the lifetime of the pushed preset room screen.
struct GlobalMediaGalleryScreen: View {
    @State private var model: GlobalMediaGalleryViewModel
    @State private var stickerToSave: PendingStickerSave?
    private let root: AppRoot
    private let onJumpToMessage: @MainActor (RoomID, EventID) -> Void

    init(root: AppRoot, onJumpToMessage: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.root = root
        _model = State(initialValue: root.makeGlobalMediaGallery())
        self.onJumpToMessage = onJumpToMessage
    }

    var body: some View {
        GlobalMediaGalleryView(
            model: model,
            onJumpToMessage: onJumpToMessage,
            onSaveAsSticker: { data, filename in
                stickerToSave = PendingStickerSave(data: data, filename: filename)
            }
        )
        .sheet(item: $stickerToSave) { pending in
            AddToStickerPackSheet(model: root.makeStickerLibrary(), imageData: pending.data, filename: pending.filename)
        }
    }
}
