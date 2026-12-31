#if canImport(SwiftUI)
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Create or edit a badge with a live preview: start from a template, then change the name, description, shape, finish and
/// symbol. Editing writes a new revision; awards already given keep the look they were given with.
struct HaloBadgeEditorView: View {
    let model: HaloBadgeRoomViewModel
    /// The badge being edited; nil for a new one.
    let editing: String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var template = HaloBadgeCatalog.entries[0].template
    @State private var loaded = false

    var body: some View {
        HaloGroupedForm {
            Section {
                VStack(spacing: HaloSpacing.s) {
                    HaloBadgeMedal(template: template, size: 150)
                        .accessibilityHidden(false)
                        .accessibilityLabel(HaloBadgeAccessibility.label(name: name.isEmpty ? String(localized: "New", bundle: .module) : name,
                                                                         template: template))
                    Text(name.isEmpty ? String(localized: "Badge name", bundle: .module) : name)
                        .font(HaloTypography.title)
                        .foregroundStyle(name.isEmpty ? HaloColor.textSecondary : HaloColor.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, HaloSpacing.m)
            }

            if editing == nil {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: HaloSpacing.m) {
                            ForEach(HaloBadgeCatalog.entries) { entry in
                                Button { apply(entry) } label: {
                                    VStack(spacing: HaloSpacing.xs) {
                                        HaloBadgeMedal(template: entry.template, size: 56)
                                        Text(entry.suggestedName).font(HaloTypography.caption).foregroundStyle(HaloColor.textPrimary).lineLimit(1)
                                    }
                                    .frame(width: 76)
                                }
                                .buttonStyle(.haloPress)
                                .accessibilityLabel(HaloBadgeAccessibility.label(name: entry.suggestedName, template: entry.template))
                                .accessibilityIdentifier("badge-template-\(entry.id)")
                            }
                        }
                        .padding(.vertical, HaloSpacing.xs)
                    }
                } header: {
                    Text("Start from", bundle: .module)
                }
            }

            Section {
                TextField(text: $name) { Text("Name", bundle: .module) }
                    .accessibilityIdentifier("badge-name")
                TextField(text: $description, axis: .vertical) { Text("What it's for (optional)", bundle: .module) }
                    .lineLimit(2...6)
                    .accessibilityIdentifier("badge-description")
            } footer: {
                HStack {
                    Spacer()
                    HaloBadgeCounter(text: name, limit: HaloBadgeLimits.name)
                    HaloBadgeCounter(text: description, limit: HaloBadgeLimits.description)
                }
            }

            Section {
                Picker(selection: $template.shape) {
                    ForEach(HaloBadgeShape.allCases, id: \.self) { shape in Text(shape.displayName).tag(shape) }
                } label: { Text("Shape", bundle: .module) }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HaloSpacing.s) {
                        ForEach(HaloBadgeMaterial.allCases, id: \.self) { material in
                            Button { template.material = material } label: {
                                VStack(spacing: HaloSpacing.xxs) {
                                    HaloBadgeMedal(template: HaloBadgeTemplate(shape: .medal, material: material, symbol: template.symbol), size: 40, sheen: 0)
                                        .padding(HaloSpacing.xxs)
                                        .overlay(Circle().strokeBorder(HaloColor.accent, lineWidth: material == template.material ? 2 : 0))
                                    Text(material.displayName).font(HaloTypography.caption).lineLimit(1)
                                }
                                .frame(width: 64)
                            }
                            .buttonStyle(.haloPress)
                            .accessibilityLabel(material.displayName)
                            .accessibilityAddTraits(material == template.material ? .isSelected : [])
                        }
                    }
                }
            } header: {
                Text("Shape and finish", bundle: .module)
            }

            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: HaloSpacing.s)], spacing: HaloSpacing.s) {
                    ForEach(HaloBadgeCatalog.symbols, id: \.self) { symbol in
                        Button { template.symbol = symbol } label: {
                            Image(systemName: symbol)
                                .font(HaloTypography.headline)
                                .frame(width: 44, height: 44)
                                .background(symbol == template.symbol ? HaloColor.accent.opacity(0.18) : HaloColor.bgSecondary,
                                            in: RoundedRectangle(cornerRadius: HaloRadius.small))
                                .foregroundStyle(symbol == template.symbol ? HaloColor.accent : HaloColor.textPrimary)
                        }
                        .buttonStyle(.haloPress)
                        .accessibilityLabel(Self.symbolLabel(symbol))
                        .accessibilityAddTraits(symbol == template.symbol ? .isSelected : [])
                    }
                }
                .padding(.vertical, HaloSpacing.xs)
            } header: {
                Text("Symbol", bundle: .module)
            }

            if let error = model.actionError {
                Section { HaloBadgeErrorLine(message: error) }
            }
        }
        .navigationTitle(editing == nil ? Text("New Badge", bundle: .module) : Text("Edit Badge", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel", bundle: .module) } }
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: {
                    if editing == nil { Text("Create", bundle: .module) } else { Text("Save", bundle: .module) }
                }
                .disabled(!isValid || model.isWorking)
                .accessibilityIdentifier("badge-save")
            }
        }
        .onAppear(perform: load)
    }

    private var isValid: Bool {
        !name.trimmed.isEmpty && name.trimmed.count <= HaloBadgeLimits.name && description.count <= HaloBadgeLimits.description
    }

    private func apply(_ entry: HaloBadgeCatalog.Entry) {
        let suggestedNames = Set(HaloBadgeCatalog.entries.map(\.suggestedName))
        template = entry.template
        if name.isEmpty || suggestedNames.contains(name) { name = entry.suggestedName }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        model.actionError = nil
        guard let editing, let record = model.badge(editing) else { return }
        name = record.current.definition.name
        description = record.current.definition.description
        template = record.current.definition.artwork.frame
    }

    private func save() async {
        let saved = if let editing {
            await model.edit(editing, name: name, description: description, template: template)
        } else {
            await model.create(name: name, description: description, template: template)
        }
        if saved { dismiss() }
    }

    private static func symbolLabel(_ symbol: String) -> String {
        switch symbol {
        case "star.fill": String(localized: "Star", bundle: .module)
        case "heart.fill": String(localized: "Heart", bundle: .module)
        case "bolt.fill": String(localized: "Lightning", bundle: .module)
        case "flame.fill": String(localized: "Flame", bundle: .module)
        case "leaf.fill": String(localized: "Leaf", bundle: .module)
        case "crown.fill": String(localized: "Crown", bundle: .module)
        case "trophy.fill": String(localized: "Trophy", bundle: .module)
        case "moon.stars.fill": String(localized: "Moon and stars", bundle: .module)
        case "sun.max.fill": String(localized: "Sun", bundle: .module)
        case "sparkles": String(localized: "Sparkles", bundle: .module)
        case "lightbulb.fill": String(localized: "Lightbulb", bundle: .module)
        case "book.closed.fill": String(localized: "Book", bundle: .module)
        case "music.note": String(localized: "Music note", bundle: .module)
        case "paintbrush.pointed.fill": String(localized: "Paintbrush", bundle: .module)
        case "camera.fill": String(localized: "Camera", bundle: .module)
        case "gamecontroller.fill": String(localized: "Game controller", bundle: .module)
        case "mountain.2.fill": String(localized: "Mountains", bundle: .module)
        case "hands.sparkles.fill": String(localized: "Clean hands", bundle: .module)
        case "hand.wave.fill": String(localized: "Waving hand", bundle: .module)
        case "hand.thumbsup.fill": String(localized: "Thumbs up", bundle: .module)
        case "person.2.fill": String(localized: "People", bundle: .module)
        case "globe.europe.africa.fill": String(localized: "Globe", bundle: .module)
        case "graduationcap.fill": String(localized: "Graduation cap", bundle: .module)
        case "figure.run": String(localized: "Runner", bundle: .module)
        case "cup.and.saucer.fill": String(localized: "Coffee cup", bundle: .module)
        case "fork.knife": String(localized: "Fork and knife", bundle: .module)
        case "gift.fill": String(localized: "Gift", bundle: .module)
        case "rosette": String(localized: "Rosette", bundle: .module)
        case "medal.fill": String(localized: "Medal", bundle: .module)
        case "checkmark.seal.fill": String(localized: "Verified seal", bundle: .module)
        default: symbol.replacingOccurrences(of: ".", with: " ")
        }
    }
}
#endif
