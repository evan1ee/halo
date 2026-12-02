#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The effect picker (Halo Effects Engine, D158): every effect by category, with favourites and recently used on top, a live
/// silent preview of the chosen one at the chosen intensity, an optional message (≤ 200 characters, M23-5), and Send.
/// Text is typed here, in a sheet, never in the attachment panel, which sits where the keyboard goes.
struct EffectPicker: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: EffectID
    @State private var intensity = EffectIntensity.normal
    @State private var text = ""
    @State private var sending = false
    /// Bumped each time the preview ends, so it loops with a new seed.
    @State private var previewRun = 0
    @FocusState private var editing: Bool

    init(model: TimelineViewModel, onSent: @escaping () -> Void) {
        self.model = model
        self.onSent = onSent
        let recent = model.preferences?.recentEffects.map(EffectID.init(rawValue:)).first { EffectCatalog.descriptor($0) != nil }
        _selection = State(initialValue: recent ?? .celebration)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { trimmed.count <= EffectModule.maximumTextLength }
    private var preferences: PreferencesStore? { model.preferences }

    private func known(_ raw: [String]) -> [EffectID] {
        raw.map(EffectID.init(rawValue:)).filter { EffectCatalog.descriptor($0) != nil }
    }

    private var favorites: [EffectID] { known(preferences?.favoriteEffects ?? []) }
    private var recents: [EffectID] { known(preferences?.recentEffects ?? []) }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 2 : 4)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    preview
                    Picker(String(localized: "Intensity", bundle: .module), selection: $intensity) {
                        ForEach(EffectIntensity.allCases, id: \.self) { level in
                            Text(EffectText.intensity(level)).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("effect-intensity")
                    message
                    if !favorites.isEmpty { section(String(localized: "Favorites", bundle: .module), favorites) }
                    if !recents.isEmpty { section(String(localized: "Recently Used", bundle: .module), recents) }
                    ForEach(EffectCategory.allCases, id: \.self) { category in
                        section(EffectText.category(category), EffectCatalog.effects(in: category).map(\.id))
                    }
                    if let error = model.interactive.sendError {
                        Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                    }
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.vertical, HaloSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("effect-picker")
            .navigationTitle(String(localized: "Effects", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) { send() }
                        .disabled(!isValid || sending)
                        .accessibilityIdentifier("effect-send")
                }
            }
        }
    }

    // MARK: Parts

    /// The chosen effect playing silently on a night sky, looping; its emoji alone with Reduce Motion.
    private var preview: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.16), Color(red: 0.12, green: 0.1, blue: 0.24)],
                           startPoint: .top, endPoint: .bottom)
            if reduceMotion {
                Text(EffectText.emoji(selection))
                    .font(.largeTitle)
                    .scaleEffect(1.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            } else {
                EffectPlayer(effect: selection.rawValue, seed: UInt64(previewRun) &* 0x9E37_79B9 &+ 1, intensity: intensity.player,
                             sound: false, haptics: false) { previewRun += 1 }
                    .id("\(selection.rawValue)-\(intensity.rawValue)-\(previewRun)")
            }
            HStack {
                Text("\(EffectText.emoji(selection)) \(EffectText.name(selection))")
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                Spacer()
                if let preferences {
                    let favorite = preferences.favoriteEffects.contains(selection.rawValue)
                    Button {
                        preferences.setFavoriteEffect(selection.rawValue, !favorite)
                    } label: {
                        Image(systemName: favorite ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(favorite ? HaloColor.warning : HaloColor.mediaOverlayForeground)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(favorite ? String(localized: "Remove from Favorites", bundle: .module)
                                                 : String(localized: "Add to Favorites", bundle: .module))
                    .accessibilityIdentifier("effect-favorite")
                }
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.xs)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("effect-preview")
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            TextField(String(localized: "Add a message (optional)", bundle: .module), text: $text, axis: .vertical)
                .lineLimit(1...4)
                .focused($editing)
                .padding(HaloSpacing.s)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .accessibilityIdentifier("effect-text")
            if !trimmed.isEmpty {
                Text("\(trimmed.count) of \(EffectModule.maximumTextLength)", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(isValid ? HaloColor.textSecondary : HaloColor.danger)
                    .accessibilityIdentifier("effect-text-count")
            }
        }
    }

    private func section(_ title: String, _ effects: [EffectID]) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Text(title)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: HaloSpacing.s) {
                ForEach(effects, id: \.self) { tile($0) }
            }
        }
    }

    private func tile(_ effect: EffectID) -> some View {
        let selected = effect == selection
        let favorite = preferences?.favoriteEffects.contains(effect.rawValue) ?? false
        return Button {
            selection = effect
            previewRun = 0
        } label: {
            VStack(spacing: HaloSpacing.xxs) {
                Text(EffectText.emoji(effect)).font(.title2)
                Text(EffectText.name(effect))
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(selected ? HaloColor.accent : HaloColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, HaloSpacing.s)
            .padding(.horizontal, HaloSpacing.xxs)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(selected ? HaloColor.accent.opacity(0.14) : HaloColor.bgSecondary,
                        in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                    .strokeBorder(selected ? HaloColor.accent : .clear, lineWidth: 1.5)
            }
            .overlay(alignment: .topTrailing) {
                if favorite {
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(HaloColor.warning).padding(5).accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let preferences {
                Button(favorite ? String(localized: "Remove from Favorites", bundle: .module) : String(localized: "Add to Favorites", bundle: .module),
                       systemImage: favorite ? "star.slash" : "star") {
                    preferences.setFavoriteEffect(effect.rawValue, !favorite)
                }
            }
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("effect-choice-\(effect.rawValue)")
    }

    private func send() {
        sending = true
        editing = false
        let effect = selection, level = intensity, message = trimmed.isEmpty ? nil : trimmed
        Task {
            if await model.interactive.sendEffect(effect, text: message, intensity: level) {
                dismiss()
                onSent()
            }
            sending = false
        }
    }
}
#endif
