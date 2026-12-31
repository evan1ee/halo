#if canImport(SwiftUI) && canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import PhotosUI
import SwiftUI

/// Full sticker pack manager: visual pack cards with sticker previews, create/rename/delete packs, and drill-in pack editor.
public struct StickerLibraryView: View {
    @State private var model: StickerLibraryViewModel
    @State private var newPack: NewPackViewModel?
    @State private var renamingPack: StickerPack?
    @State private var renameDraft = ""
    @State private var deletingPack: StickerPack?
    @State private var addingToPack: StickerPack?
    @State private var pickedItems: [PhotosPickerItem] = []

    public init(model: StickerLibraryViewModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        HaloGroupedList {
            if let error = model.error {
                Section {
                    HaloBanner(
                        tone: .danger,
                        icon: "exclamationmark.triangle.fill",
                        message: error,
                        onDismiss: { model.dismissError() }
                    )
                    .listRowInsets(EdgeInsets())
                }
            }

            if let progress = model.uploadProgress {
                Section {
                    ProgressView(
                        String(localized: "Adding \(progress.done) of \(progress.total)…", bundle: .module),
                        value: Double(progress.done),
                        total: Double(max(progress.total, 1))
                    )
                }
            }

            if model.unavailableCount > 0 {
                Section {
                    HStack(spacing: HaloSpacing.s) {
                        Text("\(model.unavailableCount) unavailable packs", bundle: .module)
                            .font(HaloTypography.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(String(localized: "Remove", bundle: .module)) { Task { await model.removeUnavailablePacks() } }
                            .font(HaloTypography.caption.weight(.semibold))
                    }
                }
            }

            if model.isLoading {
                Section {
                    LoadingState(.rows(count: 4))
                        .listRowBackground(Color.clear)
                }
            } else if model.loadFailed {
                Section {
                    ErrorState(
                        title: String(localized: "Couldn't load sticker packs", bundle: .module),
                        message: String(localized: "Check your connection and try again.", bundle: .module)
                    ) {
                        Task { await model.reload() }
                    }
                    .listRowBackground(Color.clear)
                }
            } else if model.packs.isEmpty {
                Section {
                    EmptyState(
                        icon: "face.smiling",
                        title: String(localized: "No sticker packs yet", bundle: .module),
                        message: String(localized: "Create a pack from your photos to send stickers in any chat.", bundle: .module),
                        actionTitle: model.canCreatePack ? String(localized: "New sticker pack", bundle: .module) : nil,
                        onAction: model.canCreatePack ? { newPack = model.beginNewPack() } : nil
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(model.packs) { pack in
                        NavigationLink {
                            StickerPackDetailView(ref: pack.ref, model: model)
                        } label: {
                            StickerPackRowCard(pack: pack, model: model)
                        }
                        .contextMenu {
                            Button(String(localized: "Rename", bundle: .module), systemImage: "pencil") { beginRename(pack) }
                            Button(String(localized: "Add stickers", bundle: .module), systemImage: "photo.badge.plus") { addingToPack = pack }
                            Divider()
                            Button(String(localized: "Delete pack", bundle: .module), systemImage: "trash", role: .destructive) { deletingPack = pack }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(String(localized: "Delete", bundle: .module), role: .destructive) { deletingPack = pack }
                            Button(String(localized: "Rename", bundle: .module)) { beginRename(pack) }.tint(HaloColor.accent)
                        }
                    }
                } footer: {
                    Text("Sticker packs and their images are not end-to-end encrypted, even when sent in encrypted rooms.", bundle: .module)
                }
            }
        }
            .haloLoadingFade(model.isLoading)
        .haloTopFade(.grouped)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Stickers", bundle: .module)
                    .haloToolbarTitle()
            }
            .sharedBackgroundVisibility(.hidden)
            if model.canCreatePack {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        newPack = model.beginNewPack()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(String(localized: "New sticker pack", bundle: .module))
                    .accessibilityIdentifier("new-sticker-pack")
                    .disabled(model.isBusy)
                }
            }
        }
        .refreshable { await model.reload() }
        .sheet(item: $newPack) { NewPackView(model: $0) }
        .photosPicker(
            isPresented: Binding(get: { addingToPack != nil }, set: { if !$0 { addingToPack = nil } }),
            selection: $pickedItems,
            maxSelectionCount: max(1, ImagePackBuilder.maximumImages - (addingToPack?.stickers.count ?? 0)),
            matching: .images
        )
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty, let target = addingToPack else { return }
            pickedItems = []
            addingToPack = nil
            Task { await importPicked(items, into: target.ref) }
        }
        .alert(String(localized: "Rename pack", bundle: .module), isPresented: Binding(get: { renamingPack != nil }, set: { if !$0 { renamingPack = nil } })) {
            TextField(String(localized: "Pack name", bundle: .module), text: $renameDraft)
            Button(String(localized: "Save", bundle: .module)) {
                guard let pack = renamingPack else { return }
                let draft = renameDraft
                renamingPack = nil
                Task { await model.rename(pack.ref, to: draft) }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { renamingPack = nil }
        }
        .alert(
            String(localized: "Delete \"\(deletingPack?.displayName ?? String(localized: "pack", bundle: .module))\"?", bundle: .module),
            isPresented: Binding(get: { deletingPack != nil }, set: { if !$0 { deletingPack = nil } })
        ) {
            Button(String(localized: "Delete pack", bundle: .module), role: .destructive) {
                guard let pack = deletingPack else { return }
                deletingPack = nil
                Task { await model.deletePack(pack.ref) }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { deletingPack = nil }
        } message: {
            Text("This removes the pack from your library. Personal packs you created will be permanently deleted.", bundle: .module)
        }
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private func beginRename(_ pack: StickerPack) {
        renameDraft = pack.displayName
        renamingPack = pack
    }

    private func importPicked(_ items: [PhotosPickerItem], into ref: PackRef) async {
        var files: [(data: Data, filename: String)] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {  // best-effort: an item the picker can't read is skipped
                files.append((data: data, filename: item.itemIdentifier ?? "sticker"))
            }
        }
        if !files.isEmpty {
            await model.addStickers(to: ref, files: files)
        }
    }
}

/// A rich pack row showing the pack name, count, and a horizontal strip of sticker thumbnails.
private struct StickerPackRowCard: View {
    let pack: StickerPack
    let model: StickerLibraryViewModel
    private let previewLimit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(pack.displayName)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: HaloSpacing.s)
                Text("\(pack.stickers.count) stickers", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }

            if pack.stickers.isEmpty {
                Text("Empty pack — tap to add stickers", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .padding(.vertical, HaloSpacing.xs)
            } else {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(pack.stickers.prefix(previewLimit)) { sticker in
                        StickerThumbnailTile(sticker: sticker, model: model, size: 52)
                    }
                    if pack.stickers.count > previewLimit {
                        let overflow = pack.stickers.count - previewLimit
                        Text("+\(overflow)")
                            .font(HaloTypography.caption.weight(.semibold))
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(width: 52, height: 52)
                            .background(HaloColor.bgSecondary, in: .rect(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(.vertical, HaloSpacing.xs)
    }
}

/// Full single-pack editor: rename pack, add stickers via PhotosPicker, preview stickers, delete individual stickers, or delete the whole pack.
public struct StickerPackDetailView: View {
    let ref: PackRef
    let model: StickerLibraryViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var showingRename = false
    @State private var renameDraft = ""
    @State private var confirmingDeletePack = false
    @State private var previewingSticker: Sticker?
    @State private var stickerToDelete: Sticker?

    private let columns = [GridItem(.adaptive(minimum: 80), spacing: HaloSpacing.s)]

    private var pack: StickerPack? { model.pack(for: ref) }

    public var body: some View {
        Group {
            if let pack {
                ScrollView {
                    VStack(alignment: .leading, spacing: HaloSpacing.m) {
                        if let error = model.error {
                            HaloBanner(
                                tone: .danger,
                                icon: "exclamationmark.triangle.fill",
                                message: error,
                                onDismiss: { model.dismissError() }
                            )
                            .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        }

                        if let progress = model.uploadProgress {
                            ProgressView(
                                String(localized: "Adding \(progress.done) of \(progress.total)…", bundle: .module),
                                value: Double(progress.done),
                                total: Double(max(progress.total, 1))
                            )
                            .padding(HaloSpacing.s)
                            .background(HaloColor.bgSecondary, in: .rect(cornerRadius: 10))
                        }

                        if pack.stickers.isEmpty {
                            ContentUnavailableView {
                                Label(String(localized: "No stickers in this pack", bundle: .module), systemImage: "face.smiling")
                            } description: {
                                Text("Add photos to populate this sticker pack.", bundle: .module)
                            } actions: {
                                PhotosPicker(
                                    selection: $pickedItems,
                                    maxSelectionCount: ImagePackBuilder.maximumImages,
                                    matching: .images
                                ) {
                                    Label(String(localized: "Add stickers", bundle: .module), systemImage: "photo.badge.plus")
                                }
                                .buttonStyle(.haloPrimary)
                                .disabled(model.isBusy)
                            }
                            .padding(.top, HaloSpacing.xl)
                        } else {
                            HStack {
                                Text("\(pack.stickers.count) stickers", bundle: .module)
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(HaloColor.textSecondary)
                                Spacer()
                                if isEditing {
                                    Text("Tap a sticker to remove it", bundle: .module)
                                        .font(HaloTypography.caption)
                                        .foregroundStyle(HaloColor.textSecondary)
                                }
                            }

                            LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                                ForEach(pack.stickers) { sticker in
                                    VStack(spacing: HaloSpacing.xxs) {
                                        ZStack(alignment: .topTrailing) {
                                            Button {
                                                if isEditing {
                                                    stickerToDelete = sticker
                                                } else {
                                                    previewingSticker = sticker
                                                }
                                            } label: {
                                                StickerThumbnailTile(sticker: sticker, model: model, size: 80)
                                            }
                                            .buttonStyle(.haloPress)
                                            .disabled(model.isBusy)
                                            .accessibilityLabel(
                                                isEditing
                                                    ? String(localized: "Delete \(sticker.shortcode)", bundle: .module)
                                                    : sticker.shortcode
                                            )

                                            if isEditing {
                                                Image(systemName: "minus.circle.fill")
                                                    .font(.title3)
                                                    .symbolRenderingMode(.palette)
                                                    .foregroundStyle(HaloColor.onAccent, HaloColor.danger)
                                                    .offset(x: 6, y: -6)
                                                    .allowsHitTesting(false)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        Text(sticker.shortcode)
                                            .font(HaloTypography.caption)
                                            .foregroundStyle(HaloColor.textSecondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    .contextMenu {
                                        Button(String(localized: "Delete sticker", bundle: .module), systemImage: "trash", role: .destructive) {
                                            stickerToDelete = sticker
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(HaloSpacing.m)
                }
                .alert(
                    String(localized: "Delete sticker?", bundle: .module),
                    isPresented: Binding(get: { stickerToDelete != nil }, set: { if !$0 { stickerToDelete = nil } }),
                    presenting: stickerToDelete
                ) { target in
                    Button(String(localized: "Delete", bundle: .module), role: .destructive) {
                        Task { await model.removeSticker(shortcode: target.shortcode, from: ref) }
                    }
                    Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                } message: { target in
                    Text(String(localized: "Remove :\(target.shortcode): from this pack?", bundle: .module))
                }
                .haloTopFade(.grouped)
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(pack.displayName)
                            .haloToolbarTitle()
                    }
                    .sharedBackgroundVisibility(.hidden)
                    ToolbarItemGroup(placement: .primaryAction) {
                        if isEditing {
                            Button(String(localized: "Done", bundle: .module)) { isEditing = false }
                                .fontWeight(.semibold)
                        } else {
                            let remaining = max(0, ImagePackBuilder.maximumImages - pack.stickers.count)
                            if remaining > 0 {
                                PhotosPicker(
                                    selection: $pickedItems,
                                    maxSelectionCount: remaining,
                                    matching: .images
                                ) {
                                    Image(systemName: "plus")
                                }
                                .accessibilityLabel(String(localized: "Add stickers", bundle: .module))
                                .disabled(model.isBusy)
                            }
                            Menu {
                                Button(String(localized: "Rename pack", bundle: .module), systemImage: "pencil") {
                                    renameDraft = pack.displayName
                                    showingRename = true
                                }
                                if !pack.stickers.isEmpty {
                                    Button(String(localized: "Remove stickers", bundle: .module), systemImage: "minus.circle") {
                                        isEditing = true
                                    }
                                }
                                Divider()
                                Button(String(localized: "Delete pack", bundle: .module), systemImage: "trash", role: .destructive) {
                                    confirmingDeletePack = true
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .accessibilityLabel(String(localized: "Pack options", bundle: .module))
                            .disabled(model.isBusy)
                        }
                    }
                }
                .onChange(of: pickedItems) { _, items in
                    guard !items.isEmpty else { return }
                    pickedItems = []
                    Task { await importPicked(items) }
                }
                .alert(String(localized: "Rename pack", bundle: .module), isPresented: $showingRename) {
                    TextField(String(localized: "Pack name", bundle: .module), text: $renameDraft)
                    Button(String(localized: "Save", bundle: .module)) {
                        let draft = renameDraft
                        Task { await model.rename(ref, to: draft) }
                    }
                    Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                }
                .alert(String(localized: "Delete \"\(pack.displayName)\"?", bundle: .module), isPresented: $confirmingDeletePack) {
                    Button(String(localized: "Delete pack", bundle: .module), role: .destructive) {
                        Task {
                            if await model.deletePack(ref) {
                                dismiss()
                            }
                        }
                    }
                    Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                } message: {
                    Text("This removes the pack from your library. Personal packs you created will be permanently deleted.", bundle: .module)
                }
                .sheet(item: $previewingSticker) { sticker in
                    StickerDetailPreviewSheet(sticker: sticker, model: model) {
                        previewingSticker = nil
                        Task { await model.removeSticker(shortcode: sticker.shortcode, from: ref) }
                    }
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
                }
            } else {
                EmptyState(
                    icon: "face.smiling",
                    title: String(localized: "Pack unavailable", bundle: .module),
                    message: String(localized: "This sticker pack is no longer available.", bundle: .module)
                )
            }
        }
    }

    private func importPicked(_ items: [PhotosPickerItem]) async {
        var files: [(data: Data, filename: String)] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {  // best-effort: an item the picker can't read is skipped
                files.append((data: data, filename: item.itemIdentifier ?? "sticker"))
            }
        }
        if !files.isEmpty {
            await model.addStickers(to: ref, files: files)
        }
    }
}

private struct StickerThumbnailTile: View {
    let sticker: Sticker
    let model: StickerLibraryViewModel
    let size: CGFloat
    @State private var data: Data?

    var body: some View {
        Group {
            if let data {
                DecodedImage(data, maxPixel: ImagePipeline.Size.sticker) { image in
                    image.resizable().scaledToFit().padding(4)
                } placeholder: { Color.clear }
            } else {
                Text(sticker.shortcode)
                    .font(.caption2)
                    .foregroundStyle(HaloColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(4)
            }
        }
        .frame(width: size, height: size)
        .background(HaloColor.bgSecondary, in: .rect(cornerRadius: 10))
        .task(id: sticker.id) {
            data = await model.thumbnail(for: sticker)
        }
    }
}

private struct StickerDetailPreviewSheet: View {
    let sticker: Sticker
    let model: StickerLibraryViewModel
    let onDelete: () -> Void
    @State private var data: Data?
    @State private var loadFailed = false
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: HaloSpacing.l) {
                    Group {
                        if let data {
                            AnimatedStickerView(data: data)
                        } else if loadFailed {
                            VStack(spacing: HaloSpacing.s) {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.title2)
                                    .foregroundStyle(HaloColor.textSecondary)
                                Text("Couldn't load sticker", bundle: .module)
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(width: 200, height: 200)
                    .background(HaloColor.bgSecondary, in: .rect(cornerRadius: HaloRadius.bubble, style: .continuous))

                    Text(":\(sticker.shortcode):")
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.textPrimary)

                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label(String(localized: "Delete sticker", bundle: .module), systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloDestructive(.regular))
                    .padding(.horizontal, HaloSpacing.l)
                }
                .padding(.vertical, HaloSpacing.m)
            }
            .alert(String(localized: "Delete sticker?", bundle: .module), isPresented: $confirmingDelete) {
                Button(String(localized: "Delete", bundle: .module), role: .destructive, action: onDelete)
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: {
                Text(String(localized: "Remove :\(sticker.shortcode): from this pack?", bundle: .module))
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
            .task(id: sticker.id) {
                loadFailed = false
                if let full = await model.fullImage(for: sticker) {
                    data = full
                } else if let thumb = await model.thumbnail(for: sticker) {
                    data = thumb
                } else {
                    loadFailed = true
                }
            }
        }
    }
}
#endif
