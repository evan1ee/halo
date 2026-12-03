#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's Express tab (D159): every effect in one place: search, a strip of shelves (All, then icon chips for
/// Featured, Favorites, Recent, the seven categories and collections for occasions, D165) and a grid of effect icons. A tap opens the effect's live preview
/// (`EffectPicker`) to choose an intensity, add a message and send; a long press sends at once or toggles a favourite.
/// Collections are only lists of registered effects (`EffectCatalog.collections`), never shows of their own.
struct ExpressTab: View {
    enum Shelf: Hashable {
        case all, featured, favorites, recent
        case category(EffectCategory)
        case collection(String)
    }

    /// The effect whose preview is open.
    struct Choice: Identifiable {
        let effect: EffectID
        var id: String { effect.rawValue }
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var search = ""
    @State private var shelf = Shelf.all
    @State private var choice: Choice?
    @State private var sending = false
    @State private var sendTapCount = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preferences: PreferencesStore? { model.preferences }

    private func known(_ raw: [String]) -> [EffectID] {
        raw.map(EffectID.init(rawValue:)).filter { EffectCatalog.descriptor($0) != nil }
    }

    private var favorites: [EffectID] { known(preferences?.favoriteEffects ?? []) }
    private var recents: [EffectID] { known(preferences?.recentEffects ?? []) }
    private var searching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var shelves: [Shelf] {
        var shelves: [Shelf] = [.all, .featured]
        if !favorites.isEmpty { shelves.append(.favorites) }
        if !recents.isEmpty { shelves.append(.recent) }
        return shelves + EffectCategory.allCases.map(Shelf.category) + EffectCatalog.collections.map { .collection($0.id) }
    }

    /// The shelf on show: the chosen one while it exists (Favorites empties when the last favourite goes), else All.
    private var current: Shelf { shelves.contains(shelf) ? shelf : .all }

    private var effects: [EffectID] {
        if searching { return EffectText.search(search) }
        switch current {
        case .all: return EffectCatalog.all.map(\.id)
        case .featured: return EffectCatalog.featured
        case .favorites: return favorites
        case .recent: return recents
        case .category(let category): return EffectCatalog.effects(in: category).map(\.id)
        case .collection(let id): return EffectCatalog.collections.first { $0.id == id }?.effects ?? []
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 3 : 5)
    }

    var body: some View {
        VStack(spacing: HaloSpacing.xs) {
            PanelSearchField(text: $search, placeholder: String(localized: "Search effects", bundle: .module), identifier: "effect-search")
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.s)
            if !searching { shelfStrip }
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    if effects.isEmpty {
                        Text(searching ? String(localized: "No effects found", bundle: .module)
                                       : String(localized: "Nothing here yet", bundle: .module))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, HaloSpacing.l)
                    } else {
                        LazyVGrid(columns: columns, spacing: HaloSpacing.s) {
                            ForEach(effects, id: \.self) { tile($0) }
                        }
                    }
                    if let error = model.interactive.sendError {
                        Text(error)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                            .accessibilityIdentifier("interactive-error")
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.xxs)
                .padding(.bottom, 88)  // clear of the floating tab pill
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sendTapCount)
        .sheet(item: $choice) { choice in
            EffectPicker(model: model, effect: choice.effect) { input.dismiss() }
                .presentationDetents([.large])
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("express-tab")
    }

    // MARK: Parts

    private var shelfStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: HaloSpacing.xs) {
                    ForEach(shelves, id: \.self) { item in
                        chip(item).id(item)
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
            }
            .scrollIndicators(.hidden)
            .onChange(of: current) { _, item in
                HaloMotion.animate(HaloMotion.scroll(reduceMotion: reduceMotion)) { proxy.scrollTo(item, anchor: .center) }
            }
        }
    }

    private func chip(_ item: Shelf) -> some View {
        let selected = item == current
        return Button {
            shelf = item
        } label: {
            // All is a word; every other shelf is its icon alone (founder, D165), named for VoiceOver and on long press.
            Group {
                switch item {
                case .all:
                    Text(title(item)).lineLimit(1)
                case .collection(let id):
                    Text(EffectCatalog.collections.first { $0.id == id }?.emoji ?? "✨")  // l10n:exempt: emoji
                default:
                    Image(systemName: symbol(item))
                }
            }
            .font(HaloTypography.meta.weight(.semibold))
            .foregroundStyle(selected ? HaloColor.onAccent : HaloColor.textPrimary)
            .padding(.horizontal, item == .all ? HaloSpacing.m : HaloSpacing.s)
            .frame(minWidth: 44, minHeight: 34)
            .background(selected ? HaloColor.accent : HaloColor.textSecondary.opacity(0.12), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(title(item))
        .accessibilityLabel(title(item))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("express-shelf-\(identifier(item))")
    }

    private func tile(_ effect: EffectID) -> some View {
        let favorite = preferences?.favoriteEffects.contains(effect.rawValue) ?? false
        return Button {
            choice = Choice(effect: effect)
        } label: {
            // The icon alone (founder, D165); the name is in the preview, the long-press menu and VoiceOver.
            Text(EffectText.emoji(effect))
                .font(.largeTitle)
                .accessibilityHidden(true)
                .padding(.vertical, HaloSpacing.s)
                .frame(maxWidth: .infinity, minHeight: 64)
            .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            .overlay(alignment: .topTrailing) {
                if favorite {
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(HaloColor.warning).padding(5).accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(ExpressTileButtonStyle())
        .disabled(sending)
        .contextMenu {
            Text(EffectText.name(effect))
            Button(String(localized: "Send Now", bundle: .module), systemImage: "paperplane") { sendNow(effect) }
            if let preferences {
                Button(favorite ? String(localized: "Remove from Favorites", bundle: .module) : String(localized: "Add to Favorites", bundle: .module),
                       systemImage: favorite ? "star.slash" : "star") {
                    preferences.setFavoriteEffect(effect.rawValue, !favorite)
                }
            }
        }
        .accessibilityLabel(EffectText.name(effect))
        .accessibilityValue(EffectText.summary(effect))
        .accessibilityHint(String(localized: "Opens a preview to send it", bundle: .module))
        .accessibilityIdentifier("effect-\(effect.rawValue)")
    }

    private func title(_ item: Shelf) -> String {
        switch item {
        case .all: String(localized: "All", bundle: .module)
        case .featured: String(localized: "Featured", bundle: .module)
        case .favorites: String(localized: "Favorites", bundle: .module)
        case .recent: String(localized: "Recent", bundle: .module)
        case .category(let category): EffectText.category(category)
        case .collection(let id): EffectCatalog.collections.first { $0.id == id }.map(EffectText.collection) ?? id
        }
    }

    private func symbol(_ item: Shelf) -> String {
        switch item {
        case .all: "square.grid.2x2"
        case .featured: "sparkles"
        case .favorites: "star"
        case .recent: "clock"
        case .category(let category): EffectText.symbol(category)
        case .collection: "square.stack"
        }
    }

    private func identifier(_ item: Shelf) -> String {
        switch item {
        case .all: "all"
        case .featured: "featured"
        case .favorites: "favorites"
        case .recent: "recent"
        case .category(let category): category.rawValue
        case .collection(let id): "collection-\(id)"
        }
    }

    /// Sends at normal intensity with no message, then closes the panel so the reader sees it play.
    private func sendNow(_ effect: EffectID) {
        sending = true
        sendTapCount += 1
        Task {
            let sent = await model.interactive.sendEffect(effect)
            sending = false
            if sent { input.dismiss() }
        }
    }
}

/// Tactile press state for Express tiles; respects Reduce Motion.
private struct ExpressTileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
#endif
