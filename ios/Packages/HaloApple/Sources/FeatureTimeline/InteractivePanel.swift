#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's "More" tab (D154, M23-4): interactive messages by category, compact enough to fit above the tab
/// pill at the panel's normal height. Express sends an effect; Play rolls dice. Organize and Manage join with M23-7 and M23-8.
struct MoreTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var diceCount = 1
    @State private var sides = 6
    @State private var sending = false

    private static let sideChoices = [4, 6, 8, 10, 12, 20, 100]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                section(String(localized: "Express", bundle: .module)) {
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

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text(title)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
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
#endif
