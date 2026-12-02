#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's "More" tab (D154, M23-4): interactive messages by category, compact enough to fit above the tab
/// pill at the panel's normal height. Express sends an effect (with a message from a sheet, M23-5); Play rolls dice; Organize makes a
/// checklist or to-do list (M23-7); Manage starts a shared-expenses ledger (M23-8);
/// Decide opens the poll form (M23-6). Text is typed in sheets, never in the panel, which sits
/// where the keyboard goes.
struct MoreTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var diceCount = 1
    @State private var sides = 6
    @State private var sending = false
    @State private var composingEffect = false
    @State private var composingPoll = false
    @State private var composingList = false
    @State private var composingLedger = false

    private static let sideChoices = [4, 6, 8, 10, 12, 20, 100]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                section(String(localized: "Express", bundle: .module), trailing: {
                    Button(String(localized: "With a message…", bundle: .module)) { composingEffect = true }
                        .font(HaloTypography.meta)
                        .disabled(sending)
                        .accessibilityIdentifier("effect-with-message")
                }) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: HaloSpacing.xs)], spacing: HaloSpacing.xs) {
                        ForEach(EffectModule.Effect.allCases, id: \.self) { effect in
                            Button {
                                send { await model.interactive.sendEffect(effect) }
                            } label: {
                                VStack(spacing: HaloSpacing.xxs) {
                                    Text(EffectCardView.emoji(effect)).font(.title2)
                                    Text(EffectCardView.name(effect))
                                        .font(HaloTypography.meta)
                                        .foregroundStyle(HaloColor.textPrimary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .padding(.vertical, HaloSpacing.xs)
                                .frame(maxWidth: .infinity)
                                .background(HaloColor.accent.opacity(0.12), in: .rect(cornerRadius: 12))
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .disabled(sending)
                            .accessibilityIdentifier("effect-\(effect.rawValue)")
                        }
                    }
                }
                section(String(localized: "Play", bundle: .module)) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: HaloSpacing.s) { diceControls }
                        VStack(alignment: .leading, spacing: HaloSpacing.s) { diceControls }
                    }
                }
                // Organize and Decide share a row (a column at large text sizes), so both stay above the tab pill.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: HaloSpacing.m) { organize; manage; decide }
                    VStack(alignment: .leading, spacing: HaloSpacing.m) { organize; manage; decide }
                }
                if let error = model.interactive.sendError {
                    Text(error)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                        .accessibilityIdentifier("interactive-error")
                }
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.top, HaloSpacing.m)
            .padding(.bottom, 96)  // clear of the tab pill
        }
        .sheet(isPresented: $composingEffect) {
            EffectComposer(model: model) { input.dismiss() }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $composingList) {
            ListComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $composingLedger) {
            LedgerComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $composingPoll) {
            PollComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
    }

    private var organize: some View {
        section(String(localized: "Organize", bundle: .module)) {
            Button { composingList = true } label: {
                Label(String(localized: "List", bundle: .module), systemImage: "checklist").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(String(localized: "Checklist or to-do", bundle: .module))
            .accessibilityIdentifier("more-list-button")
        }
    }

    private var manage: some View {
        section(String(localized: "Manage", bundle: .module)) {
            Button { composingLedger = true } label: {
                Label(String(localized: "Expenses", bundle: .module), systemImage: "dollarsign.circle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(String(localized: "Shared expenses", bundle: .module))
            .accessibilityIdentifier("more-ledger-button")
        }
    }

    private var decide: some View {
        section(String(localized: "Decide", bundle: .module)) {
            Button { composingPoll = true } label: {
                Label(String(localized: "Poll", bundle: .module), systemImage: "chart.bar.xaxis").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("more-poll-button")
        }
    }

    /// How many dice, how many sides, and Roll: one row, or a column at large text sizes.
    @ViewBuilder private var diceControls: some View {
        Stepper(value: $diceCount, in: DiceModule.countRange) {
            Text(diceCount == 1 ? String(localized: "1 die", bundle: .module) : String(localized: "\(diceCount) dice", bundle: .module)).fixedSize()
        }
        .fixedSize()
        .accessibilityIdentifier("dice-count")
        Picker(String(localized: "Sides", bundle: .module), selection: $sides) {
            ForEach(Self.sideChoices, id: \.self) { Text("d\($0)", bundle: .module).tag($0) }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .accessibilityIdentifier("dice-sides")
        Button {
            send { await model.interactive.rollDice(count: diceCount, sides: sides) }
        } label: {
            Label(String(localized: "Roll", bundle: .module), systemImage: "dice").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(sending)
        .accessibilityIdentifier("roll-dice-button")
    }

    private func section(_ title: String, @ViewBuilder trailing: () -> some View = { EmptyView() },
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: HaloSpacing.s)
                trailing()
            }
            content()
        }
    }

    /// Sends, then closes the panel so the reader sees the new message; a failure keeps it open with the reason.
    private func send(_ action: @escaping @MainActor () async -> Bool) {
        sending = true
        Task {
            let sent = await action()
            sending = false
            if sent { input.dismiss() }
        }
    }
}

/// An effect with a message (M23-5): the text field gets a sheet, so the keyboard doesn't push the attachment panel away.
struct EffectComposer: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var effect = EffectModule.Effect.celebration
    @State private var text = ""
    @State private var sending = false
    @FocusState private var editing: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { !trimmed.isEmpty && trimmed.count <= EffectModule.maximumTextLength }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Message", bundle: .module), text: $text, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($editing)
                        .accessibilityIdentifier("effect-text")
                } footer: {
                    Text("\(trimmed.count) of \(EffectModule.maximumTextLength)", bundle: .module)
                        .foregroundStyle(trimmed.count > EffectModule.maximumTextLength ? HaloColor.danger : HaloColor.textSecondary)
                        .accessibilityIdentifier("effect-text-count")
                }
                Section(String(localized: "Effect", bundle: .module)) {
                    Picker(String(localized: "Effect", bundle: .module), selection: $effect) {
                        ForEach(EffectModule.Effect.allCases, id: \.self) { effect in
                            Text(verbatim: "\(EffectCardView.emoji(effect)) \(EffectCardView.name(effect))").tag(effect)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("effect-picker")
                }
                if let error = model.interactive.sendError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                }
            }
            .navigationTitle(String(localized: "Send an effect", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) {
                        sending = true
                        Task {
                            if await model.interactive.sendEffect(effect, text: trimmed) {
                                dismiss()
                                onSent()
                            }
                            sending = false
                        }
                    }
                    .disabled(!isValid || sending)
                    .accessibilityIdentifier("effect-send")
                }
            }
            .onAppear { editing = true }
        }
    }
}
#endif
