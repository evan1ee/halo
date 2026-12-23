#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A card's lifecycle step as a tinted pill in the chat: an icon for the step, "Alex accepted", and the note, if there was
/// one. The card's title is spoken, and shown in the history the pill opens. Shown instead of the step's plain-text message (which other clients show). A step the card's rules didn't apply
/// (wrong sender, wrong phase, a duplicate, after expiry) is shown struck through and marked "Not applied", so a forged step never
/// reads like a real one.
public struct HaloCardStepChip: View {
    let op: CardModule.Op
    let actor: String
    let cardTitle: String?
    let note: String?
    let isApplied: Bool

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

    /// The accent is under 4.5:1 as text on its own tint, so that step's words stay in the primary color.
    private var ink: Color {
        guard isApplied else { return HaloColor.textSecondary }
        return op == .redeem ? HaloColor.textPrimary : tint
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.s) {
            Image(systemName: isApplied ? CardText.symbol(op) : "xmark.circle")
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(CardText.step(op, actor: actor))
                    .fontWeight(.semibold)
                    .strikethrough(!isApplied)
                if !isApplied {
                    Text(String(localized: "Not applied", bundle: .module))
                        .font(HaloTypography.caption.weight(.semibold))
                }
                if let note, !note.isEmpty {
                    Text(note)
                        .font(HaloTypography.caption)
                        .italic()
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
            .foregroundStyle(ink)
        }
        .font(HaloTypography.meta)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([isApplied ? CardText.step(op, actor: actor) : String(localized: "\(CardText.step(op, actor: actor)), not applied", bundle: .module),
                             cardTitle, note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityIdentifier("card-step-chip")
    }
}
#endif
