#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// From a transfer notice's "View in Wallet": that entry's own page, explorer-style, which links on to the
/// whole ledger with the entry marked; without an entry, the ledger itself.
public struct CoinLedgerPage: View {
    let model: CoinWalletViewModel
    let id: EventID
    let focus: Int64?

    public init(model: CoinWalletViewModel, id: EventID, focus: Int64?) {
        self.model = model
        self.id = id
        self.focus = focus
    }

    public var body: some View {
        if let focus { CoinEntryView(model: model, id: id, seq: focus) } else { CoinLedgerDetailView(model: model, id: id) }
    }
}

/// One ledger: status with what it means, balances, history, and the actions the person's role allows.
struct CoinLedgerDetailView: View {
    @Bindable var model: CoinWalletViewModel
    let id: EventID
    var focus: Int64?
    @State private var action: CoinAction?
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.haloPaper) private var paper

    var body: some View {
        content
            // The list's own task ends while this page is on top (a pushed page hides it), so this page follows the index's
            // writes itself; otherwise what the coordinator settles never shows here. Opened on its own it also loads.
            .task {
                await model.open(id)
                await model.run()
            }
    }

    @ViewBuilder
    private var content: some View {
        if let ledger = model.ledger(id) {
            let currency = ledger.state.currency
            ScrollViewReader { proxy in HaloGroupedList {
                Section {
                    LabeledContent(String(localized: "Your balance", bundle: .module)) {
                        CoinBalanceText(balance: ledger.myBalance, currency: currency)
                    }
                    CoinStatusLabel(status: ledger.state.status)
                    if let explanation = CoinWalletText.explanation(ledger.state.status, unprovenOnly: ledger.state.isHeldByUnprovenOnly) {
                        Text(explanation).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                    if !ledger.state.pendingIntents.isEmpty {
                        Text("\(ledger.state.pendingIntents.count) requests waiting for the coordinator", bundle: .module)
                            .font(HaloTypography.meta)
                    }
                }
                Section {
                    let why = CoinWalletText.status(ledger.state.status)
                    actionButton(.send, String(localized: "Send", bundle: .module), "arrow.up.right", enabled: ledger.canSend, why: why)
                    actionButton(.burn, String(localized: "Give back", bundle: .module), "flame", enabled: ledger.canSend, why: why)
                    if ledger.isCoordinator {
                        actionButton(.mint, String(localized: "Add points", bundle: .module), "plus.circle", enabled: ledger.canMint, why: why)
                    }
                }
                if ledger.isKnown { balances(ledger, currency) }
                Section(String(localized: "History", bundle: .module)) {
                    ForEach(ledger.state.history.reversed(), id: \.position.seq) { entry in
                        // A destination link: a value link pushes nothing in the app's typed stack.
                        NavigationLink {
                            CoinEntryView(model: model, id: id, seq: entry.position.seq, linksLedger: false)
                        } label: {
                            CoinHistoryRow(model: model, entry: entry, currency: currency)
                        }
                        .accessibilityElement(children: .combine)
                        .listRowBackground(entry.position.seq == focus ? HaloColor.accent.opacity(0.15) : (paper ? HaloColor.paperCard : nil))
                        .accessibilityAddTraits(entry.position.seq == focus ? .isSelected : [])
                        .accessibilityIdentifier(entry.position.seq == focus ? "coin-history-focus" : "coin-history-\(entry.position.seq)")
                        .id(entry.position.seq)
                    }
                }
                Section { CoinLegalFooter() }
            }
            .onChange(of: ledger.state.history.count, initial: true) {
                // From a notice: the marked entry is brought into view once it is loaded.
                if let focus, ledger.state.history.contains(where: { $0.position.seq == focus }) {
                    proxy.scrollTo(focus, anchor: .center)
                }
            }
            }
            .navigationTitle(currency.name)
            .refreshable { await model.open(id) }
            .sheet(item: $action) { action in CoinActionSheet(model: model, id: id, action: action) }
            .accessibilityIdentifier("coin-ledger-detail")
        } else if model.content == .loading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView(String(localized: "These points are gone", bundle: .module), systemImage: "circle.slash")
        }
    }

    /// Every balance and the supply; only on a ledger that isn't incomplete.
    private func balances(_ ledger: CoinWalletLedger, _ currency: CoinCurrency) -> some View {
        Section(String(localized: "Balances", bundle: .module)) {
            ForEach(ledger.state.balances.sorted { $0.key < $1.key }, id: \.key) { account, balance in
                LabeledContent(account.user.map { model.name(of: $0) } ?? String(localized: "Not handed out", bundle: .module)) {
                    Text(verbatim: CoinAmountText.format(balance, decimals: currency.decimals)).monospacedDigit()
                }
            }
            LabeledContent(String(localized: "In circulation", bundle: .module)) {
                Text(verbatim: CoinAmountText.format(ledger.state.supply, decimals: currency.decimals)).monospacedDigit()
            }
        }
    }

    /// A dimmed action says why it is off: the ledger's status (VoiceOver reads it as the hint).
    private func actionButton(_ kind: CoinAction, _ title: String, _ image: String, enabled: Bool, why: String) -> some View {
        // The icons are decoration: at the accessibility text sizes the title gets the row's whole width.
        Button { action = kind } label: {
            if textSize.isAccessibilitySize { Text(title) } else { Label(title, systemImage: image) }
        }
            .disabled(!enabled)
            .accessibilityHint(enabled ? "" : why)
            .accessibilityIdentifier("coin-action-\(kind.rawValue)")
    }
}

/// A person in a sheet's list of recipients. The circle and its letter grow with the text size, like the name beside them;
/// scaled as a large title, which grows least, so the name keeps most of the row at the accessibility sizes.
struct CoinMemberAvatar: View {
    let name: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 30

    var body: some View {
        AvatarCircle(name: name, imageData: nil, size: size, showsOuterFrame: false)
    }
}

/// A text field whose hint is a whole phrase. A placeholder never wraps (it shrinks or is cut), so at the accessibility
/// text sizes the hint stands above the field as text instead.
struct CoinHintField: View {
    let hint: String
    @Binding var text: String
    var axis: Axis = .horizontal
    let identifier: String
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.haloPaper) private var paper

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            if textSize.isAccessibilitySize {
                // The field itself carries the hint as its label for VoiceOver.
                Text(hint).foregroundStyle(HaloColor.textSecondary).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            }
            TextField(hint, text: $text, prompt: textSize.isAccessibilitySize ? Text(verbatim: "") : nil, axis: axis)
                .accessibilityLabel(hint)
                .accessibilityIdentifier(identifier)
        }
    }
}

enum CoinAction: String, Identifiable {
    case send, burn, mint
    var id: String { rawValue }
}

/// Amount (and recipient) for one action; the coordinator settles requests, so "sent" means "asked for".
struct CoinActionSheet: View {
    @Bindable var model: CoinWalletViewModel
    let id: EventID
    let action: CoinAction
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var recipient = ""
    @State private var members: [CoinMember] = []
    @State private var showManualID = false
    @State private var working = false

    private var ledger: CoinWalletLedger? { model.ledger(id) }
    private var usesDecimalPad: Bool { (ledger?.state.currency.decimals ?? 2) > 0 }

    var body: some View {
        NavigationStack {
            HaloGroupedForm {
                if action != .burn {
                    Section(String(localized: "To", bundle: .module)) {
                        if action == .mint {
                            Button {
                                recipient = ""
                                showManualID = false
                            } label: {
                                HStack {
                                    Text("Treasury (not handed out)", bundle: .module)
                                        .foregroundStyle(HaloColor.textPrimary)
                                    Spacer()
                                    if recipient.isEmpty && !showManualID {
                                        Image(systemName: "checkmark").foregroundStyle(HaloColor.accent).accessibilityHidden(true)
                                    }
                                }
                            }
                            .accessibilityAddTraits(recipient.isEmpty && !showManualID ? .isSelected : [])
                        }
                        ForEach(members) { member in
                            Button {
                                recipient = member.id.rawValue
                                showManualID = false
                            } label: {
                                HStack(spacing: HaloSpacing.s) {
                                    CoinMemberAvatar(name: member.name)
                                    Text(verbatim: member.name)
                                        .foregroundStyle(HaloColor.textPrimary)
                                    Spacer()
                                    if recipient == member.id.rawValue {
                                        Image(systemName: "checkmark").foregroundStyle(HaloColor.accent).accessibilityHidden(true)
                                    }
                                }
                            }
                            .accessibilityAddTraits(recipient == member.id.rawValue ? .isSelected : [])
                        }
                        if showManualID || members.isEmpty {
                            CoinHintField(hint: String(localized: "Matrix ID, like @name:server.org", bundle: .module), text: $recipient,
                                          identifier: "coin-recipient")
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        } else {
                            Button(String(localized: "Enter Matrix ID manually…", bundle: .module)) {
                                showManualID = true
                            }
                            .font(HaloTypography.meta)
                        }
                    }
                }
                Section(String(localized: "Amount", bundle: .module)) {
                    TextField(String(localized: "Amount", bundle: .module), text: $amount)
                        .keyboardType(usesDecimalPad ? .decimalPad : .numberPad)
                        .accessibilityIdentifier("coin-amount")
                }
                if let error = model.actionError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("coin-action-error")
                }
                Section { CoinLegalFooter() }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(String(localized: "Done", bundle: .module)) {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await submit() } } label: {
                        if working { ProgressView().controlSize(.small) } else { Text("Done", bundle: .module) }
                    }
                        .disabled(working || amount.isEmpty)
                        .accessibilityIdentifier("coin-action-confirm")
                }
            }
        }
        .onAppear { model.actionError = nil }
        .task {
            if let room = ledger?.state.room {
                members = await model.environment.members(room)
            }
        }
    }

    private var title: String {
        switch action {
        case .send: String(localized: "Send", bundle: .module)
        case .burn: String(localized: "Give back", bundle: .module)
        case .mint: String(localized: "Add points", bundle: .module)
        }
    }

    private func submit() async {
        working = true
        defer { working = false }
        let done = switch action {
        case .send: await model.send(amount, to: recipient, in: id)
        case .burn: await model.burn(amount, in: id)
        case .mint: await model.mint(amount, to: recipient, in: id)
        }
        if done { dismiss() }
    }
}

/// Starts a ledger in an encrypted chat, with this device as its coordinator.
struct CoinCreateSheet: View {
    @Bindable var model: CoinWalletViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var rooms: [CoinRoomChoice] = []
    @State private var room: RoomID?
    @State private var code = ""
    @State private var name = ""
    @State private var decimals = 0
    @State private var cap = ""
    @State private var working = false

    /// `room` is chosen already when the sheet is opened from a chat.
    init(model: CoinWalletViewModel, room: RoomID? = nil) {
        self.model = model
        _room = State(initialValue: room)
    }

    var body: some View {
        NavigationStack {
            HaloGroupedForm {
                // A menu with its own label, which wraps (a menu picker's label is cut at the accessibility text sizes).
                Section(String(localized: "Chat", bundle: .module)) {
                    Menu {
                        Picker(String(localized: "Chat", bundle: .module), selection: $room) {
                            ForEach(rooms) { Text($0.name).tag(RoomID?.some($0.id)) }
                        }
                    } label: {
                        HStack {
                            Text(rooms.first { $0.id == room }?.name ?? String(localized: "Choose a chat", bundle: .module))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: HaloSpacing.s)
                            Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("coin-create-room")
                }
                CoinHintField(hint: String(localized: "Name, like Book club stars", bundle: .module), text: $name, axis: .vertical,
                              identifier: "coin-create-name")
                CoinHintField(hint: String(localized: "Code, like STAR", bundle: .module), text: $code, axis: .vertical,
                              identifier: "coin-create-code")
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                Stepper(value: $decimals, in: 0...6) { Text("Decimals: \(decimals)", bundle: .module) }
                CoinHintField(hint: String(localized: "Most there can ever be (optional)", bundle: .module), text: $cap,
                              identifier: "coin-create-cap")
                    .keyboardType(decimals > 0 ? .decimalPad : .numberPad)
                if let error = model.actionError { Text(error).foregroundStyle(HaloColor.danger) }
                Section {
                    Text("This phone settles every request for these points. Keep the app on this phone.", bundle: .module)
                        .font(HaloTypography.meta)
                    CoinLegalFooter()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "New points", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(String(localized: "Done", bundle: .module)) {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await create() } } label: {
                        if working { ProgressView().controlSize(.small) } else { Text("Create", bundle: .module) }
                    }
                        .disabled(working || room == nil)
                        .accessibilityIdentifier("coin-create-confirm")
                }
            }
            .task { rooms = await model.encryptedRooms() }
        }
        .onAppear { model.actionError = nil }
    }

    private func create() async {
        guard let room else { return }
        working = true
        defer { working = false }
        if await model.create(code: code, name: name, decimals: decimals, cap: cap, in: room) { dismiss() }
    }
}
#endif
