import HaloDomain
import HaloDesignSystem
import SwiftUI

/// The sticker panel: search, favourites, recents, then one section per pack. Tap sends; long-press previews (animated when motion is allowed) and offers send and favourite.
///
/// `embedded`: shown inside the composer's expression panel instead of a sheet; sending keeps the panel
/// open like the keyboard, and the list leaves room at the bottom for the panel's tab pill.
public struct StickerPanelView: View {
    let model: StickerPanelViewModel
    let embedded: Bool
    @State private var newPack: NewPackViewModel?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.panelCreateRequested) private var createRequested

    public init(model: StickerPanelViewModel, embedded: Bool = false) {
        self.model = model
        self.embedded = embedded
    }

    private var compactEmptyState: some View {
        VStack(spacing: HaloSpacing.xs) {
            Text("No sticker packs yet", bundle: .module)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Create a pack to send stickers here.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
            if model.canCreatePack {
                Button(String(localized: "New sticker pack", bundle: .module)) { newPack = model.beginNewPack() }
                    .buttonStyle(.haloPrimary)
                    .padding(.top, HaloSpacing.xs)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, HaloSpacing.l)
    }

    /// After a send: a sheet closes, an embedded panel stays.
    private func sent() { if !embedded { dismiss() } }

    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]

    public var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField(String(localized: "Search stickers", bundle: .module), text: $model.query, axis: .vertical)
                        .lineLimit(1...2)
                        .textFieldStyle(.plain)
                        .accessibilityIdentifier("sticker-search")
                    if !model.query.isEmpty {
                        Button { model.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Clear search", bundle: .module))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.secondary.opacity(0.12), in: .rect(cornerRadius: 10))
                // Embedded, the "+" sits beside the panel's tab pill instead.
                if model.canCreatePack, !embedded {
                    Button { newPack = model.beginNewPack() } label: {
                        Image(systemName: "plus.circle")
                            .font(.title2)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(String(localized: "New sticker pack", bundle: .module))
                    .accessibilityIdentifier("new-pack")
                }
            }
            // Room for the sheet's drag indicator above the search field.
            .padding(.horizontal, 12).padding(.top, embedded ? 8 : 28).padding(.bottom, 8)
            if let error = model.sendError {
                HaloBanner(
                    tone: .danger,
                    icon: "exclamationmark.triangle.fill",
                    message: error,
                    onDismiss: { model.dismissSendError() }
                )
            }
            if let notice = model.unavailableNotice {
                HStack(spacing: 8) {
                    Text(notice).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("unavailable-packs")
                    Button(String(localized: "Remove", bundle: .module)) { Task { await model.removeUnavailablePacks() } }
                        .font(.caption.bold())
                        .accessibilityIdentifier("remove-unavailable-packs")
                }
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
            if model.isIncomplete {
                Text("Some packs couldn't be loaded.", bundle: .module).font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.bottom, 6)
            }
            Group {
                if model.isLoading {
                    LoadingState(.grid(columns: 4, count: 8))
                        .frame(maxHeight: .infinity, alignment: .top)
                } else if model.emptyMessage != nil {
                    if model.isSearching {
                        ContentUnavailableView.search(text: model.query)
                    } else if model.snapshot.phase == .failed {
                        ErrorState(
                            title: String(localized: "Couldn't load stickers", bundle: .module),
                            message: String(localized: "Check your connection and try again.", bundle: .module)
                        ) {
                            Task { await model.retryLoad() }
                        }
                    } else {
                        // Scrolls, with room below for the panel's floating tabs so they don't cover the button. In the
                        // composer panel it is compact, without the big icon, so the button sits above the tabs unscrolled.
                        ScrollView {
                            if embedded {
                                compactEmptyState
                            } else {
                                EmptyState(
                                    icon: "face.smiling",
                                    title: String(localized: "No sticker packs yet", bundle: .module),
                                    message: String(localized: "Create a pack to send stickers here.", bundle: .module),
                                    actionTitle: model.canCreatePack ? String(localized: "New sticker pack", bundle: .module) : nil,
                                    onAction: model.canCreatePack ? { newPack = model.beginNewPack() } : nil
                                )
                            }
                        }
                        .contentMargins(.bottom, embedded ? ComposerPanelMetrics.tabPillClearance : 0, for: .scrollContent)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("sticker-empty-state")
                    }
                } else {
                    List {
                        if model.isSearching {
                            grid(model.results)
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 8, trailing: 8))
                        } else {
                            section(String(localized: "Favourites", bundle: .module), model.snapshot.favourites)
                            section(String(localized: "Recent", bundle: .module), model.snapshot.recents)
                            ForEach(model.snapshot.packs) { pack in section(pack.displayName, pack.stickers) }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .contentMargins(.bottom, embedded ? ComposerPanelMetrics.tabPillClearance : 0, for: .scrollContent)
                }
            }
            .haloLoadingFade(model.isLoading)
        }
        .background(embedded ? Color.clear : HaloColor.bgPrimary)
        .presentationBackground(HaloColor.bgPrimary)
        #if canImport(UIKit)
        .sheet(item: $newPack) { NewPackView(model: $0) }
        #endif
        .alert(String(localized: "Stickers aren't encrypted", bundle: .module), isPresented: Binding(get: { model.pendingNotice != nil }, set: { if !$0 { model.cancelNotice() } })) {
            Button(String(localized: "Send anyway", bundle: .module)) {
                Task { if await model.confirmNotice() { sent() } }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { model.cancelNotice() }
        } message: {
            Text("Your messages in this room are end-to-end encrypted, but this sticker's image is not. Sticker images are stored as ordinary media on your homeserver, so who can see them depends on the homeserver's media storage and access controls. This applies to sticker images only, not to your other messages.", bundle: .module)
        }
        .preference(key: PanelCreateActionKey.self,
                    value: embedded && model.canCreatePack ? String(localized: "New sticker pack", bundle: .module) : nil)
        .onChange(of: createRequested.wrappedValue) { _, requested in
            guard requested else { return }
            newPack = model.beginNewPack()
            createRequested.wrappedValue = false
        }
        .task { await model.start() }
        .onDisappear { Task { await model.stop() } }
    }

    @ViewBuilder private func section(_ title: String, _ stickers: [Sticker]) -> some View {
        if !stickers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(HaloColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                grid(stickers)
            }
            .listRowSeparator(.hidden)
            .listRowBackground(embedded ? Color.clear : HaloColor.bgPrimary)
            .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 8, trailing: 12))
        }
    }

    private func grid(_ stickers: [Sticker]) -> some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(stickers) { sticker in
                StickerCell(sticker: sticker, model: model) { sent() }
            }
        }
    }
}

private struct StickerCell: View {
    let sticker: Sticker
    let model: StickerPanelViewModel
    let onSent: () -> Void
    @State private var data: Data?
    /// The full file of an animated sticker while its cell is on screen; `nil` otherwise, so memory is freed on scroll.
    @State private var animated: Data?
    @State private var animationCell = UUID()

    var body: some View {
        Button { Task { if await model.tap(sticker) { onSent() } } } label: {
            Group {
                #if canImport(UIKit)
                // A UIKit view inside a button label takes the touch for itself, so the button never fired for animated stickers.
                if let animated { AnimatedStickerView(data: animated).allowsHitTesting(false) } else { DecodedImage(data, maxPixel: ImagePipeline.Size.sticker) { $0.resizable().scaledToFit() } placeholder: { placeholder } }
                #else
                placeholder
                #endif
            }
            .frame(width: 72, height: 72)
            .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .disabled(model.isSending)
        .accessibilityLabel(
            StickerName.readable(sticker.body ?? "") ?? StickerName.readable(sticker.shortcode) ?? String(localized: "Sticker", bundle: .module))
        .contextMenu(menuItems: {
            Button(model.isFavourite(sticker) ? String(localized: "Remove from favourites", bundle: .module) : String(localized: "Add to favourites", bundle: .module), systemImage: model.isFavourite(sticker) ? "star.slash" : "star") {
                Task { await model.toggleFavourite(sticker) }
            }
            Button(String(localized: "Send", bundle: .module), systemImage: "paperplane") { Task { if await model.tap(sticker) { onSent() } } }
        }, preview: { preview })
        .task { data = await model.thumbnail(for: sticker) }
        #if canImport(UIKit)
        .task(id: sticker.id) {
            model.releaseAnimation(for: animationCell)
            animated = nil
            // Autoplay only the visible cells, only when motion is allowed, only small files, and at most 12 at once.
            guard StickerImage.motionAllowed, let full = await model.animatedContent(for: sticker, cell: animationCell) else { return }
            animated = full
        }
        .onDisappear {
            animated = nil
            model.releaseAnimation(for: animationCell)
        }
        #endif
    }

    /// The long-press preview: larger, animated when motion is allowed; the full file loads while the thumbnail shows.
    private var preview: some View {
        StickerPreview(sticker: sticker, model: model, thumbnail: data)
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(.secondary.opacity(0.15))
            .overlay {
                Text(sticker.shortcode)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(2)
            }
            .accessibilityHidden(true)
    }
}

private struct StickerPreview: View {
    let sticker: Sticker
    let model: StickerPanelViewModel
    let thumbnail: Data?
    @State private var full: Data?

    var body: some View {
        Group {
            #if canImport(UIKit)
            if let shown = full ?? thumbnail {
                AnimatedStickerView(data: shown)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.15))
            }
            #else
            RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.15))
            #endif
        }
        .frame(width: 240, height: 240)
        .padding()
        .task { full = await model.previewContent(for: sticker) }
    }
}
