#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A Halo Coin transfer notice in its bubble, as one row: how much, to whom, and what this device's own copy of the
/// ledger says about it. Amounts and names are shown as the notice states them; "Settled", the direction arrow and
/// the sign only once the ledger agrees. A settled row opens the entry in the wallet.
struct CoinTransferCardView: View {
    let row: TimelineRow
    let notice: CoinTransferModule.Notice
    let model: TimelineViewModel

    private var status: CoinTransferModule.Status { row.eventID.map { model.coin.status(of: $0) } ?? .checking }

    var body: some View {
        Group {
            if status == .settled, let open = model.coin.openWallet, let ledger = notice.ledgerID {
                // A tap gesture, not a `Button`: a button under the bubble's long press also fires when the finger lifts.
                content(opens: true)
                    .onTapGesture { open(ledger, notice.seq) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(Text("View in Wallet", bundle: .module))
                    .accessibilityAction { open(ledger, notice.seq) }
            } else {
                content(opens: false).accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("coin-notice-summary")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coin-notice")
        .task(id: row.eventID) {
            guard let event = row.eventID, let sender = row.senderID.flatMap({ try? UserID($0) }) else { return }  // best-effort: a row without a valid sender stays "checking"
            await model.coin.check(notice, event: event, sender: sender)
        }
    }

    private func content(opens: Bool) -> some View {
        // At the largest text sizes the icon and chevron give their width to the words.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: HaloSpacing.m) {
                Image(systemName: symbol)
                    .font(HaloTypography.headline)
                    .foregroundStyle(tint)
                    .padding(HaloSpacing.m)
                    .background(Circle().fill(tint.opacity(0.14)).aspectRatio(1, contentMode: .fill))
                    .accessibilityHidden(true)
                words
                if opens {
                    Image(systemName: "chevron.forward")
                        .font(HaloTypography.meta.weight(.semibold))
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            words
        }
        .contentShape(Rectangle())
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            Text(verbatim: "\(sign)\(CoinNotice.format(notice.amount, decimals: notice.decimals)) \(notice.code)")
                .font(HaloTypography.title.monospacedDigit())
                .foregroundStyle(HaloColor.textPrimary)
            Text(verbatim: "\(recipientText) · \(statusText)")
                .font(HaloTypography.meta)
                .foregroundStyle(status == .settled ? HaloColor.textSecondary : tint)
        }
        .multilineTextAlignment(.leading)
    }

    private var isToMe: Bool { notice.recipient != nil && notice.recipient == model.interactive.ownUserID }
    private var isFromMe: Bool { notice.sender != nil && notice.sender == model.interactive.ownUserID }

    private var recipientText: String {
        if isToMe { return String(localized: "To you", bundle: .module) }
        guard let recipient = notice.recipient else { return String(localized: "Points", bundle: .module) }
        return String(localized: "To \(model.cardName(of: recipient))", bundle: .module)
    }

    private var sign: String {
        guard status == .settled else { return "" }
        return isToMe ? "+" : isFromMe ? "−" : ""
    }

    private var statusText: String {
        switch status {
        case .settled: String(localized: "Settled", bundle: .module)
        case .checking: String(localized: "Checking the ledger…", bundle: .module)
        case .unverifiable: String(localized: "Can't be checked on this device", bundle: .module)
        case .mismatch: String(localized: "Doesn't match the ledger", bundle: .module)
        }
    }

    private var symbol: String {
        switch status {
        case .settled: isToMe ? "arrow.down.left" : isFromMe ? "arrow.up.right" : "arrow.right"
        case .checking: "clock"
        case .unverifiable: "questionmark"
        case .mismatch: "exclamationmark.triangle"
        }
    }

    private var tint: Color {
        switch status {
        case .settled: HaloColor.accent
        case .checking, .unverifiable: HaloColor.warning
        case .mismatch: HaloColor.danger
        }
    }
}
#endif
