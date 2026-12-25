#if canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A KLIPY grid (GIFs, or KLIPY stickers) inside the composer's expression panel.
/// KLIPY's rules: the search field reads "Search KLIPY", results keep KLIPY's order in their own grid, media loads from
/// KLIPY's URLs.
public struct KlipyPanelView: View {
    let model: KlipyPanelModel
    /// Space kept free at the bottom for the panel's floating tab pill.
    let bottomInset: CGFloat

    public init(model: KlipyPanelModel, bottomInset: CGFloat = ComposerPanelMetrics.tabPillClearance) {
        self.model = model
        self.bottomInset = bottomInset
    }

    private var isGIF: Bool { model.kind == .gifs }

    public var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PanelSearchField(text: $model.query, placeholder: String(localized: "Search KLIPY", bundle: .module), identifier: isGIF ? "gif-search" : "klipy-sticker-search") {
                // Quick filters inside the bar, as in Emoji and Express: each is a KLIPY search for its term;
                // tapping the chosen one again goes back to trending.
                ForEach(KlipyFilter.all) { filter in
                    let selected = model.filter == filter.term
                    PanelSearchFilter(filter.title, systemImage: filter.symbol, selected: selected,
                                      identifier: "klipy-filter-\(filter.id)") {
                        model.filter = selected ? nil : filter.term
                    }
                }
            }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.s)
                .padding(.bottom, HaloSpacing.xs)
            if let error = model.sendError {
                HaloBanner(
                    tone: .danger,
                    icon: "exclamationmark.triangle.fill",
                    message: error,
                    onDismiss: { model.dismissSendError() }
                )
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: HaloSpacing.m) {
                    section(String(localized: "Favourites", bundle: .module), model.favourites, id: "fav")
                    section(String(localized: "Recent", bundle: .module), model.recents, id: "recent")
                    if !model.isSearching, !model.items.isEmpty {
                        header(String(localized: "Trending", bundle: .module))
                    }
                    results
                        .haloLoadingFade(model.phase == .idle || (model.phase == .loading && model.items.isEmpty))
                    Text("Powered by KLIPY", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, HaloSpacing.s)
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.bottom, bottomInset)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .task { await model.start() }
    }

    @ViewBuilder private var results: some View {
        switch model.phase {
        case .idle:
            LoadingState(.grid(columns: isGIF ? 3 : 4, count: isGIF ? 9 : 8))
        case .loading where model.items.isEmpty:
            LoadingState(.grid(columns: isGIF ? 3 : 4, count: isGIF ? 9 : 8))
        case .failed:
            ErrorState(
                icon: "wifi.exclamationmark",
                title: isGIF ? String(localized: "Couldn't load GIFs", bundle: .module) : String(localized: "Couldn't load stickers", bundle: .module),
                message: String(localized: "Check your connection and try again.", bundle: .module)
            ) {
                Task { await model.retry() }
            }
        default:
            if model.items.isEmpty {
                if model.isSearching {
                    ContentUnavailableView.search(text: model.searchText)
                } else {
                    EmptyState(
                        icon: isGIF ? "film" : "face.smiling",
                        title: isGIF ? String(localized: "No GIFs available right now", bundle: .module) : String(localized: "No stickers available right now", bundle: .module),
                        message: String(localized: "Try searching for a keyword above.", bundle: .module)
                    )
                }
            } else {
                grid(model.items, id: "results")
                if model.isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, HaloSpacing.s)
                        .accessibilityLabel(String(localized: "Loading more", bundle: .module))
                }
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [KlipyItem], id: String) -> some View {
        if !items.isEmpty {
            header(title)
            grid(items, id: id)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, HaloSpacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    private var columns: [GridItem] {
        isGIF
            ? Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.xs), count: 3)
            : [GridItem(.adaptive(minimum: 76), spacing: HaloSpacing.s)]
    }

    private func grid(_ items: [KlipyItem], id: String) -> some View {
        LazyVGrid(columns: columns, spacing: isGIF ? HaloSpacing.xs : HaloSpacing.s) {
            ForEach(items) { item in
                KlipyCell(item: item, model: model, isGIF: isGIF)
                    .id("\(id)-\(item.id)")
                    .task { if id == "results" { await model.loadMoreIfNeeded(after: item) } }
            }
        }
    }
}

/// The quick filters in a KLIPY search bar: a symbol, a name for VoiceOver and the term KLIPY searches for. KLIPY has
/// no category list for apps, so these are common reactions searched by word.
struct KlipyFilter: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let term: String

    static let all: [KlipyFilter] = [
        KlipyFilter(id: "love", symbol: "heart", title: String(localized: "Love", bundle: .module), term: "love"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "happy", symbol: "face.smiling", title: String(localized: "Happy", bundle: .module), term: "happy"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "laugh", symbol: "theatermasks", title: String(localized: "Laugh", bundle: .module), term: "lol"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "sad", symbol: "cloud.rain", title: String(localized: "Sad", bundle: .module), term: "sad"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "hello", symbol: "hand.wave", title: String(localized: "Hello", bundle: .module), term: "hello"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "yes", symbol: "hand.thumbsup", title: String(localized: "Yes", bundle: .module), term: "thumbs up"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "no", symbol: "hand.thumbsdown", title: String(localized: "No", bundle: .module), term: "no"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "thanks", symbol: "hands.clap", title: String(localized: "Thanks", bundle: .module), term: "thank you"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "party", symbol: "party.popper", title: String(localized: "Party", bundle: .module), term: "party"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "wow", symbol: "eyes", title: String(localized: "Wow", bundle: .module), term: "wow"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "night", symbol: "moon.zzz", title: String(localized: "Good night", bundle: .module), term: "good night"),  // l10n:exempt: KLIPY search term
        KlipyFilter(id: "animals", symbol: "pawprint", title: String(localized: "Animals", bundle: .module), term: "cute animals"),  // l10n:exempt: KLIPY search term
    ]
}

private struct KlipyCell: View {
    let item: KlipyItem
    let model: KlipyPanelModel
    let isGIF: Bool

    var body: some View {
        Button { Task { await model.tap(item) } } label: {
            AsyncAnimatedImage(id: item.preview.url, maxPixelSize: isGIF ? 330 : 240, fills: isGIF, load: model.loader(for: item.preview)) {
                RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                    .fill(HaloColor.textSecondary.opacity(0.12))
            }
            .frame(maxWidth: .infinity)
            .frame(height: isGIF ? 96 : 76)
            .clipShape(.rect(cornerRadius: isGIF ? HaloRadius.small : 0, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .disabled(model.isSending)
        .accessibilityLabel(item.title.isEmpty ? (isGIF ? String(localized: "GIF", bundle: .module) : String(localized: "Sticker", bundle: .module)) : item.title)
        .accessibilityHint(String(localized: "Sends it", bundle: .module))
        .accessibilityIdentifier(isGIF ? "klipy-gif-item" : "klipy-sticker-item")
        .contextMenu {
            Button(String(localized: "Send", bundle: .module), systemImage: "paperplane") { Task { await model.tap(item) } }
            Button(model.isFavourite(item) ? String(localized: "Remove from favourites", bundle: .module) : String(localized: "Add to favourites", bundle: .module),
                   systemImage: model.isFavourite(item) ? "star.slash" : "star") {
                Task { await model.toggleFavourite(item) }
            }
        } preview: {
            AsyncAnimatedImage(id: item.shared.url, maxPixelSize: 600, load: model.loader(for: item.shared)) {
                ProgressView()
            }
            .frame(width: 260, height: 260 / max(0.4, min(2.5, item.shared.aspectRatio)))
            .padding(HaloSpacing.s)
        }
    }
}

#endif
