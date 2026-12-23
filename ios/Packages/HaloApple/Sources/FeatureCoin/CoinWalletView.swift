#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Halo Coin's wallet: every ledger with the person's balance and its status; a ledger opens its detail.
public struct CoinWalletView: View {
    @Bindable var model: CoinWalletViewModel
    @State private var creating = false

    public init(model: CoinWalletViewModel) { self.model = model }

    public var body: some View {
        List {
            switch model.content {
            case .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .locked:
                Text("Unlock your device to see your points.", bundle: .module).foregroundStyle(HaloColor.textSecondary)
            case .failed(let message):
                Text(message).foregroundStyle(HaloColor.textSecondary)
            case .loaded where model.ledgers.isEmpty && model.declared.isEmpty:
                Text("No points yet. Start some in an encrypted chat.", bundle: .module).foregroundStyle(HaloColor.textSecondary)
            case .loaded:
                ForEach(model.ledgers) { ledger in
                    // A destination link: the app's stack holds its own typed routes, so a value link (EventID) pushed nothing.
                    NavigationLink { CoinLedgerDetailView(model: model, id: ledger.id) } label: { CoinLedgerRow(ledger: ledger) }
                        .accessibilityIdentifier("coin-ledger-\(ledger.state.currency.code)")
                }
                ForEach(model.declared) { declared in
                    CoinDeclaredRow(declared: declared).accessibilityIdentifier("coin-declared")
                }
            }
            Section { CoinLegalFooter() }
        }
        .haloGlassHeader(Text("Points", bundle: .module), surface: .grouped)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: {
                    Label(String(localized: "New points", bundle: .module), systemImage: "plus")
                }
                .accessibilityIdentifier("coin-create")
            }
        }
        .sheet(isPresented: $creating) { CoinCreateSheet(model: model) }
        .task { await model.run() }
        .accessibilityIdentifier("coin-wallet")
    }
}

/// A name beside its value; at the accessibility text sizes the value goes under the name, so neither is cut.
struct CoinRowLayout<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            leading
            if !size.isAccessibilitySize { Spacer(minLength: HaloSpacing.s) }
            trailing
        }
    }
}

struct CoinLedgerRow: View {
    let ledger: CoinWalletLedger

    var body: some View {
        CoinRowLayout {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text(ledger.state.currency.name).font(HaloTypography.body.weight(.semibold))
                if let room = ledger.roomName { Text(room).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary) }
                if ledger.state.status != .complete { CoinStatusLabel(status: ledger.state.status) }
            }
        } trailing: {
            CoinBalanceText(balance: ledger.myBalance, currency: ledger.state.currency)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A balance with its code, or "Not known" while the ledger is incomplete.
struct CoinBalanceText: View {
    let balance: Int64?
    let currency: CoinCurrency

    var body: some View {
        if let balance {
            Text(verbatim: "\(CoinAmountText.format(balance, decimals: currency.decimals)) \(currency.code)").font(HaloTypography.body.monospacedDigit())
        } else {
            Text("Not known", bundle: .module).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary)
        }
    }
}

/// A declared ledger this device can't read: no name, currency or balance is known, only that it exists.
struct CoinDeclaredRow: View {
    let declared: CoinWalletDeclared

    var body: some View {
        CoinRowLayout {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Points you can't read yet", bundle: .module).font(HaloTypography.body.weight(.semibold))
                if let room = declared.roomName { Text(room).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary) }
                CoinStatusLabel(status: declared.ledger.status)
                Text(CoinWalletText.declaredExplanation).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
        } trailing: {
            Text("Not known", bundle: .module).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CoinStatusLabel: View {
    let status: CoinLedgerStatus

    var body: some View {
        Label(CoinWalletText.status(status), systemImage: status == .complete ? "checkmark.circle" : "exclamationmark.triangle")
            .font(HaloTypography.meta)
            .foregroundStyle(status == .complete ? HaloColor.textSecondary : HaloColor.warning)
    }
}

struct CoinLegalFooter: View {
    var body: some View {
        Text(CoinWalletText.noCashValue).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            .accessibilityIdentifier("coin-legal")
    }
}
#endif
