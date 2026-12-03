#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A card's lifecycle step as a compact row in the chat: an icon for the step, "Alex accepted", the card's title and the note,
/// if there was one. Shown instead of the step's plain-text message (which other clients show).
public struct HaloCardStepChip: View {
    let op: CardModule.Op
    let actor: String
    let cardTitle: String?
    let note: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(op: CardModule.Op, actor: String, cardTitle: String?, note: String?) {
        self.op = op
        self.actor = actor
        self.cardTitle = cardTitle
        self.note = note
    }

    private var tint: Color {
        switch op {
        case .accept, .confirm, .fulfill: HaloColor.success
        case .reject, .cancel: HaloColor.danger
        case .redeem: HaloColor.accent
        case .dispute: HaloColor.warning
        }
    }

    public var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            Image(systemName: CardText.symbol(op))
                .font(HaloTypography.headline)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(CardText.step(op, actor: actor))
                    .font(HaloTypography.meta.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
                if let cardTitle, !cardTitle.isEmpty {
                    Text(cardTitle)
                        .font(.system(.footnote, design: .serif, weight: .medium))
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }
                if let note, !note.isEmpty {
                    Text(note)
                        .font(HaloTypography.caption)
                        .italic()
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s)
        .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([CardText.step(op, actor: actor), cardTitle, note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityIdentifier("card-step-chip")
    }
}
#endif
