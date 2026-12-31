#if canImport(SwiftUI) && canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Lightweight sheet presented from the full-screen photo viewer to save an image straight into an existing (or new) sticker pack.
public struct AddToStickerPackSheet: View {
    @State private var model: StickerLibraryViewModel
    private let imageData: Data
    private let filename: String
    @State private var newPack: NewPackViewModel?
    @State private var savedPackName: String?
    @State private var savingPackRef: PackRef?
    @Environment(\.dismiss) private var dismiss

    public init(model: StickerLibraryViewModel, imageData: Data, filename: String) {
        _model = State(initialValue: model)
        self.imageData = imageData
        self.filename = filename
    }

    public var body: some View {
        NavigationStack {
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

                if let savedPackName {
                    Section {
                        Label(String(localized: "Added to \(savedPackName)", bundle: .module), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(HaloColor.success)
                    }
                }

                if model.isLoading {
                    Section {
                        LoadingState(.rows(count: 3))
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
                } else {
                    Section {
                        ForEach(model.packs) { pack in
                            packRow(pack)
                        }

                        if model.canCreatePack {
                            Button {
                                if let vm = model.beginNewPack() {
                                    vm.add(data: imageData, filename: filename)
                                    newPack = vm
                                }
                            } label: {
                                Label(String(localized: "Create new pack…", bundle: .module), systemImage: "folder.badge.plus")
                            }
                            .disabled(model.isBusy)
                        }
                    } header: {
                        Text("Choose a pack", bundle: .module)
                    } footer: {
                        Text("Images are resized to 512 px. Sticker packs are not end-to-end encrypted.", bundle: .module)
                    }
                }
            }
                .haloLoadingFade(model.isLoading)
            .navigationTitle(String(localized: "Save as Sticker", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                }
            }
            .haloFeedback(.success, trigger: savedPackName)
            .sheet(item: $newPack) { NewPackView(model: $0) }
            .onChange(of: model.packs.count) { oldCount, newCount in
                if newCount > oldCount, newPack == nil {
                    dismiss()
                }
            }
            .task { await model.start() }
            .onDisappear { model.stop() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func packRow(_ pack: StickerPack) -> some View {
        Button {
            savingPackRef = pack.id
            Task {
                let added = await model.addStickers(to: pack.ref, files: [(data: imageData, filename: filename)])
                savingPackRef = nil
                if added {
                    savedPackName = pack.displayName
                    try? await Task.sleep(for: .milliseconds(700))
                    dismiss()
                }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.displayName)
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.textPrimary)
                    Text(
                        pack.stickers.count >= ImagePackBuilder.maximumImages
                            ? String(localized: "\(pack.stickers.count) stickers · Full", bundle: .module)
                            : String(localized: "\(pack.stickers.count) stickers", bundle: .module)
                    )
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Spacer()
                if savingPackRef == pack.id {
                    ProgressView()
                } else {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(HaloColor.accent)
                }
            }
        }
        .disabled(model.isBusy || pack.stickers.count >= ImagePackBuilder.maximumImages)
    }
}
#endif
