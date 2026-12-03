#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A card's lifecycle step as a compact row in the chat: an icon for the step, "Alex accepted", the card's title and the note,
/// if there was one. Shown instead of the step's plain-text message (which other clients show). A step the card's rules didn't apply
/// (wrong sender, wrong phase, a duplicate, after expiry) is shown struck through and marked "Not applied", so a forged step never
/// reads like a real one.
public struct HaloCardStepChip: View {
    let op: CardModule.Op
    let actor: String
    let cardTitle: String?
    let note: String?
    let isApplied: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(op: CardModule.Op, actor: String, cardTitle: String?, note: String?, isApplied: Bool = true) {
        self.isApplied = isApplied
        self.op = op
        self.actor = actor
        self.cardTitle = cardTitle
        self.note = note
    }

    private var tint: Color {
        guard isApplied else { return HaloColor.textSecondary }
        return switch op {
        case .accept, .confirm, .fulfill: HaloColor.success
        case .reject, .cancel: HaloColor.danger
        case .redeem: HaloColor.accent
        case .dispute: HaloColor.warning
        }
    }

    public var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            Image(systemName: isApplied ? CardText.symbol(op) : "xmark.circle")
                .font(HaloTypography.headline)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(CardText.step(op, actor: actor))
                    .font(HaloTypography.meta.weight(.semibold))
                    .strikethrough(!isApplied)
                    .foregroundStyle(isApplied ? HaloColor.textPrimary : HaloColor.textSecondary)
                if !isApplied {
                    Text(String(localized: "Not applied", bundle: .module))
                        .font(HaloTypography.caption.weight(.semibold))
                        .foregroundStyle(HaloColor.textSecondary)
                }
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
        .accessibilityLabel([isApplied ? CardText.step(op, actor: actor) : String(localized: "\(CardText.step(op, actor: actor)), not applied", bundle: .module),
                             cardTitle, note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityIdentifier("card-step-chip")
    }
}
#endif
