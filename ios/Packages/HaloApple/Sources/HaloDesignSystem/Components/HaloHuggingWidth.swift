import SwiftUI

/// Caps its content's width without widening it.
///
/// `.frame(maxWidth:)` takes the whole width it is offered up to the maximum, so a two-word message bubble became as wide as
/// the longest one allowed. This offers the content at most `maxWidth` and is then exactly as large as the content.
struct HaloHuggingWidthLayout: Layout {
    /// `nil` passes the offered width on unchanged.
    let maxWidth: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let capped = capped(proposal)
        return subviews.reduce(.zero) { size, subview in
            let fitted = subview.sizeThatFits(capped)
            return CGSize(width: max(size.width, fitted.width), height: max(size.height, fitted.height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }

    private func capped(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let maxWidth else { return proposal }
        return ProposedViewSize(width: min(proposal.width ?? maxWidth, maxWidth), height: proposal.height)
    }
}

public extension View {
    /// Keeps the view at its own width, up to `maxWidth`; `nil` sets no limit.
    func haloHuggingMaxWidth(_ maxWidth: CGFloat?) -> some View {
        HaloHuggingWidthLayout(maxWidth: maxWidth) { self }
    }
}
