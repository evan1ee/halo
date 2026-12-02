#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The effect preview (Halo Effects Engine D158, Express D159): opened from an Express tile, it plays the effect silently and
/// in a loop at the chosen intensity, says what it is, offers its neighbours in the same category to switch to, an optional
/// message (≤ 200 characters, M23-5), a favourite star, and Send. Text is typed here, in a sheet, never in the attachment
/// panel, which sits where the keyboard goes.
struct EffectPicker: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: EffectID
    @State private var intensity = EffectIntensity.normal
    @State private var text = ""
    @State private var sending = false
    /// Bumped each time the preview ends, so it loops with a new seed.
    @State private var previewRun = 0
    @FocusState private var editing: Bool

    init(model: TimelineViewModel, effect: EffectID, onSent: @escaping () -> Void) {
        self.model = model
        self.onSent = onSent
        _selection = State(initialValue: effect)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { trimmed.count <= EffectModule.maximumTextLength }
    private var preferences: PreferencesStore? { model.preferences }

    /// The chosen effect's category, to browse without going back to the panel.
    private var related: [EffectID] {
        guard let category = EffectCatalog.descriptor(selection)?.category else { return [] }
        return EffectCatalog.effects(in: category).map(\.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    preview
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
            .accessibilityIdentifier("effect-picker")
            .navigationTitle(EffectText.name(selection))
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
        .frame(height: 260)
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
