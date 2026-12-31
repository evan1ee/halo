import HaloDesignSystem
import HaloDomain
import SwiftUI

/// One choice on a `RoomSettingPage`.
struct RoomSettingChoice<Value: Sendable & Hashable>: Identifiable {
    let value: Value
    let title: String
    let detail: String
    let identifier: String
    var isAvailable = true
    /// Asked before this choice is saved.
    var question: Question?
    var id: Value { value }

    struct Question {
        let title: String
        let message: String
        let confirm: String
    }
}

/// A setting every member shares, as a list of choices. A value Halo doesn't offer is described above the choices, and replacing
/// it is always asked about first: Halo can't bring it back.
struct RoomSettingPage<Value: Sendable & Hashable>: View {
    let model: RoomSettingModel<Value>
    let title: String
    let choices: [RoomSettingChoice<Value>]
    let footer: String
    /// Describes a value that isn't among the choices.
    let describe: (Value) -> String
    let replaceQuestion: String
    @State private var confirming: RoomSettingChoice<Value>?

    var body: some View {
        Group {
            switch model.content {
            case .loading: LoadingState(.detail(rows: 3))
            case .failed(let text):
                ErrorState(title: String(localized: "Couldn't load this setting", bundle: .module), message: text) { Task { await model.load() } }
            case .loaded(let current): list(current)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.load() }
    }

    private func list(_ current: Value) -> some View {
        HaloGroupedList {
            if !choices.contains(where: { $0.value == current }) {
                Section(String(localized: "Now", bundle: .module)) {
                    Text(describe(current))
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                        .accessibilityIdentifier("setting-other")
                }
            }
            Section {
                ForEach(choices) { choice in
                    Button { choose(choice, over: current) } label: {
                        RoomChoiceRow(title: choice.title, detail: choice.detail, isSelected: choice.value == current, isSaving: model.saving == choice.value)
                    }
                    .buttonStyle(.haloPressRow)
                    .disabled(model.saving != nil || (!choice.isAvailable && choice.value != current))
                    .accessibilityIdentifier(choice.identifier)
                }
            } footer: {
                Text(footer)
            }
        }
        .refreshable { await model.load() }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("settingError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
        .alert(
            confirming.flatMap { question($0, over: current)?.title } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), presenting: confirming
        ) { choice in
            Button(question(choice, over: current)?.confirm ?? "", role: .destructive) { Task { await model.change(to: choice.value) } }
                .accessibilityIdentifier("confirmSetting")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { choice in
            Text(question(choice, over: current)?.message ?? "")
        }
    }

    private func choose(_ choice: RoomSettingChoice<Value>, over current: Value) {
        guard choice.value != current else { return }
        if question(choice, over: current) != nil { confirming = choice } else { Task { await model.change(to: choice.value) } }
    }

    private func question(_ choice: RoomSettingChoice<Value>, over current: Value) -> RoomSettingChoice<Value>.Question? {
        guard !choices.contains(where: { $0.value == current }) else { return choice.question }
        return .init(
            title: String(localized: "Replace the current setting?", bundle: .module),
            message: [replaceQuestion, choice.question?.message].compactMap(\.self).joined(separator: "\n\n"),
            confirm: String(localized: "Replace", bundle: .module))
    }
}
