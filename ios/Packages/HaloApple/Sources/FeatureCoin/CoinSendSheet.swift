#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Sending points from a chat (the attachment panel's More tab → Give → Points): this chat's points, someone in it, an amount.
/// The person picks a name instead of typing a Matrix ID; the coordinator settles the request, and the chat then shows the
/// transfer as a notice card. A chat without points offers to start some here.
public struct CoinSendSheet: View {
    @Bindable var model: CoinWalletViewModel
    let room: RoomID
    let close: @MainActor () -> Void
    @State private var ledgerID: EventID?
    @State private var members: [CoinMember] = []
    @State private var recipient: UserID?
    @State private var amount = ""
    @State private var working = false
    @State private var creating = false
    @State private var minting = false
    @FocusState private var amountFocused: Bool

    public init(model: CoinWalletViewModel, room: RoomID, close: @escaping @MainActor () -> Void) {
        self.model = model
        self.room = room
        self.close = close
    }

    private var here: [CoinWalletLedger] { model.ledgers(in: room) }
    private var ledger: CoinWalletLedger? { here.first { $0.id == ledgerID } ?? here.first }

    public var body: some View {
        NavigationStack {
            content
                .navigationTitle(String(localized: "Send points", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Cancel", bundle: .module)) { close() }
                    }
                    if !here.isEmpty {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(String(localized: "Send", bundle: .module)) { Task { await send() } }
                                .disabled(working || ledger?.canSend != true || recipient == nil || amount.isEmpty)
                                .accessibilityIdentifier("coin-send-confirm")
                        }
                    }
                }
        }
        .task {
            members = await model.environment.members(room)
            await model.run()
        }
        .onAppear { model.actionError = nil }
        .sheet(isPresented: $creating) { CoinCreateSheet(model: model, room: room) }
        .sheet(isPresented: $minting) {
            if let ledger {
                CoinActionSheet(model: model, id: ledger.id, action: .mint)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let ledger {
            form(ledger)
        } else if model.content == .loading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label(String(localized: "No points in this chat", bundle: .module), systemImage: "circle.hexagongrid")
            } description: {
                Text("Start points here, add some, then send them to people in this chat.", bundle: .module)
            } actions: {
                Button(String(localized: "Start points here", bundle: .module)) { creating = true }
                    .buttonStyle(.haloPrimary)
                    .accessibilityIdentifier("coin-send-start")
            }
        }
    }

    private func form(_ ledger: CoinWalletLedger) -> some View {
        let currency = ledger.state.currency
        return HaloGroupedForm {
            Section(String(localized: "Points", bundle: .module)) {
                if here.count > 1 {
                    // A menu with its own label, which wraps at the accessibility text sizes (a menu picker's label is cut).
                    Menu {
                        Picker(String(localized: "Points", bundle: .module), selection: Binding(get: { ledger.id }, set: { ledgerID = $0 })) {
                            ForEach(here) { Text(verbatim: "\($0.state.currency.name) (\($0.state.currency.code))").tag($0.id) }
                        }
                    } label: {
                        HStack {
                            Text(verbatim: currency.name).multilineTextAlignment(.leading)
                            Spacer(minLength: HaloSpacing.s)
                            Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("coin-send-ledger")
                } else {
                    Text(verbatim: currency.name).font(HaloTypography.bodyEmphasis)
                }
                LabeledContent(String(localized: "You have", bundle: .module)) {
                    CoinBalanceText(balance: ledger.myBalance, currency: currency)
                }
                .accessibilityIdentifier("coin-send-balance")
                if !ledger.canSend {
                    Text(why(ledger)).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    if ledger.canMint {
                        Button {
                            minting = true
                        } label: {
                            Label(String(localized: "Add points", bundle: .module), systemImage: "plus.circle")
                        }
                        .accessibilityIdentifier("coin-send-mint")
                    }
                }
            }
            Section(String(localized: "To", bundle: .module)) {
                if members.isEmpty {
                    Text("No one else is in this chat yet.", bundle: .module).foregroundStyle(HaloColor.textSecondary)
                }
                ForEach(members) { member in
                    Button {
                        recipient = member.id
                        amountFocused = true
                    } label: {
                        HStack(spacing: HaloSpacing.s) {
                            CoinMemberAvatar(name: member.name)
                            Text(verbatim: member.name).foregroundStyle(HaloColor.textPrimary)
                            Spacer(minLength: HaloSpacing.s)
                            if recipient == member.id {
                                Image(systemName: "checkmark").foregroundStyle(HaloColor.accent).accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityAddTraits(recipient == member.id ? .isSelected : [])
                    .accessibilityIdentifier("coin-send-to-\(member.name)")
                }
            }
            Section(String(localized: "Amount", bundle: .module)) {
                HStack(alignment: .firstTextBaseline) {
                    TextField(String(localized: "Amount", bundle: .module), text: $amount)
                        .keyboardType(currency.decimals > 0 ? .decimalPad : .numberPad)
                        .font(HaloTypography.title.monospacedDigit())
                        .focused($amountFocused)
                        .accessibilityIdentifier("coin-amount")
                    Text(verbatim: currency.code).font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.textSecondary)
                }
                if let error = model.actionError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("coin-action-error")
                }
            }
            Section {
                Text("The person who runs these points settles each request. The chat shows it once it's settled.", bundle: .module)
                    .font(HaloTypography.meta)
                CoinLegalFooter()
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(String(localized: "Done", bundle: .module)) { amountFocused = false }
            }
        }
    }

    /// Why sending is off: nothing to send, or the ledger's status.
    private func why(_ ledger: CoinWalletLedger) -> String {
        if ledger.state.status == .complete { return String(localized: "You have none of these points to send.", bundle: .module) }
        return CoinWalletText.status(ledger.state.status)
    }

    private func send() async {
        guard let ledger, let recipient else { return }
        working = true
        defer { working = false }
        if await model.send(amount, to: recipient.rawValue, in: ledger.id) { close() }
    }
}
#endif
