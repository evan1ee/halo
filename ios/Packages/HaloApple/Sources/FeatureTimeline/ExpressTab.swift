#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The expression panel's Express tab: every effect in one place: a search bar holding the shelves (icons for
/// Featured, Favorites, Recent, the seven categories and collections for occasions; every effect while none is chosen) and a grid of effect icons. A tap opens the effect's live preview
/// (`EffectPicker`) to choose an intensity, add a message and send; a long press sends at once or toggles a favourite.
/// It offers only `EffectCatalog.offered` (the Halo FX v1.0 catalogue). Collections are only lists of registered effects (`EffectCatalog.offeredCollections`), never shows of their own.
/// The person's own Halo Emoji (`CustomEffectStore`) live on a Mine shelf of their own, never mixed into the catalogue's;
/// the panel's "+" (beside the tab pill) makes a new one.
struct ExpressTab: View {
    enum Shelf: Hashable {
        case all, mine, featured, favorites, recent
        case category(EffectCategory)
        case collection(String)
    }

    /// The effect whose preview is open.
    struct Choice: Identifiable {
        let effect: EffectID
        var id: String { effect.rawValue }
    }

    /// A sheet about the person's own Halo Emoji.
    enum CustomSheet: Identifiable {
        case create
        case edit(EffectID)
        case send(EffectID)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let id): "edit-\(id.rawValue)"
            case .send(let id): "send-\(id.rawValue)"
            }
        }
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    /// Set by the panel's "+"; this tab opens the creation sheet and clears it.
    @Binding var createRequested: Bool
    @State private var customSheet: CustomSheet?
    @State private var deleting: CustomEffect?
    @State private var search = ""
    @State private var shelf = Shelf.all
    @State private var choice: Choice?
    @State private var sending = false
    @State private var sendTapCount = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var preferences: PreferencesStore? { model.preferences }
    private var customStore: CustomEffectStore? { model.interactive.customEffects }
    private var mine: [CustomEffect] { customStore?.effects ?? [] }

    /// Own Halo Emoji on show: the Mine shelf, or those whose name or emoji match the search (above the catalogue's).
    private var customOnShow: [CustomEffect] {
        if searching {
            let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
            return mine.filter { [$0.name, $0.emoji].contains { $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
        }
        return current == .mine ? mine : []
    }

    private func known(_ raw: [String]) -> [EffectID] {
        raw.map(EffectID.init(rawValue:)).filter(EffectCatalog.isOffered)
    }

    private var favorites: [EffectID] { known(preferences?.favoriteEffects ?? []) }
    private var recents: [EffectID] { known(preferences?.recentEffects ?? []) }
    private var searching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var shelves: [Shelf] {
        var shelves: [Shelf] = mine.isEmpty ? [] : [.mine]
        shelves.append(.featured)
        if !favorites.isEmpty { shelves.append(.favorites) }
        if !recents.isEmpty { shelves.append(.recent) }
        return shelves + EffectCategory.allCases.map(Shelf.category) + EffectCatalog.offeredCollections.map { .collection($0.id) }
    }

    /// The shelf on show: the chosen one while it exists (Favorites empties when the last favourite goes), else every effect.
    /// All has no chip: it is what shows when no shelf is chosen.
    private var current: Shelf { shelves.contains(shelf) ? shelf : .all }

    private var effects: [EffectID] {
        if searching { return EffectText.search(search) }
        switch current {
        case .all: return EffectCatalog.offered
        case .mine: return []
        case .featured: return EffectCatalog.featured
        case .favorites: return favorites
        case .recent: return recents
        case .category(let category): return EffectCatalog.effects(in: category).map(\.id)
        case .collection(let id): return EffectCatalog.offeredCollections.first { $0.id == id }?.effects ?? []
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
                    if !customOnShow.isEmpty {
                        LazyVGrid(columns: columns, spacing: HaloSpacing.s) {
                            ForEach(customOnShow) { customTile($0) }
                        }
                    }
                    if effects.isEmpty, customOnShow.isEmpty {
                        Text(searching ? String(localized: "No effects found", bundle: .module)
                                       : String(localized: "Nothing here yet", bundle: .module))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, HaloSpacing.l)
                    } else if !effects.isEmpty {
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
        .sheet(item: $customSheet) { sheet in
            customSheetContent(sheet)
        }
        .alert(String(localized: "Delete \(deleting?.name ?? "")?", bundle: .module),
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(String(localized: "Delete", bundle: .module), role: .destructive) {
                if let deleting { try? customStore?.delete(deleting.id) }  // best-effort: a failed delete leaves the tile, which says so
                deleting = nil
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { deleting = nil }
        } message: {
            Text("Messages you already sent keep playing it.", bundle: .module)
        }
        .onChange(of: createRequested, initial: true) { _, requested in
            guard requested else { return }
            createRequested = false
            customSheet = .create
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
                Text(EffectCatalog.offeredCollections.first { $0.id == collection }?.emoji ?? "✨")  // l10n:exempt: emoji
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
        case .mine: String(localized: "Mine", bundle: .module)
        case .featured: String(localized: "Featured", bundle: .module)
        case .favorites: String(localized: "Favorites", bundle: .module)
        case .recent: String(localized: "Recent", bundle: .module)
        case .category(let category): EffectText.category(category)
        case .collection(let id): EffectCatalog.offeredCollections.first { $0.id == id }.map(EffectText.collection) ?? id
        }
    }

    private func symbol(_ item: Shelf) -> String {
        switch item {
        case .all: "square.grid.2x2"
        case .mine: "person.crop.circle"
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
        case .mine: "mine"
        case .featured: "featured"
        case .favorites: "favorites"
        case .recent: "recent"
        case .category(let category): category.rawValue
        case .collection(let id): "collection-\(id)"
        }
    }

    // MARK: Own Halo Emoji

    private func customTile(_ effect: CustomEffect) -> some View {
        Button {
            customSheet = .send(effect.id)
        } label: {
            Text(effect.emoji)
                .font(.largeTitle)
                .accessibilityHidden(true)
                .padding(.vertical, HaloSpacing.s)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(.rect)
        }
        .buttonStyle(ExpressTileButtonStyle())
        .disabled(sending)
        .contextMenu {
            Text(effect.name)
            Button(String(localized: "Send Now", bundle: .module), systemImage: "paperplane") { sendNow(effect) }
            Button(String(localized: "Edit", bundle: .module), systemImage: "slider.horizontal.3") { customSheet = .edit(effect.id) }
            Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) { deleting = effect }
        }
        .accessibilityLabel(effect.name)
        .accessibilityHint(String(localized: "Opens a preview to send it", bundle: .module))
        .accessibilityIdentifier("custom-effect-\(effect.id.rawValue)")
    }

    @ViewBuilder private func customSheetContent(_ sheet: CustomSheet) -> some View {
        if let customStore {
            switch sheet {
            case .create, .edit:
                let start: CustomEffectLibrarySheet.Route = if case .edit(let id) = sheet { .edit(id) } else { .new }
                CustomEffectLibrarySheet(store: customStore, preferences: preferences, start: start) { saved in
                    // A new or changed Halo Emoji shows where it lives, so it can be sent at once.
                    if customStore.effect(saved.id) != nil {
                        search = ""
                        shelf = .mine
                    }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            case .send(let id):
                if let effect = customStore.effect(id) {
                    CustomEffectSendSheet(model: model, effect: effect) { input.dismiss() }
                        .presentationDetents([.fraction(0.75)])
                }
            }
        }
    }

    private func sendNow(_ effect: CustomEffect) {
        sending = true
        sendTapCount += 1
        Task {
            let sent = await model.interactive.sendCustomEffect(effect)
            sending = false
            if sent { input.dismiss() }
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
