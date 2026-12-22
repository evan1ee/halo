#if canImport(SwiftUI) && canImport(UIKit)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFX
import HaloFoundation
import SwiftUI

// MARK: - Library sheet

/// The person's own Halo Emoji, opened from the Express panel's "+": straight into a new recipe, with the library one step
/// back to edit or delete what was made before. Everything here plays through the same engine and recipe format as the
/// catalogue (halo-emoji Schema 5); nothing is a second effect system.
struct CustomEffectLibrarySheet: View {
    enum Route: Hashable {
        case new
        case edit(EffectID)
    }

    let store: CustomEffectStore
    let preferences: PreferencesStore?
    /// Called after a save that should close the sheet (a creation from "+", or an edit from the keyboard).
    let onSaved: (CustomEffect) -> Void
    @State private var path: [Route]
    @State private var deleteError: String?
    @Environment(\.dismiss) private var dismiss

    init(store: CustomEffectStore, preferences: PreferencesStore?, start: Route?, onSaved: @escaping (CustomEffect) -> Void) {
        self.store = store
        self.preferences = preferences
        self.onSaved = onSaved
        _path = State(initialValue: start.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle(String(localized: "My Halo Emoji", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Done", bundle: .module)) { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "New Halo Emoji", bundle: .module), systemImage: "plus") { path.append(.new) }
                            .accessibilityIdentifier("custom-effect-new")
                    }
                }
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .new:
                        CustomEffectEditor(store: store, editing: nil, preferences: preferences) { saved($0, route: route) }
                    case .edit(let id):
                        if let effect = store.effect(id) {
                            CustomEffectEditor(store: store, editing: effect, preferences: preferences) { saved($0, route: route) }
                        } else {
                            ContentUnavailableView(String(localized: "This Halo Emoji was deleted", bundle: .module), systemImage: "trash")
                        }
                    }
                }
        }
        .accessibilityIdentifier("custom-effect-library")
    }

    /// A save closes the sheet when the editor was where it opened, so the new emoji shows in Mine at once; an edit reached
    /// from the list goes back to the list.
    private func saved(_ effect: CustomEffect, route: Route) {
        if path.count == 1, path.first == route, startedHere {
            onSaved(effect)
            dismiss()
        } else {
            path.removeAll()
        }
    }

    /// Whether the sheet opened on an editor (from "+" or a tile's Edit), rather than on the list.
    @State private var startedHere = true

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ContentUnavailableView {
                Label(String(localized: "Couldn't Load Your Halo Emoji", bundle: .module), systemImage: "exclamationmark.triangle")
            } description: {
                Text("They're still on this device. Try again in a moment.", bundle: .module)
            } actions: {
                Button(String(localized: "Try Again", bundle: .module)) { store.load() }
            }
        case .ready where store.effects.isEmpty:
            ContentUnavailableView {
                Label(String(localized: "No Halo Emoji Yet", bundle: .module), systemImage: "wand.and.stars")
            } description: {
                Text("Write a recipe and it appears under Mine in Express.", bundle: .module)
            } actions: {
                Button(String(localized: "Create Halo Emoji", bundle: .module)) { path.append(.new) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("custom-effect-empty-create")
            }
            .onAppear { if path.isEmpty { startedHere = false } }
        case .ready:
            List {
                Section {
                    ForEach(store.effects) { effect in
                        NavigationLink(value: Route.edit(effect.id)) { row(effect) }
                            .accessibilityIdentifier("custom-effect-row-\(effect.id.rawValue)")
                    }
                    .onDelete { offsets in
                        for effect in offsets.map({ store.effects[$0] }) { delete(effect) }
                    }
                } footer: {
                    Text("Kept on this device. Each one appears under Mine in Express and plays the same for everyone you send it to.", bundle: .module)
                }
                if let deleteError {
                    Text(deleteError).foregroundStyle(HaloColor.danger).accessibilityIdentifier("custom-effect-delete-error")
                }
            }
            .onAppear { if path.isEmpty { startedHere = false } }
        }
    }

    private func row(_ effect: CustomEffect) -> some View {
        HStack(spacing: HaloSpacing.m) {
            Text(effect.emoji).font(.largeTitle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(effect.name).font(HaloTypography.bodyEmphasis)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func delete(_ effect: CustomEffect) {
        do {
            try store.delete(effect.id)
            deleteError = nil
        } catch {
            deleteError = HaloErrorCopy.message(for: error)
        }
    }
}

// MARK: - Editor

/// Makes or changes one Halo Emoji by editing its Schema 5 recipe. The preview plays exactly what will be saved and sent,
/// and Save is only offered once this device's engine says the recipe plays.
struct CustomEffectEditor: View {
    let store: CustomEffectStore
    let editing: CustomEffect?
    let preferences: PreferencesStore?
    let onSaved: (CustomEffect) -> Void

    @State private var script: String
    /// The recipe the preview plays: what Save would store, nil while the script can't make one.
    @State private var draft: String?
    @State private var engineProblems: [String] = []
    @State private var scriptProblem: String?
    @State private var saveError: String?
    @State private var soundRun = 0
    @State private var confirmingDelete = false
    @State private var engine = HaloFXEngine(library: .haloEmoji)
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(store: CustomEffectStore, editing: CustomEffect?, preferences: PreferencesStore?, onSaved: @escaping (CustomEffect) -> Void) {
        self.store = store
        self.editing = editing
        self.preferences = preferences
        self.onSaved = onSaved
        _script = State(initialValue: editing.map { CustomEffectScript.pretty($0.recipe) } ?? CustomEffectScript.starter)
    }

    private var canSave: Bool { scriptProblem == nil && draft != nil && engineProblems.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                preview.padding(.horizontal, HaloSpacing.l).padding(.vertical, HaloSpacing.s)
            }
            Form {
                if dynamicTypeSize.isAccessibilitySize { Section { preview } }
                scriptSection
                statusSection
                if let editing {
                    Section {
                        Button(String(localized: "Delete Halo Emoji", bundle: .module), role: .destructive) { confirmingDelete = true }
                            .accessibilityIdentifier("custom-effect-delete")
                    }
                    .alert(String(localized: "Delete \(editing.name)?", bundle: .module), isPresented: $confirmingDelete) {
                        Button(String(localized: "Delete", bundle: .module), role: .destructive) { delete(editing) }
                        Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                    } message: {
                        Text("Messages you already sent keep playing it.", bundle: .module)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle(editing == nil ? String(localized: "New Halo Emoji", bundle: .module) : editing?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Save", bundle: .module)) { save() }
                    .disabled(!canSave)
                    .accessibilityIdentifier("custom-effect-save")
            }
        }
        .task(id: script) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            rebuildDraft()
        }
        .accessibilityIdentifier("custom-effect-editor")
    }

    // MARK: Preview

    private var preview: some View {
        CustomEffectPreview(recipe: draft, fallbackEmoji: CustomEffect.summary(ofRecipe: script).emoji ?? "✨",  // l10n:exempt: emoji
                            soundRun: soundRun, sensory: preferences?.effectSensory ?? EffectSensoryPreferences())
            .frame(height: 200)
            .overlay(alignment: .bottomTrailing) {
                Button {
                    soundRun += 1
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(draft == nil)
                .padding(HaloSpacing.xs)
                .accessibilityLabel(String(localized: "Play with Sound and Haptics", bundle: .module))
                .accessibilityIdentifier("custom-effect-play")
            }
    }

    // MARK: Recipe

    private var scriptSection: some View {
        Section {
            TextEditor(text: $script)
                .font(HaloTypography.codeMeta)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(minHeight: 260)
                .accessibilityLabel(String(localized: "Recipe", bundle: .module))
                .accessibilityIdentifier("custom-effect-script")
        } header: {
            Text("Recipe", bundle: .module)
        } footer: {
            Text("Halo Emoji recipe as JSON (Schema 5). Halo sets the id, revision and author when you save.", bundle: .module)
        }
    }

    // MARK: Status

    @ViewBuilder private var statusSection: some View {
        let problems = (scriptProblem.map { [$0] } ?? []) + engineProblems.prefix(4)
        if !problems.isEmpty || saveError != nil {
            Section {
                ForEach(Array(problems.enumerated()), id: \.offset) { _, problem in
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                }
                if let saveError {
                    Text(saveError).font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                }
            } header: {
                Text("Can't Play Yet", bundle: .module)
            }
            .accessibilityIdentifier("custom-effect-problems")
        }
    }

    // MARK: Actions

    /// Builds the recipe Save would store and asks this device's engine whether it plays (the same check every recipient's
    /// client makes before playing it).
    private func rebuildDraft() {
        scriptProblem = nil
        do {
            let recipe = try store.draftRecipe(script: script, editing: editing?.id)
            engineProblems = engine.validate(Data(recipe.utf8)).problems
            draft = recipe
        } catch {
            draft = nil
            engineProblems = []
            scriptProblem = CustomEffectText.scriptProblem(CustomEffectScript.problem(of: error))
        }
    }

    private func save() {
        rebuildDraft()
        guard canSave else { return }
        do {
            let saved = try store.save(script: script, editing: editing?.id)
            saveError = nil
            onSaved(saved)
        } catch {
            saveError = HaloErrorCopy.message(for: error)
        }
    }

    private func delete(_ effect: CustomEffect) {
        do {
            try store.delete(effect.id)
            onSaved(effect)
        } catch {
            saveError = HaloErrorCopy.message(for: error)
        }
    }
}

// MARK: - Preview

/// Plays a recipe silently and in a loop on a night sky, as the catalogue preview does; the speaker button plays it once
/// with the reader's own sound and haptic settings (off stays off). Reduce Motion is the engine's to honour.
struct CustomEffectPreview: View {
    let recipe: String?
    let fallbackEmoji: String
    var intensity: HaloDomain.EffectIntensity = .normal
    var message: String?
    let soundRun: Int
    let sensory: EffectSensoryPreferences

    @State private var engine = HaloFXEngine(library: .haloEmoji)
    @State private var surface = HaloFXSurface()
    @State private var playedSoundRun = 0

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.16), Color(red: 0.12, green: 0.1, blue: 0.24)],
                           startPoint: .top, endPoint: .bottom)
            if recipe == nil {
                Text(fallbackEmoji).font(.largeTitle).scaleEffect(1.6).opacity(0.6).accessibilityHidden(true)
            }
            HaloFXSurfaceView(surface).allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .task(id: "\(recipe ?? "")|\(intensity.rawValue)|\(message ?? "")|\(soundRun)") {
            engine.stop()
            guard let recipe else { return }
            if soundRun != playedSoundRun {
                playedSoundRun = soundRun
                let handle = engine.playRecipe(HaloFXRecipe(json: recipe),
                                               options: PlayOptions(intensity: intensity.player, message: message, preferences: sensory),
                                               in: surface)
                await handle.finished()
                guard !Task.isCancelled else { return }
            }
            engine.preview(.recipe(HaloFXRecipe(json: recipe)),
                           options: PreviewOptions(intensity: intensity.player, message: message, loops: true, visual: sensory.visual),
                           in: surface)
        }
        .onDisappear { engine.stop() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Preview", bundle: .module))
        .accessibilityIdentifier("custom-effect-preview")
    }
}

// MARK: - Send sheet

/// Sending one of the person's own Halo Emoji: its preview, an intensity, an optional short message and Send. Each send
/// draws its own seed in `InteractiveMessageCoordinator`, so two sends are two takes, each the same on every device.
struct CustomEffectSendSheet: View {
    let model: TimelineViewModel
    let effect: CustomEffect
    let onSent: () -> Void
    @State private var intensity = HaloDomain.EffectIntensity.normal
    @State private var text = ""
    @State private var previewMessage: String?
    @State private var sending = false
    @Environment(\.dismiss) private var dismiss

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { trimmed.count <= EffectPicker.maximumMessageLength }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    CustomEffectPreview(recipe: effect.recipe, fallbackEmoji: effect.emoji, intensity: intensity, message: previewMessage,
                                        soundRun: 0, sensory: model.preferences?.effectSensory ?? EffectSensoryPreferences())
                        .frame(height: 230)
                    Picker(String(localized: "Intensity", bundle: .module), selection: $intensity) {
                        ForEach(HaloDomain.EffectIntensity.allCases, id: \.self) { Text(EffectText.intensity($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField(String(localized: "Add a message (optional)", bundle: .module), text: $text, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(HaloSpacing.s)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .accessibilityIdentifier("custom-effect-send-text")
                    if !trimmed.isEmpty {
                        Text("\(trimmed.count) of \(EffectPicker.maximumMessageLength)", bundle: .module)
                            .font(HaloTypography.meta)
                            .foregroundStyle(isValid ? HaloColor.textSecondary : HaloColor.danger)
                    }
                    if let error = model.interactive.sendError {
                        Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                    }
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.vertical, HaloSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("\(effect.emoji) \(effect.name)")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: trimmed) {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                previewMessage = trimmed.isEmpty ? nil : String(trimmed.prefix(EffectPicker.maximumMessageLength))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) { send() }
                        .disabled(!isValid || sending)
                        .accessibilityIdentifier("custom-effect-send")
                }
            }
        }
        .accessibilityIdentifier("custom-effect-send-sheet")
    }

    private func send() {
        sending = true
        let message = trimmed.isEmpty ? nil : trimmed
        Task {
            if await model.interactive.sendCustomEffect(effect, text: message, intensity: intensity) {
                dismiss()
                onSent()
            }
            sending = false
        }
    }
}

// MARK: - Words

enum CustomEffectText {
    /// Why a recipe can't be read, in words; engine problems are shown as the engine words them.
    static func scriptProblem(_ problem: CustomEffectScript.Problem) -> String {
        switch problem {
        case .name: String(localized: "Give it a name in meta.name.", bundle: .module)
        case .emoji: String(localized: "The first character needs one emoji.", bundle: .module)
        case .tooLarge: String(localized: "Too large to send: keep it under 32 KB.", bundle: .module)
        case .json: String(localized: "This isn't valid JSON.", bundle: .module)
        }
    }
}
#endif
