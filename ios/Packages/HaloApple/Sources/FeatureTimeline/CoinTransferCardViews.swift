#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A Halo Coin transfer notice in its bubble: who sent whom how much, and what this device's own copy of the
/// ledger says about it. Amounts and names are shown as the notice states them; "Settled" only once the ledger agrees.
struct CoinTransferCardView: View {
    let row: TimelineRow
    let notice: CoinTransferModule.Notice
    let model: TimelineViewModel

    private var status: CoinTransferModule.Status { row.eventID.map { model.coin.status(of: $0) } ?? .checking }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            // One element for VoiceOver: what was sent, between whom, and its standing; the button stays its own.
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                Label { Text("Points sent", bundle: .module) } icon: { Image(systemName: "circle.hexagongrid") }
                    .font(HaloTypography.meta.weight(.medium))
                    .foregroundStyle(HaloColor.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HaloSpacing.s) { person(notice.sender); arrow; person(notice.recipient) }
                    VStack(alignment: .leading, spacing: HaloSpacing.xs) { person(notice.sender); arrow; person(notice.recipient) }
                }
                Text(verbatim: "\(CoinNotice.format(notice.amount, decimals: notice.decimals)) \(notice.code)")
                    .font(HaloTypography.title.monospacedDigit())
                CoinNoticeStatusLabel(status: status)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("coin-notice-summary")
            if status == .settled, let open = model.coin.openWallet, let ledger = notice.ledgerID {
                Button { open(ledger, notice.seq) } label: {
                    // At the largest text sizes the card is narrower than the words; the button style keeps labels on one line.
                    ViewThatFits(in: .horizontal) {
                        Text("View in Wallet", bundle: .module)
                        Text("Wallet", bundle: .module)
                    }
                }
                .accessibilityLabel(String(localized: "View in Wallet", bundle: .module))
                    .buttonStyle(.haloPrimary(.compact))
                    .accessibilityIdentifier("coin-notice-wallet")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coin-notice")
        .task(id: row.eventID) {
            guard let event = row.eventID, let sender = row.senderID.flatMap({ try? UserID($0) }) else { return }  // best-effort: a row without a valid sender stays "checking"
            await model.coin.check(notice, event: event, sender: sender)
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").foregroundStyle(HaloColor.textSecondary).accessibilityHidden(true)
    }

    @ViewBuilder
    private func person(_ user: UserID?) -> some View {
        if let user {
            let name = model.cardName(of: user)
            HStack(spacing: HaloSpacing.xs) {
                // Only a picture: a 24 pt monogram's letter is too small for its tint's contrast, and the name says who anyway.
                if let avatar = model.readerProfiles[user]?.avatar {
                    SenderAvatar(name: name, ref: avatar, model: model, size: 24)
                }
                Text(verbatim: name).font(HaloTypography.body.weight(.semibold)).lineLimit(2)
            }
        }
    }
}

/// The notice's standing in this device's ledger, in words; never "settled" from the notice alone.
struct CoinNoticeStatusLabel: View {
    let status: CoinTransferModule.Status

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: symbol) }
            .font(HaloTypography.meta)
            .foregroundStyle(status == .mismatch ? HaloColor.danger : status == .settled ? HaloColor.textSecondary : HaloColor.warning)
    }

    private var text: String {
        switch status {
        case .settled: String(localized: "Settled", bundle: .module)
        case .checking: String(localized: "Checking the ledger…", bundle: .module)
        case .unverifiable: String(localized: "Can't be checked on this device", bundle: .module)
        case .mismatch: String(localized: "Doesn't match the ledger", bundle: .module)
        }
    }

    private var symbol: String {
        switch status {
        case .settled: "checkmark.circle"
        case .checking: "clock"
        case .unverifiable: "questionmark.circle"
        case .mismatch: "exclamationmark.triangle"
        }
    }
}
#endif
