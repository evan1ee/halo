#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Interactive MSC3381 poll card rendered inside a timeline bubble.
///
/// Supports single-choice and multi-select voting, changing votes, live disclosed results, undisclosed polls
/// (counts hidden until ended), honest pending states while waiting for server confirmation, and ending own polls.
struct PollCardView<Footer: View>: View {
    let row: TimelineRow
    let poll: PollDetails
    let model: TimelineViewModel
    let isOwn: Bool
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let footer: Footer

    @State private var confirmingEnd = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        row: TimelineRow,
        poll: PollDetails,
        model: TimelineViewModel,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        showsFooter: Bool = false,
        @ViewBuilder footer: () -> Footer
    ) {
        self.row = row
        self.poll = poll
        self.model = model
        self.isOwn = isOwn
        self.bubbleCorners = bubbleCorners
        self.senderName = senderName
        self.showsFooter = showsFooter
        self.footer = footer()
    }

    private var pollAccentForeground: Color {
        let tone: FeatureIconTone = .blue
        let highContrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast) == .increased
        return tone.foregroundColor(dark: colorScheme == .dark, highContrast: highContrast)
    }

    private var pollAccentBackground: Color {
        let tone: FeatureIconTone = .blue
        return tone.backgroundColor(dark: colorScheme == .dark)
    }

    private var pendingSelection: [String]? {
        row.eventID.flatMap { model.pendingPollVotes[$0] }
    }

    private var isEnding: Bool {
        row.eventID.map { model.endingPolls.contains($0) } ?? false
    }

    private var errorText: String? {
        row.eventID.flatMap { model.pollErrors[$0] }
    }

    private var isPendingVote: Bool { pendingSelection != nil }
    private var canVote: Bool { !poll.ended && row.eventID != nil && !isEnding }
    private var isMultiSelect: Bool { poll.maxSelections > 1 }

    private var footerSummary: String {
        if isEnding { return String(localized: "Ending poll…", bundle: .module) }
        if isPendingVote { return String(localized: "Sending vote…", bundle: .module) }
        let voters = poll.totalVoters
        let voteCount = String(localized: "\(voters) votes", bundle: .module)
        if poll.ended {
            return voters == 0 ? String(localized: "Poll ended · No votes", bundle: .module) : String(localized: "Poll ended · \(voteCount)", bundle: .module)
        }
        if !poll.showsResults {
            return voters == 0 ? String(localized: "Results hidden until poll ends", bundle: .module) : String(localized: "\(voteCount) · Results hidden until poll ends", bundle: .module)
        }
        if isMultiSelect {
            let prefix = voters == 0 ? String(localized: "Choose up to \(poll.maxSelections)", bundle: .module) : String(localized: "\(voteCount) · Up to \(poll.maxSelections)", bundle: .module)
            return prefix
        }
        return voters == 0 ? String(localized: "No votes yet", bundle: .module) : voteCount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            if let senderName {
                BubbleEmbeddedSenderLabel(name: senderName)
            }
            HStack(alignment: .center, spacing: HaloSpacing.s) {
                FeatureIconBadge(systemName: "chart.bar.xaxis", tone: .blue, size: 30)
                Text(poll.question)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: HaloSpacing.s) {
                ForEach(poll.options) { option in
                    optionRow(option)
                }
            }

            if let errorText {
                Text(errorText)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("poll-error")
            }

            footerRow
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, senderName != nil ? 7 : HaloSpacing.m)
        .padding(.bottom, showsFooter ? 7 : HaloSpacing.m)
        .frame(minWidth: 230, maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 280, alignment: .leading)
        .background(
            HaloBubbleFill(isOwn: isOwn),
            in: bubbleCorners.shape
        )
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .opacity(row.status == nil ? 1 : 0.6)
        // Contain the children, or the card's identifier replaces each control's own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poll-card")
        .alert(String(localized: "End this poll?", bundle: .module), isPresented: $confirmingEnd) {
            Button(String(localized: "End poll", bundle: .module), role: .destructive) {
                Task { await model.endPoll(row) }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Everyone will see the final results and no more votes can be cast.", bundle: .module)
        }
    }

    @ViewBuilder
    private func optionRow(_ option: PollOption) -> some View {
        let confirmedSelected = option.selectedByMe
        let pendingSelected = pendingSelection?.contains(option.id) ?? false
        let isPendingTarget = isPendingVote && pendingSelected != confirmedSelected
        let visuallySelected = isPendingVote ? pendingSelected : confirmedSelected
        let isWinner = poll.isWinner(option)
        let fraction = poll.showsResults ? poll.voteFraction(for: option) : 0
        let pct = poll.votePercentage(for: option)

        Button {
            Task { await model.votePoll(row, optionID: option.id) }
        } label: {
            optionLabelContent(
                option: option,
                visuallySelected: visuallySelected,
                isPendingTarget: isPendingTarget,
                isWinner: isWinner,
                percentage: pct
            )
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.s)
            .frame(minHeight: 44, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                        .fill(HaloColor.bgPrimary.opacity(0.65))

                    if poll.showsResults, fraction > 0 {
                        GeometryReader { geometry in
                            RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                                .fill(visuallySelected || isWinner ? pollAccentBackground : pollAccentBackground.opacity(0.65))
                                .frame(width: max(6, geometry.size.width * fraction))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
            }
            .overlay {
                if isPendingTarget {
                    RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                        .strokeBorder(pollAccentForeground, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                } else if visuallySelected || isWinner {
                    RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                        .strokeBorder(pollAccentForeground.opacity(isWinner ? 0.55 : 0.35), lineWidth: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .disabled(!canVote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(optionAccessibilityLabel(option, visuallySelected: visuallySelected, isPendingTarget: isPendingTarget, isWinner: isWinner, percentage: pct))
        .accessibilityHint(canVote ? (visuallySelected ? String(localized: "Selected", bundle: .module) : String(localized: "Votes for this option", bundle: .module)) : "")
        .accessibilityAddTraits(visuallySelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("poll-option-\(option.id)")
    }

    @ViewBuilder
    private func optionLabelContent(
        option: PollOption,
        visuallySelected: Bool,
        isPendingTarget: Bool,
        isWinner: Bool,
        percentage: Int
    ) -> some View {
        let indicator = optionIndicator(visuallySelected: visuallySelected, isPendingTarget: isPendingTarget, isWinner: isWinner)
        let title = Text(option.text)
            .font(isWinner || visuallySelected ? HaloTypography.bodyEmphasis : HaloTypography.body)
            .foregroundStyle(HaloColor.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        let resultText = "\(option.votes) · \(percentage)%"

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                HStack(alignment: .top, spacing: HaloSpacing.s) {
                    indicator
                    title
                }
                if poll.showsResults {
                    Text(resultText)
                        .font(HaloTypography.captionEmphasis.monospacedDigit())
                        .foregroundStyle(isWinner || visuallySelected ? pollAccentForeground : HaloColor.textSecondary)
                }
            }
        } else {
            HStack(alignment: .center, spacing: HaloSpacing.s) {
                indicator
                title
                if poll.showsResults {
                    Text(resultText)
                        .font(HaloTypography.captionEmphasis.monospacedDigit())
                        .foregroundStyle(isWinner || visuallySelected ? pollAccentForeground : HaloColor.textSecondary)
                        .fixedSize()
                }
            }
        }
    }

    @ViewBuilder
    private func optionIndicator(visuallySelected: Bool, isPendingTarget: Bool, isWinner: Bool) -> some View {
        if isPendingTarget {
            ProgressView()
                .controlSize(.mini)
                .frame(width: 20, height: 20)
        } else if poll.ended {
            Image(systemName: isWinner ? "checkmark.seal.fill" : (visuallySelected ? "checkmark.circle.fill" : "circle"))
                .font(HaloTypography.body)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(isWinner || visuallySelected ? pollAccentForeground : HaloColor.textSecondary.opacity(0.6))
                .frame(width: 20, height: 20)
        } else {
            let symbol: String = if isMultiSelect {
                visuallySelected ? "checkmark.square.fill" : "square"
            } else {
                visuallySelected ? "checkmark.circle.fill" : "circle"
            }
            Image(systemName: symbol)
                .font(HaloTypography.body)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(visuallySelected ? pollAccentForeground : HaloColor.textSecondary)
                .frame(width: 20, height: 20)
        }
    }

    @ViewBuilder
    private var footerRow: some View {
        let statusView = HStack(spacing: HaloSpacing.xs) {
            if isPendingVote || isEnding {
                ProgressView()
                    .controlSize(.mini)
            }
            Text(footerSummary)
                .font(HaloTypography.caption)
                .foregroundStyle(isPendingVote || isEnding ? pollAccentForeground : HaloColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                // A status line: the row's own gestures must not make it count as a tap target.
                .accessibilityRespondsToUserInteraction(false)
        }
        .accessibilityIdentifier("poll-status")

        let canEnd = row.isOwn && !poll.ended && row.eventID != nil && !isEnding
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                statusView
                if canEnd { endPollButton }
                if showsFooter {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        footer
                    }
                }
            }
        } else if canEnd {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                HStack(spacing: HaloSpacing.s) {
                    statusView
                    Spacer(minLength: HaloSpacing.xs)
                    endPollButton
                }
                if showsFooter {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        footer
                    }
                }
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                statusView
                Spacer(minLength: HaloSpacing.xs)
                if showsFooter { footer }
            }
        }
    }

    private var endPollButton: some View {
        Button {
            confirmingEnd = true
        } label: {
            Text("End poll", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.danger)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("poll-end-button")
        // Takes back some of the 44 pt so the card grows less; no further, or it would cover the last option.
        .padding(.vertical, -HaloSpacing.s)
    }

    private func optionAccessibilityLabel(
        _ option: PollOption,
        visuallySelected: Bool,
        isPendingTarget: Bool,
        isWinner: Bool,
        percentage: Int
    ) -> String {
        var parts = [option.text]
        if isPendingTarget {
            parts.append(String(localized: "sending vote", bundle: .module))
        } else if visuallySelected {
            parts.append(String(localized: "selected", bundle: .module))
        }
        if isWinner {
            parts.append(String(localized: "winner", bundle: .module))
        }
        if poll.showsResults {
            let votes = String(localized: "\(option.votes) votes", bundle: .module)
            parts.append(String(localized: "\(votes), \(percentage) percent", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }
}

extension PollCardView where Footer == EmptyView {
    init(
        row: TimelineRow,
        poll: PollDetails,
        model: TimelineViewModel,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil
    ) {
        self.init(
            row: row,
            poll: poll,
            model: model,
            isOwn: isOwn,
            bubbleCorners: bubbleCorners,
            senderName: senderName,
            showsFooter: false
        ) { EmptyView() }
    }
}
#endif
