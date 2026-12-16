#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The expression panel's Express tab: every effect in one place: a search bar holding the shelves (icons for
/// Featured, Favorites, Recent, the seven categories and collections for occasions; every effect while none is chosen) and a grid of effect icons. A tap opens the effect's live preview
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

    private var preferences: PreferencesStore? { model.preferences }

    private static let allowedV1 = Set(EffectCatalog.haloEmojiV1)

    private func known(_ raw: [String]) -> [EffectID] {
        raw.map(EffectID.init(rawValue:)).filter { Self.allowedV1.contains($0) && EffectCatalog.descriptor($0) != nil }
    }

    private var favorites: [EffectID] { known(preferences?.favoriteEffects ?? []) }
    private var recents: [EffectID] { known(preferences?.recentEffects ?? []) }
    private var searching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var shelves: [Shelf] {
        var shelves: [Shelf] = [.featured]
        if !favorites.isEmpty { shelves.append(.favorites) }
        if !recents.isEmpty { shelves.append(.recent) }
        let categories = EffectCategory.allCases.filter { c in
            EffectCatalog.effects(in: c).contains { Self.allowedV1.contains($0.id) }
        }.map(Shelf.category)
        return shelves + categories
    }

    /// The shelf on show: the chosen one while it exists (Favorites empties when the last favourite goes), else every effect.
    /// All has no chip: it is what shows when no shelf is chosen.
    private var current: Shelf { shelves.contains(shelf) ? shelf : .all }

    private var effects: [EffectID] {
        if searching { return EffectText.search(search) }
        switch current {
        case .all: return EffectCatalog.haloEmojiV1
        case .featured: return [.fireAndIceFight, .emojiFight, .fireworks, .rocketLaunch, .heart, .mindBlown, .shieldUp, .crownRoyalty]
        case .favorites: return favorites
        case .recent: return recents
        case .category(let category): return EffectCatalog.effects(in: category).map(\.id).filter { Self.allowedV1.contains($0) }
        case .collection(let id): return (EffectCatalog.collections.first { $0.id == id }?.effects ?? []).filter { Self.allowedV1.contains($0) }
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 3 : 5)
    }

    var body: some View {
        VStack(spacing: HaloSpacing.xs) {
            PanelSearchField(text: $search, placeholder: String(localized: "Search effects", bundle: .module), identifier: "effect-search") {
                ForEach(shelves, id: \.self) { chip($0) }
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.top, HaloSpacing.s)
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
                .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sendTapCount)
        .sheet(item: $choice) { choice in
            EffectPicker(model: model, effect: choice.effect) { input.dismiss() }
                .presentationDetents([.fraction(0.75)])
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("express-tab")
    }

    // MARK: Parts

    /// A filter inside the search bar, its icon alone, named for VoiceOver. Tapping the chosen one again goes
    /// back to every effect.
    @ViewBuilder private func chip(_ item: Shelf) -> some View {
        let selected = item == current
        let id = "express-shelf-\(identifier(item))"
        let choose = { shelf = selected ? .all : item }
        switch item {
        case .collection(let collection):
            PanelSearchFilter(title(item), selected: selected, identifier: id, action: choose) {
                Text(EffectCatalog.collections.first { $0.id == collection }?.emoji ?? "✨")  // l10n:exempt: emoji
            }
        default:
            PanelSearchFilter(title(item), systemImage: symbol(item), selected: selected, identifier: id, action: choose)
        }
    }

    private func tile(_ effect: EffectID) -> some View {
        let favorite = preferences?.favoriteEffects.contains(effect.rawValue) ?? false
        return Button {
            choice = Choice(effect: effect)
        } label: {
            // The icon alone; the name is in the preview, the long-press menu and VoiceOver.
            Text(EffectText.emoji(effect))
                .font(.largeTitle)
                .accessibilityHidden(true)
                .padding(.vertical, HaloSpacing.s)
                .frame(maxWidth: .infinity, minHeight: 56)  // no tile behind it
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
