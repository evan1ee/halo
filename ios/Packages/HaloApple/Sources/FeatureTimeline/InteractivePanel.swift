#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's "More" tab (D154, M23-4): interactive messages by category, compact enough that every section sits
/// clear above the floating tab pill at the panel's normal height. Play rolls dice; Create opens a checklist/to-do list
/// (M23-7), shared-expenses ledger (M23-8), or poll (M23-6). Effects have their own tab, Express (D159); LifeShare and location
/// have the Share tab (D163).
/// Text is typed in sheets, never in the panel, which sits where the keyboard goes.
struct MoreTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    let cardDesigner: CardDesignerPanel?
    @State private var designingCard = false
    @State private var sendingPoints = false
    @State private var diceCount = 1
    @State private var sides = 6
    @State private var sending = false
    @State private var sendTapCount = 0
    @State private var composingPoll = false
    @State private var composingList = false
    @State private var composingLedger = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let sideChoices = [4, 6, 8, 10, 12, 20, 100]

    private var createColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: dynamicTypeSize.isAccessibilitySize ? 1 : 3)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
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

                if cardDesigner != nil || model.coin.sendPanel != nil {
                    section(String(localized: "Give", bundle: .module)) {
                        // Tiles like Chats' Media Gallery row: an accent disc, a title and what it does; side by side, so the
                        // section stays clear of the tab pill at the panel's normal height (one column at large text sizes).
                        LazyVGrid(columns: giveColumns, spacing: HaloSpacing.s) {
                            if cardDesigner != nil {
                                giveTile(
                                    title: String(localized: "Card", bundle: .module),
                                    detail: String(localized: "Design and give one", bundle: .module),
                                    symbol: "giftcard",
                                    identifier: "more-card-button"
                                ) { designingCard = true }
                            }
                            if model.coin.sendPanel != nil {
                                giveTile(
                                    title: String(localized: "Points", bundle: .module),
                                    detail: String(localized: "Send to someone here", bundle: .module),
                                    symbol: "circle.hexagongrid.fill",
                                    identifier: "more-points-button"
                                ) { sendingPoints = true }
                            }
                        }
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
        .sheet(isPresented: $composingList) {
            ListComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $composingLedger) {
            LedgerComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $designingCard) {
            if let cardDesigner {
                cardDesigner { designingCard = false; input.dismiss() }
            }
        }
        .sheet(isPresented: $sendingPoints) {
            if let panel = model.coin.sendPanel {
                panel { sendingPoints = false; input.dismiss() }
                    .presentationDetents([.large])
            }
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

    private var giveColumns: [GridItem] {
        let both = cardDesigner != nil && model.coin.sendPanel != nil
        return Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: both && !dynamicTypeSize.isAccessibilitySize ? 2 : 1)
    }

    /// One Give entry, shaped like Chats' Media Gallery row: the symbol on an accent disc, the title, and what it does.
    private func giveTile(title: String, detail: String, symbol: String, identifier: String,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: HaloSpacing.s) {
                Image(systemName: symbol)
                    .font(HaloTypography.body.weight(.semibold))
                    .foregroundStyle(HaloColor.onAccent)
                    .frame(width: 36, height: 36)
                    .background(HaloColor.accent, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(title)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                    // No line limit: at large Dynamic Type it wraps instead of clipping.
                    Text(detail)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.s)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            .contentShape(.rect)
        }
        .buttonStyle(InteractiveTileButtonStyle())
        .accessibilityElement(children: .combine)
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

#endif
