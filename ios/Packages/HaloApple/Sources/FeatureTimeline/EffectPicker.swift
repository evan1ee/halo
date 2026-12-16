#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The effect preview: opened from an Express tile, it plays the effect silently and
/// in a loop at the chosen intensity, says what it is, offers its neighbours in the same category to switch to, an optional
/// short message (≤ 30 characters so element-formed letters stay legible; wire decoding keeps 200 for compatibility), a
/// favourite star, and Send. Text is typed here, in a sheet, never in the attachment panel, which sits where the keyboard goes.
struct EffectPicker: View {
    /// UI cap for element-formed text in the composer.
    static let maximumMessageLength = 30
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: EffectID
    @State private var intensity = EffectIntensity.normal
    @State private var text = ""
    @State private var sending = false
    /// Bumped each time the preview ends, so it loops with a new seed.
    @State private var previewRun = 0
    /// Debounced text handed to `EffectPlayer` so typing doesn't restart the particle show on every keystroke.
    @State private var previewMessage: String?
    @FocusState private var editing: Bool

    init(model: TimelineViewModel, effect: EffectID, onSent: @escaping () -> Void) {
        self.model = model
        self.onSent = onSent
        _selection = State(initialValue: effect)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { trimmed.count <= Self.maximumMessageLength }
    private var preferences: PreferencesStore? { model.preferences }

    /// The chosen effect's category, to browse without going back to the panel.
    private var related: [EffectID] {
        guard let category = EffectCatalog.descriptor(selection)?.category else { return [] }
        let allowed = Set(EffectCatalog.haloEmojiV1)
        return EffectCatalog.effects(in: category).map(\.id).filter { allowed.contains($0) }
    }

    private var activePreviewID: String {
        "\(selection.rawValue)-\(intensity.rawValue)-\(previewMessage ?? "")-\(previewRun)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !dynamicTypeSize.isAccessibilitySize {
                    preview
                        .padding(.horizontal, HaloSpacing.l)
                        .padding(.top, HaloSpacing.xs)
                        .padding(.bottom, HaloSpacing.s)
                        .onTapGesture { editing = false }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: HaloSpacing.l) {
                        if dynamicTypeSize.isAccessibilitySize { preview }
                        Text(EffectText.summary(selection))
                            .font(HaloTypography.body)
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityIdentifier("effect-summary")
                        Picker(String(localized: "Intensity", bundle: .module), selection: $intensity) {
                            ForEach(EffectIntensity.allCases, id: \.self) { level in
                                Text(EffectText.intensity(level)).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("effect-intensity")
                        message
                        if related.count > 1 { relatedStrip }
                        if let error = model.interactive.sendError {
                            Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                        }
                    }
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.vertical, HaloSpacing.m)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .accessibilityIdentifier("effect-picker")
            .navigationTitle(EffectText.name(selection))
            .navigationBarTitleDisplayMode(.inline)
            .task(id: trimmed) {
                if trimmed.isEmpty {
                    previewMessage = nil
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                previewMessage = String(trimmed.prefix(Self.maximumMessageLength))
            }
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
                VStack(spacing: HaloSpacing.s) {
                    Text(EffectText.emoji(selection))
                        .font(.largeTitle)
                        .scaleEffect(1.6)
                        .accessibilityHidden(true)
                    if let previewMessage, !previewMessage.isEmpty {
                        Text(previewMessage)
                            .font(HaloTypography.headline)
                            .foregroundStyle(HaloColor.mediaOverlayForeground)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, HaloSpacing.m)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let haloEmojiID = HaloEmojiRecipeLibrary.resolvedHaloEmojiID(for: selection.rawValue) {
                let runID = activePreviewID
                HaloEmojiRecipePlayerView(
                    source: .catalogue(id: haloEmojiID),
                    seed: UInt64(previewRun) &* 0x9E37_79B9 &+ 1,
                    intensityRaw: intensity.rawValue,
                    message: previewMessage,
                    sound: false,
                    haptics: false
                ) {
                    if activePreviewID == runID { previewRun += 1 }
                }
                .id(runID)
            } else {
                let runID = activePreviewID
                EffectPlayer(effect: selection.rawValue, seed: UInt64(previewRun) &* 0x9E37_79B9 &+ 1, intensity: intensity.player,
                             message: previewMessage, sound: false, haptics: false) {
                    // Ignore cancellations triggered when switching effects, intensity, or typing new message text.
                    if activePreviewID == runID { previewRun += 1 }
                }
                .id(runID)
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
        .frame(maxWidth: .infinity)
        .frame(height: editing ? 196 : 250)
        .clipShape(RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: editing)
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
                Text("\(trimmed.count) of \(Self.maximumMessageLength)", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(isValid ? HaloColor.textSecondary : HaloColor.danger)
                    .accessibilityIdentifier("effect-text-count")
            }
        }
    }

    private var relatedStrip: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            if let category = EffectCatalog.descriptor(selection)?.category {
                Text(EffectText.category(category))
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
            ScrollView(.horizontal) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(related, id: \.self) { tile($0) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func tile(_ effect: EffectID) -> some View {
        let selected = effect == selection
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
            }
            .padding(.vertical, HaloSpacing.s)
            .padding(.horizontal, HaloSpacing.s)
            .frame(minWidth: 78, minHeight: 62)
            .background(selected ? HaloColor.accent.opacity(0.14) : HaloColor.bgSecondary,
                        in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                    .strokeBorder(selected ? HaloColor.accent : .clear, lineWidth: 1.5)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
