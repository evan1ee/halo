#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// The message a reply answers, drawn as a lighter card at the top of the reply's own bubble: the original sender in bold,
/// then up to two lines of its text. A tap jumps to the original.
struct ReplyQuoteCard: View {
    let reply: TimelineRow.Reply
    let open: () -> Void

    var body: some View {
        let snippet = reply.snippet ?? String(localized: "Original message unavailable", bundle: .module)
        Button(action: open) {
            HStack(spacing: HaloSpacing.s) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(HaloColor.accent)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    if let name = reply.sender {
                        Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    Text(snippet)
                        .font(.subheadline)
                        .lineLimit(2)
                }
            }
            .foregroundStyle(HaloColor.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xs + HaloSpacing.xxs)
            .background(HaloColor.bubbleQuote, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            reply.sender.map { String(localized: "Replying to \($0): \(snippet)", bundle: .module) }
                ?? String(localized: "Replying to: \(snippet)", bundle: .module)
        )
        .accessibilityHint(String(localized: "Jumps to original message", bundle: .module))
        .accessibilityIdentifier("reply-quote")
    }
}

/// A column as wide as its widest child at its natural size (never wider than offered), in which every child is then
/// given that whole width: the quote card spans the bubble while a short reply keeps the bubble narrow.
struct ReplyBubbleColumn: Layout {
    var spacing: CGFloat = HaloSpacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = columnWidth(proposal: proposal, subviews: subviews)
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let child = ProposedViewSize(width: bounds.width, height: nil)
            let height = subview.sizeThatFits(child).height
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height + spacing
        }
    }

    private func columnWidth(proposal: ProposedViewSize, subviews: Subviews) -> CGFloat {
        let natural = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        guard let offered = proposal.width else { return natural }
        return min(natural, offered)
    }
}

/// Lays out a message bubble's body and trailing metadata footer either side-by-side (for short single-line
/// messages) or stacked with the footer tucked at the bottom-trailing corner.
///
/// Bounding inline eligibility strictly by the body's own width (`maxInlineTextWidth`) ensures that
/// adding/growing read receipts (`0 -> 1 -> 5` readers) never flips a message between inline and stacked
/// modes, keeping row height constant (0 pt vertical jump).
struct BubbleBodyAndFooterLayout: Layout {
    var forceStacked: Bool
    var maxInlineTextWidth: CGFloat
    var inlineGap: CGFloat = 10
    var verticalGap: CGFloat = 3

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let body = subviews.first else { return .zero }
        guard subviews.count >= 2 else {
            return body.sizeThatFits(proposal)
        }
        let footer = subviews[1]
        let bodyNatural = body.sizeThatFits(.unspecified)
        let footerSize = footer.sizeThatFits(.unspecified)
        if fitsInline(bodyNatural: bodyNatural, footerSize: footerSize, maxWidth: proposal.width) {
            return CGSize(
                width: bodyNatural.width + inlineGap + footerSize.width,
                height: max(bodyNatural.height, footerSize.height)
            )
        }
        let bodyConstrained = body.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(
            width: max(bodyConstrained.width, footerSize.width),
            height: bodyConstrained.height + verticalGap + footerSize.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let body = subviews.first else { return }
        guard subviews.count >= 2 else {
            body.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
            return
        }
        let footer = subviews[1]
        let bodyNatural = body.sizeThatFits(.unspecified)
        let footerSize = footer.sizeThatFits(.unspecified)
        if fitsInline(bodyNatural: bodyNatural, footerSize: footerSize, maxWidth: bounds.width) {
            body.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(bodyNatural))
            footer.place(at: CGPoint(x: bounds.maxX - footerSize.width, y: bounds.maxY - footerSize.height), anchor: .topLeading, proposal: ProposedViewSize(footerSize))
        } else {
            body.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
            footer.place(at: CGPoint(x: bounds.maxX - footerSize.width, y: bounds.maxY - footerSize.height), anchor: .topLeading, proposal: ProposedViewSize(footerSize))
        }
    }

    private func fitsInline(bodyNatural: CGSize, footerSize: CGSize, maxWidth: CGFloat?) -> Bool {
        guard !forceStacked, bodyNatural.width <= maxInlineTextWidth else { return false }
        guard let maxWidth else { return true }
        return bodyNatural.width + inlineGap + footerSize.width <= maxWidth
    }
}
#endif
