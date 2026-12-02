#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's "More" tab (D154, M23-4): interactive messages by category, compact enough that every section sits
/// clear above the floating tab pill at the panel's normal height. Express sends an effect (with a message from a sheet, M23-5);
/// Play rolls dice; Create opens a checklist/to-do list (M23-7), shared-expenses ledger (M23-8), or poll (M23-6).
/// Text is typed in sheets, never in the panel, which sits where the keyboard goes.
struct MoreTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var diceCount = 1
    @State private var sides = 6
    @State private var sending = false
    @State private var sendTapCount = 0
    @State private var composingEffect = false
    @State private var composingPoll = false
    @State private var composingList = false
    @State private var composingLedger = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let sideChoices = [4, 6, 8, 10, 12, 20, 100]

    private var effectColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 2 : 4)
    }

    private var createColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 1 : 3)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                section(String(localized: "Express", bundle: .module), trailing: {
                    Button(String(localized: "With a message…", bundle: .module)) { composingEffect = true }
                        .font(HaloTypography.meta.weight(.medium))
                        .foregroundStyle(HaloColor.accent)
                        .disabled(sending)
                        .accessibilityIdentifier("effect-with-message")
                }) {
                    LazyVGrid(columns: effectColumns, spacing: HaloSpacing.s) {
                        ForEach(EffectModule.Effect.allCases, id: \.self) { effect in
                            Button {
                                sendTapCount += 1
                                send { await model.interactive.sendEffect(effect) }
                            } label: {
                                VStack(spacing: HaloSpacing.xxs) {
                                    Text(EffectCardView.emoji(effect))
                                        .font(.title3)
                                    Text(EffectCardView.name(effect))
                                        .font(HaloTypography.captionEmphasis)
                                        .foregroundStyle(HaloColor.textPrimary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .padding(.vertical, HaloSpacing.xs)
                                .padding(.horizontal, HaloSpacing.xs)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                                .haloContrastBorder(cornerRadius: HaloRadius.medium)
                                .contentShape(.rect)
                            }
                            .buttonStyle(InteractiveTileButtonStyle())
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
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.medium)
                }

                section(String(localized: "Create", bundle: .module)) {
                    LazyVGrid(columns: createColumns, spacing: HaloSpacing.s) {
                        createTile(
                            title: String(localized: "List", bundle: .module),
                            symbol: "checklist",
                            accessibilityLabel: String(localized: "Checklist or to-do", bundle: .module),
                            identifier: "more-list-button"
                        ) { composingList = true }

                        createTile(
                            title: String(localized: "Expenses", bundle: .module),
                            symbol: "dollarsign.circle",
                            accessibilityLabel: String(localized: "Shared expenses", bundle: .module),
                            identifier: "more-ledger-button"
                        ) { composingLedger = true }

                        createTile(
                            title: String(localized: "Poll", bundle: .module),
                            symbol: "chart.bar.xaxis",
                            accessibilityLabel: String(localized: "Poll", bundle: .module),
                            identifier: "more-poll-button"
                        ) { composingPoll = true }
                    }
                }

                if let error = model.interactive.sendError {
                    Text(error)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                        .accessibilityIdentifier("interactive-error")
                }
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.top, HaloSpacing.s)
            .padding(.bottom, 88)  // clear of the floating tab pill when scrolling or at AX text sizes
        }
        .scrollBounceBehavior(.basedOnSize)
        .sensoryFeedback(.impact(weight: .light), trigger: sendTapCount)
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

    private func createTile(
        title: String,
        symbol: String,
        accessibilityLabel: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: HaloSpacing.s) {
                        Image(systemName: symbol)
                            .font(HaloTypography.headline)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(HaloColor.accent)
                            .accessibilityHidden(true)
                        Text(title)
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, HaloSpacing.m)
                } else {
                    VStack(spacing: HaloSpacing.xxs) {
                        Image(systemName: symbol)
                            .font(HaloTypography.headline)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(HaloColor.accent)
                            .accessibilityHidden(true)
                        Text(title)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, HaloSpacing.xs)
                }
            }
            .padding(.vertical, HaloSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            .contentShape(.rect)
        }
        .buttonStyle(InteractiveTileButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    /// How many dice, how many sides, and Roll: one row, or a column at large text sizes.
    @ViewBuilder private var diceControls: some View {
        Stepper(value: $diceCount, in: DiceModule.countRange) {
            Text(diceCount == 1 ? String(localized: "1 die", bundle: .module) : String(localized: "\(diceCount) dice", bundle: .module))
                .font(HaloTypography.meta.weight(.medium))
                .foregroundStyle(HaloColor.textPrimary)
                .fixedSize()
        }
        .fixedSize()
        .accessibilityIdentifier("dice-count")
        Picker(String(localized: "Sides", bundle: .module), selection: $sides) {
            ForEach(Self.sideChoices, id: \.self) { Text("d\($0)", bundle: .module).tag($0) }
        }
        .pickerStyle(.menu)
        .tint(HaloColor.accent)
        .fixedSize()
        .accessibilityIdentifier("dice-sides")
        Button {
            sendTapCount += 1
            send { await model.interactive.rollDice(count: diceCount, sides: sides) }
        } label: {
            Label(String(localized: "Roll", bundle: .module), systemImage: "dice")
                .font(HaloTypography.meta.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .disabled(sending)
        .accessibilityIdentifier("roll-dice-button")
    }

    private func section(_ title: String, @ViewBuilder trailing: () -> some View = { EmptyView() },
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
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

/// Tactile press state for interactive picker tiles; respects Reduce Motion.
private struct InteractiveTileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// An effect with a message (M23-5): the text field gets a sheet, so the keyboard doesn't push the attachment panel away.
struct EffectComposer: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var effect = EffectModule.Effect.celebration
    @State private var text = ""
    @State private var sending = false
    @FocusState private var editing: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { !trimmed.isEmpty && trimmed.count <= EffectModule.maximumTextLength }

    private var pickerColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 2 : 4)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Effect", bundle: .module)) {
                    LazyVGrid(columns: pickerColumns, spacing: HaloSpacing.s) {
                        ForEach(EffectModule.Effect.allCases, id: \.self) { candidate in
                            let selected = candidate == effect
                            Button {
                                effect = candidate
                            } label: {
                                VStack(spacing: HaloSpacing.xxs) {
                                    Text(EffectCardView.emoji(candidate)).font(.title2)
                                    Text(EffectCardView.name(candidate))
                                        .font(HaloTypography.captionEmphasis)
                                        .foregroundStyle(selected ? HaloColor.accent : HaloColor.textPrimary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .padding(.vertical, HaloSpacing.s)
                                .padding(.horizontal, HaloSpacing.xs)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(
                                    selected ? HaloColor.accent.opacity(0.14) : HaloColor.bgSecondary,
                                    in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                        .strokeBorder(selected ? HaloColor.accent : .clear, lineWidth: 1.5)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                            .accessibilityIdentifier("effect-choice-\(candidate.rawValue)")
                        }
                    }
                    .listRowInsets(EdgeInsets(top: HaloSpacing.s, leading: HaloSpacing.m, bottom: HaloSpacing.s, trailing: HaloSpacing.m))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("effect-picker")
                }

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
