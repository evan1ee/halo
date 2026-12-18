#if canImport(SwiftUI) && canImport(UIKit)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFX
import HaloFXArchive
import HaloFoundation
import SwiftUI
import UIKit

// MARK: - Library sheet

/// The person's own Halo Emoji, opened from the Express panel's "+": straight into a new design, with the library one step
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
                Text("Pick an emoji, how it moves, its sparkle, sound and haptic. It appears under Mine in Express.", bundle: .module)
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
                Text(effect.design == nil ? String(localized: "Recipe", bundle: .module) : String(localized: "Designer", bundle: .module))
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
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

/// Makes or changes one Halo Emoji. The Designer writes a Schema 5 recipe from a short form; EffectScript edits that
/// recipe as JSON for everything the form doesn't offer. Either way the preview plays exactly what will be saved and sent,
/// and Save is only offered once this device's engine says the recipe plays.
struct CustomEffectEditor: View {
    enum Mode: Hashable { case designer, script }

    let store: CustomEffectStore
    let editing: CustomEffect?
    let preferences: PreferencesStore?
    let onSaved: (CustomEffect) -> Void

    @State private var mode: Mode
    @State private var design: CustomEffectDesign
    @State private var script: String
    /// The recipe the preview plays: what Save would store, nil while the form or script can't make one.
    @State private var draft: String?
    @State private var engineProblems: [String] = []
    @State private var scriptProblem: String?
    @State private var saveError: String?
    @State private var soundRun = 0
    @State private var confirmingDelete = false
    @State private var engine = HaloFXEngine(library: .haloEmojiWithArchive)
    @FocusState private var focused: Field?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum Field: Hashable { case emoji, name, script }

    static let suggestedEmoji = ["🤩", "🥳", "😎", "🔥", "💖", "🚀", "🌈", "⭐️", "🍀", "👻", "🦄", "🎸"]  // l10n:exempt: emoji

    init(store: CustomEffectStore, editing: CustomEffect?, preferences: PreferencesStore?, onSaved: @escaping (CustomEffect) -> Void) {
        self.store = store
        self.editing = editing
        self.preferences = preferences
        self.onSaved = onSaved
        let design = editing?.design ?? CustomEffectDesign(name: "")
        _design = State(initialValue: design)
        _mode = State(initialValue: editing != nil && editing?.design == nil ? .script : .designer)
        _script = State(initialValue: editing.map { CustomEffectScript.pretty($0.recipe) } ?? "")
    }

    private var designProblems: [CustomEffectDesign.Problem] { design.problems }

    private var canSave: Bool {
        switch mode {
        case .designer: designProblems.isEmpty && draft != nil && engineProblems.isEmpty
        case .script: scriptProblem == nil && draft != nil && engineProblems.isEmpty
        }
    }

    /// Changes that should rebuild the preview, debounced so typing doesn't restart the show on every keystroke.
    private var draftKey: String {
        switch mode {
        case .designer: "d|\((try? CustomEffectDesign.encodeForKey(design)) ?? "")"
        case .script: "s|\(script)"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                preview.padding(.horizontal, HaloSpacing.l).padding(.vertical, HaloSpacing.s)
            }
            Form {
                if dynamicTypeSize.isAccessibilitySize { Section { preview } }
                Section {
                    Picker(String(localized: "Editor", bundle: .module), selection: $mode) {
                        Text("Designer", bundle: .module).tag(Mode.designer)
                        Text("Recipe", bundle: .module).tag(Mode.script)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("custom-effect-mode")
                }
                switch mode {
                case .designer: designerSections
                case .script: scriptSection
                }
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
        .onChange(of: mode) { old, new in
            // Moving to EffectScript starts from what the Designer makes, so the JSON is a continuation, not a blank page.
            if old == .designer, new == .script, let draft { script = CustomEffectScript.pretty(draft) }
        }
        .task(id: draftKey) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            rebuildDraft()
        }
        .accessibilityIdentifier("custom-effect-editor")
    }

    // MARK: Preview

    private var preview: some View {
        CustomEffectPreview(recipe: draft, fallbackEmoji: CustomEffect.isSingleEmoji(design.emoji) ? design.emoji : "✨",  // l10n:exempt: emoji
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

    // MARK: Designer

    @ViewBuilder private var designerSections: some View {
        Section {
            HStack(spacing: HaloSpacing.m) {
                TextField(String(localized: "Emoji", bundle: .module), text: $design.emoji)
                    .font(.largeTitle)
                    .multilineTextAlignment(.center)
                    .frame(width: 64)
                    .focused($focused, equals: .emoji)
                    .onChange(of: design.emoji) { _, new in
                        // Keep the last emoji typed: the field holds one character, like the recipe's.
                        if new.count > 1, let last = new.last { design.emoji = String(last) }
                    }
                    .accessibilityLabel(String(localized: "Emoji", bundle: .module))
                    .accessibilityIdentifier("custom-effect-emoji")
                TextField(String(localized: "Name", bundle: .module), text: $design.name)
                    .focused($focused, equals: .name)
                    .submitLabel(.done)
                    .accessibilityIdentifier("custom-effect-name")
            }
            ScrollView(.horizontal) {
                HStack(spacing: HaloSpacing.xs) {
                    ForEach(Self.suggestedEmoji, id: \.self) { emoji in
                        Button(emoji) { design.emoji = emoji }
                            .font(.title2)
                            .frame(minWidth: 44, minHeight: 44)
                            .buttonStyle(.plain)
                            .accessibilityLabel(emoji)
                    }
                }
            }
            .scrollIndicators(.hidden)
        } header: {
            Text("Identity", bundle: .module)
        } footer: {
            if designProblems.contains(.emoji) {
                Text("Use one emoji.", bundle: .module).foregroundStyle(HaloColor.danger)
            } else if designProblems.contains(.name), !design.name.isEmpty {
                Text("Up to \(CustomEffect.maximumNameLength) characters.", bundle: .module).foregroundStyle(HaloColor.danger)
            }
        }

        Section(String(localized: "Performance", bundle: .module)) {
            Picker(String(localized: "Entrance", bundle: .module), selection: $design.entrance) {
                ForEach(CustomEffectDesign.Entrance.allCases, id: \.self) { Text(CustomEffectText.entrance($0)).tag($0) }
            }
            Picker(String(localized: "Motion", bundle: .module), selection: $design.motion) {
                ForEach(CustomEffectDesign.Motion.allCases, id: \.self) { Text(CustomEffectText.motion($0)).tag($0) }
            }
            .accessibilityIdentifier("custom-effect-motion")
            Picker(String(localized: "Expression", bundle: .module), selection: $design.mood) {
                Text("None", bundle: .module).tag(CustomEffectDesign.Mood?.none)
                ForEach(CustomEffectDesign.Mood.allCases, id: \.self) { Text(CustomEffectText.mood($0)).tag(Optional($0)) }
            }
            Picker(String(localized: "Length", bundle: .module), selection: $design.length) {
                ForEach(CustomEffectDesign.Length.allCases, id: \.self) { Text(CustomEffectText.length($0)).tag($0) }
            }
            .pickerStyle(.segmented)
        }

        Section {
            particleGrid
            ColorPicker(String(localized: "Main Colour", bundle: .module), selection: colorBinding(0), supportsOpacity: false)
            ColorPicker(String(localized: "Second Colour", bundle: .module), selection: colorBinding(1), supportsOpacity: false)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text("Strength", bundle: .module)
                Slider(value: $design.strength, in: 0.2...1)
                    .accessibilityLabel(String(localized: "Strength", bundle: .module))
                    .accessibilityIdentifier("custom-effect-strength")
            }
        } header: {
            Text("Particles and Light", bundle: .module)
        } footer: {
            if designProblems.contains(.nothingToPlay) {
                Text("Add a motion, an expression or a particle.", bundle: .module).foregroundStyle(HaloColor.danger)
            }
        }

        Section {
            Picker(String(localized: "Sound", bundle: .module), selection: $design.sound) {
                Text("None", bundle: .module).tag(CustomEffectDesign.Sound?.none)
                ForEach(CustomEffectDesign.Sound.allCases, id: \.self) { Text(CustomEffectText.sound($0)).tag(Optional($0)) }
            }
            .accessibilityIdentifier("custom-effect-sound")
            Picker(String(localized: "Haptic", bundle: .module), selection: $design.haptic) {
                Text("None", bundle: .module).tag(CustomEffectDesign.Haptic?.none)
                ForEach(CustomEffectDesign.Haptic.allCases, id: \.self) { Text(CustomEffectText.haptic($0)).tag(Optional($0)) }
            }
            .accessibilityIdentifier("custom-effect-haptic")
        } header: {
            Text("Sound and Haptics", bundle: .module)
        } footer: {
            Text("They play on the beat for people whose effect sound and haptics are on.", bundle: .module)
        }
    }

    private var particleGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 150 : 96), spacing: HaloSpacing.s)],
                  spacing: HaloSpacing.s) {
            ForEach(CustomEffectDesign.Particle.allCases, id: \.self) { particle in
                let on = design.particles.contains(particle)
                Button {
                    if on { design.particles.removeAll { $0 == particle } } else { design.particles.append(particle) }
                } label: {
                    Label(CustomEffectText.particle(particle), systemImage: CustomEffectText.symbol(particle))
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(on ? HaloColor.accent : HaloColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? HaloColor.accent.opacity(0.14) : HaloColor.bgSecondary,
                                    in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                .strokeBorder(on ? HaloColor.accent : .clear, lineWidth: 1.5)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("custom-effect-particle-\(particle.rawValue)")
            }
        }
        .padding(.vertical, HaloSpacing.xxs)
    }

    private func colorBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: design.colors.indices.contains(index) ? design.colors[index] : "#ffffff") },
            set: { color in
                while design.colors.count <= index { design.colors.append("#ffffff") }
                design.colors[index] = color.hexString
            }
        )
    }

    // MARK: EffectScript

    private var scriptSection: some View {
        Section {
            TextEditor(text: $script)
                .font(HaloTypography.codeMeta)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(minHeight: 260)
                .focused($focused, equals: .script)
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
            let recipe = switch mode {
            case .designer: try store.draftRecipe(design, editing: editing?.id)
            case .script: try store.draftRecipe(script: script, editing: editing?.id)
            }
            engineProblems = engine.validate(Data(recipe.utf8)).problems
            draft = recipe
        } catch {
            draft = nil
            engineProblems = []
            if mode == .script { scriptProblem = CustomEffectText.scriptProblem(CustomEffectScript.problem(of: error)) }
        }
    }

    private func save() {
        rebuildDraft()
        guard canSave else { return }
        do {
            let saved = switch mode {
            case .designer: try store.save(design, editing: editing?.id)
            case .script: try store.save(script: script, editing: editing?.id)
            }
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

extension CustomEffectDesign {
    /// A stable string of the whole design, to key the preview's rebuild on.
    static func encodeForKey(_ design: CustomEffectDesign) throws -> String {
        String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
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

    @State private var engine = HaloFXEngine(library: .haloEmojiWithArchive)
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
    static func entrance(_ value: CustomEffectDesign.Entrance) -> String {
        switch value {
        case .pop: String(localized: "Pop", bundle: .module)
        case .bounce: String(localized: "Bounce In", bundle: .module)
        case .fade: String(localized: "Fade In", bundle: .module)
        }
    }

    static func motion(_ value: CustomEffectDesign.Motion) -> String {
        switch value {
        case .still: String(localized: "Still", bundle: .module)
        case .bounce: String(localized: "Squash and Stretch", bundle: .module)
        case .spin: String(localized: "Spin", bundle: .module)
        case .wiggle: String(localized: "Wiggle", bundle: .module)
        case .float: String(localized: "Float Up", bundle: .module)
        }
    }

    static func mood(_ value: CustomEffectDesign.Mood) -> String {
        switch value {
        case .joy: String(localized: "Joyful", bundle: .module)
        case .excited: String(localized: "Excited", bundle: .module)
        case .laughing: String(localized: "Laughing", bundle: .module)
        case .loving: String(localized: "Loving", bundle: .module)
        case .cool: String(localized: "Cool", bundle: .module)
        case .proud: String(localized: "Proud", bundle: .module)
        case .surprised: String(localized: "Amazed", bundle: .module)
        case .playful: String(localized: "Playful", bundle: .module)
        }
    }

    static func length(_ value: CustomEffectDesign.Length) -> String {
        switch value {
        case .short: String(localized: "Short", bundle: .module)
        case .normal: String(localized: "Normal", bundle: .module)
        case .long: String(localized: "Long", bundle: .module)
        }
    }

    static func particle(_ value: CustomEffectDesign.Particle) -> String {
        switch value {
        case .confetti: String(localized: "Confetti", bundle: .module)
        case .sparkles: String(localized: "Sparkles", bundle: .module)
        case .glow: String(localized: "Glow", bundle: .module)
        case .sparks: String(localized: "Sparks", bundle: .module)
        case .flames: String(localized: "Flames", bundle: .module)
        case .lightning: String(localized: "Lightning", bundle: .module)
        case .shockwave: String(localized: "Shockwave", bundle: .module)
        case .flash: String(localized: "Flash", bundle: .module)
        }
    }

    static func symbol(_ value: CustomEffectDesign.Particle) -> String {
        switch value {
        case .confetti: "party.popper"
        case .sparkles: "sparkles"
        case .glow: "sun.max"
        case .sparks: "sparkle"
        case .flames: "flame"
        case .lightning: "bolt"
        case .shockwave: "dot.radiowaves.left.and.right"
        case .flash: "camera.aperture"
        }
    }

    static func sound(_ value: CustomEffectDesign.Sound) -> String {
        switch value {
        case .pop: String(localized: "Pop", bundle: .module)
        case .chime: String(localized: "Chime", bundle: .module)
        case .shimmer: String(localized: "Shimmer", bundle: .module)
        case .sparklePing: String(localized: "Sparkle Ping", bundle: .module)
        case .fanfare: String(localized: "Fanfare", bundle: .module)
        case .applause: String(localized: "Applause", bundle: .module)
        case .heartbeat: String(localized: "Heartbeat", bundle: .module)
        case .kissPop: String(localized: "Kiss", bundle: .module)
        case .boom: String(localized: "Boom", bundle: .module)
        case .zap: String(localized: "Zap", bundle: .module)
        case .boing: String(localized: "Boing", bundle: .module)
        case .gong: String(localized: "Gong", bundle: .module)
        case .harp: String(localized: "Harp", bundle: .module)
        case .windChime: String(localized: "Wind Chime", bundle: .module)
        }
    }

    static func haptic(_ value: CustomEffectDesign.Haptic) -> String {
        switch value {
        case .tap: String(localized: "Tap", bundle: .module)
        case .impact: String(localized: "Thump", bundle: .module)
        case .pulse: String(localized: "Pulse", bundle: .module)
        case .rumble: String(localized: "Rumble", bundle: .module)
        case .swell: String(localized: "Swell", bundle: .module)
        }
    }

    /// Why hand-written EffectScript can't be read, in words; engine problems are shown as the engine words them.
    static func scriptProblem(_ problem: CustomEffectScript.Problem) -> String {
        switch problem {
        case .name: String(localized: "Give it a name in meta.name.", bundle: .module)
        case .emoji: String(localized: "The first character needs one emoji.", bundle: .module)
        case .tooLarge: String(localized: "Too large to send: keep it under 32 KB.", bundle: .module)
        case .json: String(localized: "This isn't valid JSON.", bundle: .module)
        }
    }
}

// MARK: - Colour

extension Color {
    /// `#rrggbb`; anything else is white.
    init(hex: String) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0xFFFFFF
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    /// `#rrggbb` in sRGB, the form recipes take.
    var hexString: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(red), byte(green), byte(blue))
    }
}
#endif
