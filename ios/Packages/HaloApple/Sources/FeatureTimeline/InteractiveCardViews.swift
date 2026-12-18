#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The card of an interactive message in its bubble (ADR-0028); rows without one show their text.
struct InteractiveCardView: View {
    let row: TimelineRow
    let object: InteractiveTimelineState.Object
    let model: TimelineViewModel

    var body: some View {
        switch object {
        case .dice(let roll):
            DiceCardView(roll: roll, isFresh: isFresh, isOwn: row.isOwn)
                .opacity(row.status == nil ? 1 : 0.6)
        case .effect(let root):
            // No Send back for someone's own recipe: it is shared recipient-only (halo-emoji ADR-0018), not for resending.
            EffectCardView(root: root, request: row.eventID.flatMap { EffectResolver.resolve(root, eventID: $0) }, model: model.interactive,
                           preferences: model.preferences, isOwn: row.isOwn,
                           sendBack: row.isOwn || row.status != nil || root.recipe != nil ? nil : { Task { await model.interactive.sendEffect(root.effect) } }) {
                if let id = row.eventID { model.interactive.replay(id: id, root: root) }
            }
            .opacity(row.status == nil ? 1 : 0.6)
            .onAppear {
                if let id = row.eventID { model.interactive.cardAppeared(id: id, root: root, sent: row.timestamp) }
            }
        case .list(let state):
            if let id = row.eventID { ListCardView(root: id, state: state, model: model).opacity(row.status == nil ? 1 : 0.6) }
        case .ledger(let state):
            if let id = row.eventID { LedgerCardView(root: id, state: state, model: model).opacity(row.status == nil ? 1 : 0.6) }
        case .wheel(let state):
            WheelCardView(root: row.eventID, state: state, model: model).opacity(row.status == nil ? 1 : 0.6)
        case .card(let state):
            CardTimelineView(state: state, model: model).opacity(row.status == nil ? 1 : 0.6)
        case .coinTransfer(let notice):
            CoinTransferCardView(row: row, notice: notice, model: model).opacity(row.status == nil ? 1 : 0.6)
        case .fallback:
            EmptyView()  // the text shows
        }
    }

    /// A roll that just arrived tumbles once; older ones show their faces at once.
    private var isFresh: Bool { row.timestamp.map { Date().timeIntervalSince($0) < 10 } ?? false }
}

/// Dice faces and, for more than one die, the total.
struct DiceCardView: View {
    let roll: DiceModule.Roll
    let isFresh: Bool
    let isOwn: Bool
    @State private var tumbling: [Int]?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = tumbling ?? roll.values
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, value in
                        DieFace(value: value, sides: roll.sides)
                    }
                }
                // Wraps into rows of up to 3 dice at large text sizes so 4–5 dice never clip horizontally.
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    ForEach(Array(stride(from: 0, to: shown.count, by: 3)), id: \.self) { start in
                        HStack(spacing: HaloSpacing.s) {
                            ForEach(start..<min(start + 3, shown.count), id: \.self) { index in
                                DieFace(value: shown[index], sides: roll.sides)
                            }
                        }
                    }
                }
            }
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: "dice")
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.accent)
                    .accessibilityHidden(true)
                Text(summary)
                    .font(HaloTypography.meta.weight(.medium))
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("dice-card")
        .task {
            guard isFresh, !reduceMotion else { return }
            var random = SystemRandomNumberGenerator()
            for _ in 0..<6 {
                tumbling = roll.values.map { _ in Int.random(in: 1...roll.sides, using: &random) }
                try? await Task.sleep(for: .milliseconds(90))  // best-effort: a cancelled tumble just stops
            }
            HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) { tumbling = nil }
        }
    }

    private var summary: String {
        let kind = roll.sides == 6 ? String(localized: "Dice", bundle: .module) : String(localized: "d\(roll.sides)", bundle: .module)
        return roll.values.count == 1 ? kind : String(localized: "\(kind) · Total \(roll.total)", bundle: .module)
    }

    private var accessibilityText: String {
        let values = roll.values.map(String.init).formatted(.list(type: .and))
        return roll.values.count == 1
            ? String(localized: "Rolled \(values) on a \(roll.sides)-sided die", bundle: .module)
            : String(localized: "Rolled \(values), total \(roll.total), with \(roll.sides)-sided dice", bundle: .module)
    }
}

private struct DieFace: View {
    let value: Int
    let sides: Int
    /// Grows with the text size, so a two- or three-digit value still fits at AX5.
    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 44

    var body: some View {
        Group {
            if sides == 6 {
                Image(systemName: "die.face.\(value).fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(HaloColor.onAccent, HaloColor.accent)
            } else {
                Text(value, format: .number)
                    .font(HaloTypography.headline.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(HaloColor.textPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HaloColor.bgPrimary.opacity(0.75), in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                            .strokeBorder(HaloColor.accent.opacity(0.4), lineWidth: 1.5)
                    }
            }
        }
        .frame(width: size, height: size)
        .contentTransition(.numericText())
    }
}

#endif
