#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The attachment panel's "More" tab: an open app-drawer grid of `52×52` `FeatureIconBadge` squircles
/// (4 columns with 7 items, 3 columns with 6, single-column rows at accessibility text sizes) that sits cleanly above the
/// floating tab pill. Includes Roll a die (one d6), Lucky Wheel, Card (ADR-0030), Points, List,
/// Expenses, and Poll. Effects have their own tab, Express; LifeShare and location have Share.
/// Text is typed in sheets, never in the panel, which sits where the keyboard goes.
struct MoreTab: View {
    private struct Item: Identifiable {
        let id: String
        let title: String
        let accessibilityLabel: String
        let glyph: FeatureIconGlyph
        let tone: FeatureIconTone
        let disabled: Bool
        let action: () -> Void
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    let cardDesigner: CardDesignerPanel?
    @State private var designingCard = false
    @State private var sendingPoints = false
    @State private var sending = false
    @State private var sendTapCount = 0
    @State private var composingPoll = false
    @State private var writingArticle = false
    @State private var composingList = false
    @State private var composingLedger = false
    @State private var composingWheel = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var items: [Item] {
        var list: [Item] = [
            Item(
                id: "roll-dice-button",
                title: String(localized: "Roll a die", bundle: .module),
                accessibilityLabel: String(localized: "Roll a die", bundle: .module),
                glyph: .system("die.face.5.fill"),
                tone: .indigo,
                disabled: sending
            ) {
                sendTapCount += 1
                send { await model.interactive.rollDice(count: 1, sides: 6) }
            },
            Item(
                id: "more-wheel-button",
                title: String(localized: "Lucky Wheel", bundle: .module),
                accessibilityLabel: String(localized: "Lucky Wheel", bundle: .module),
                glyph: .luckyWheel,
                tone: .orange,
                disabled: false
            ) { composingWheel = true },
        ]
        if cardDesigner != nil {
            list.append(
                Item(
                    id: "more-card-button",
                    title: String(localized: "Card", bundle: .module),
                    accessibilityLabel: String(localized: "Card", bundle: .module),
                    glyph: .system("giftcard"),
                    tone: .violet,
                    disabled: false
                ) { designingCard = true }
            )
        }
        if model.coin.sendPanel != nil {
            list.append(
                Item(
                    id: "more-points-button",
                    title: String(localized: "Points", bundle: .module),
                    accessibilityLabel: String(localized: "Points", bundle: .module),
                    glyph: .system("circle.hexagongrid.fill"),
                    tone: .amber,
                    disabled: false
                ) { sendingPoints = true }
            )
        }
        list.append(contentsOf: [
            Item(
                id: "more-list-button",
                title: String(localized: "List", bundle: .module),
                accessibilityLabel: String(localized: "Checklist or to-do", bundle: .module),
                glyph: .system("checklist"),
                tone: .teal,
                disabled: false
            ) { composingList = true },
            Item(
                id: "more-ledger-button",
                title: String(localized: "Expenses", bundle: .module),
                accessibilityLabel: String(localized: "Shared expenses", bundle: .module),
                glyph: .system("dollarsign.circle"),
                tone: .green,
                disabled: false
            ) { composingLedger = true },
            Item(
                id: "more-poll-button",
                title: String(localized: "Poll", bundle: .module),
                accessibilityLabel: String(localized: "Poll", bundle: .module),
                glyph: .system("chart.bar.xaxis"),
                tone: .blue,
                disabled: false
            ) { composingPoll = true },
            Item(
                id: "more-article-button",
                title: String(localized: "Article", bundle: .module),
                accessibilityLabel: model.composer.articleDraft.isEmpty
                    ? String(localized: "Write an article", bundle: .module) : String(localized: "Continue article", bundle: .module),
                glyph: .system("doc.richtext"),
                tone: .violet,
                disabled: false
            ) { writingArticle = true },
            Item(
                id: "more-spoiler-button",
                title: String(localized: "Spoiler", bundle: .module),
                accessibilityLabel: String(localized: "Wrap message as spoiler", bundle: .module),
                glyph: .system("eye.slash"),
                tone: .amber,
                disabled: false
            ) {
                model.composer.insertSpoiler()
                input.dismiss()
            },
        ])
        return list
    }

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : (items.count <= 6 ? 3 : 4)
        return Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.s), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                LazyVGrid(columns: columns, spacing: HaloSpacing.l) {
                    ForEach(items) { item in
                        appCell(item)
                    }
                }

                if let error = model.interactive.sendError {
                    Text(error)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                        .accessibilityIdentifier("interactive-error")
                }
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.top, HaloSpacing.l)
            .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
        }
        .scrollBounceBehavior(.basedOnSize)
        .haloFeedback(.send, trigger: sendTapCount)
        .sheet(isPresented: $composingList) {
            ListComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $composingLedger) {
            LedgerComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $composingWheel) {
            WheelComposer(model: model) { input.dismiss() }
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
        .fullScreenCover(isPresented: $writingArticle) {
            ArticleComposer(model: model) { input.dismiss() }
        }
        .sheet(isPresented: $composingPoll) {
            PollComposer(model: model) { input.dismiss() }
                .presentationDetents([.large])
        }
    }

    private func appCell(_ item: Item) -> some View {
        Button(action: item.action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: HaloSpacing.m) {
                        FeatureIconBadge(item.glyph, tone: item.tone, size: 44)
                        Text(item.title)
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xs)
                } else {
                    VStack(spacing: HaloSpacing.xs) {
                        // Kept in the button's accessibility tree (its own label is what VoiceOver reads): with the badge hidden,
                        // the audit measures the title's contrast over the badge's pixels.
                        FeatureIconBadge(item.glyph, tone: item.tone, size: 52).accessibilityHidden(false)
                        Text(item.title)
                            .font(HaloTypography.caption.weight(.medium))
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .disabled(item.disabled)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityIdentifier(item.id)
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
