#if canImport(SwiftUI)
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Money in a ledger's minor units, shown in its currency. `Decimal` only: never a floating-point amount.
enum LedgerMoney {
    /// The currency's minor-unit digits (EUR 2, JPY 0, BHD 3).
    static func digits(_ currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    static func decimal(_ minor: Int64, _ currency: String) -> Decimal {
        Decimal(minor) / pow(Decimal(10), digits(currency))
    }

    static func format(_ minor: Int64, _ currency: String) -> String {
        decimal(minor, currency).formatted(.currency(code: currency))
    }

    /// The minor units of `amount`, or nil when it has more decimals than the currency or isn't positive.
    static func minor(_ amount: Decimal, _ currency: String) -> Int64? {
        guard amount > 0 else { return nil }
        let scaled = amount * pow(Decimal(10), digits(currency))
        var rounded = Decimal(), copy = scaled
        NSDecimalRound(&rounded, &copy, 0, .plain)
        guard rounded == scaled, rounded <= Decimal(LedgerModule.maximumAmountMinor) else { return nil }
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// Currencies offered for a new ledger: the reader's own first.
    static var choices: [String] {
        let common = ["EUR", "USD", "GBP", "CHF", "JPY", "CNY", "HKD", "TWD", "SGD", "AUD", "CAD", "SEK", "NOK", "DKK", "PLN", "INR", "KRW", "BRL", "MXN"]
        let own = Locale.current.currency?.identifier
        return (own.map { [$0] } ?? []) + common.filter { $0 != own }
    }
}

/// A shared-expenses ledger in its bubble: title, total, where the reader stands, and the first settle-up payments.
struct LedgerCardView: View {
    let root: EventID
    let state: LedgerModule.State
    let model: TimelineViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var me: UserID? { model.interactive.ownUserID }
    private var myBalance: Int64? { me.flatMap { state.balances[$0] } }

    private var ledgerAccentForeground: Color {
        let tone: FeatureIconTone = .green
        let highContrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast) == .increased
        return tone.foregroundColor(dark: colorScheme == .dark, highContrast: highContrast)
    }

    private var ledgerAccentBackground: Color {
        let tone: FeatureIconTone = .green
        return tone.backgroundColor(dark: colorScheme == .dark)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .center, spacing: HaloSpacing.s) {
                FeatureIconBadge(systemName: "dollarsign.circle.fill", tone: .green, size: 30)
                Text(state.title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: HaloSpacing.xs)
                Text(verbatim: state.currency)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(ledgerAccentForeground)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xxs)
                    .background(ledgerAccentBackground, in: .capsule)
            }

            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(position)
                    .font(HaloTypography.headline.monospacedDigit())
                    .foregroundStyle(positionColor)
                    .accessibilityIdentifier("ledger-position")
                Text("Total \(LedgerMoney.format(state.totalSpentMinor, state.currency))", bundle: .module)
                    .font(HaloTypography.meta.monospacedDigit())
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityIdentifier("ledger-total")
            }
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                HaloColor.bgPrimary.opacity(0.65),
                in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
            )

            if !state.settleUp.isEmpty {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    ForEach(Array(state.settleUp.prefix(3).enumerated()), id: \.offset) { _, transfer in
                        Text(LedgerText.transfer(transfer, currency: state.currency, model: model))
                            .font(HaloTypography.caption.monospacedDigit())
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                    if state.settleUp.count > 3 {
                        Text("\(state.settleUp.count - 3) more", bundle: .module)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }

            ListFailures(root: root, model: model)

            HStack(spacing: HaloSpacing.s) {
                if state.entries.isEmpty {
                    Text("No expenses yet", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Spacer(minLength: 0)
                Button { model.interactive.activeSheet = .ledger(root) } label: {
                    HStack(spacing: HaloSpacing.xxs) {
                        Text("Open ledger", bundle: .module)
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.captionEmphasis)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.haloSecondary(.small))
                .accessibilityIdentifier("ledger-open")
            }
        }
        .frame(minWidth: 230, maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 280, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ledger-card")
    }

    private var positionColor: Color {
        guard let balance = myBalance else { return HaloColor.textPrimary }
        if balance > 0 { return HaloColor.success }
        if balance < 0 { return HaloColor.attention }
        return HaloColor.textPrimary
    }

    private var position: String {
        guard let balance = myBalance else {
            return state.balances.isEmpty ? String(localized: "Settled up", bundle: .module) : String(localized: "You're even", bundle: .module)
        }
        let amount = LedgerMoney.format(abs(balance), state.currency)
        return balance > 0 ? String(localized: "You're owed \(amount)", bundle: .module) : String(localized: "You owe \(amount)", bundle: .module)
    }
}

enum LedgerText {
    @MainActor static func transfer(_ transfer: LedgerModule.Transfer, currency: String, model: any InteractiveListHost) -> String {
        let me = model.interactive.ownUserID
        let from = transfer.from == me ? String(localized: "You", bundle: .module) : ListText.name(transfer.from, in: model)
        let to = transfer.to == me ? String(localized: "you", bundle: .module) : ListText.name(transfer.to, in: model)
        return String(localized: "\(from) → \(to): \(LedgerMoney.format(transfer.amountMinor, currency))", bundle: .module)
    }
}

/// The whole ledger: who pays whom, every entry (voided ones struck through, swipe to void), Add expense.
struct LedgerSheet: View {
    let root: EventID
    let model: any InteractiveListHost
    var onOpenInChat: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var addingExpense = false
    @State private var settleFeedback = 0

    private var state: LedgerModule.State? {
        guard case .ledger(let state) = model.interactiveObject(root) else { return nil }
        return state
    }
    private var me: UserID? { model.interactive.ownUserID }

    var body: some View {
        NavigationStack {
            Group {
                if let state {
                    List {
                        Section(String(localized: "Settle up", bundle: .module)) {
                            if state.settleUp.isEmpty {
                                Text("Everyone is settled up.", bundle: .module).foregroundStyle(HaloColor.textSecondary)
                            }
                            ForEach(Array(state.settleUp.enumerated()), id: \.offset) { _, transfer in
                                HStack {
                                    Text(LedgerText.transfer(transfer, currency: state.currency, model: model))
                                        .font(HaloTypography.body.monospacedDigit())
                                    Spacer(minLength: HaloSpacing.s)
                                    if transfer.from == me || transfer.to == me {
                                        Button(String(localized: "Record", bundle: .module)) {
                                            settleFeedback += 1
                                            Task { await model.interactive.settle(from: transfer.from, to: transfer.to, amountMinor: transfer.amountMinor, in: root) }
                                        }
                                        .buttonStyle(.haloSecondary(.small))
                                        .accessibilityHint(String(localized: "Records that this was paid outside Halo", bundle: .module))
                                        .accessibilityIdentifier("ledger-record")
                                    }
                                }
                            }
                        }
                        Section {
                            if state.entries.isEmpty {
                                Text("No expenses yet. Tap Add expense below to start.", bundle: .module)
                                    .font(HaloTypography.meta)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                            ForEach(state.entries.reversed()) { entry in
                                LedgerEntryRow(entry: entry, currency: state.currency, model: model)
                                    .swipeActions {
                                        if !entry.isVoided, entry.addedBy == me || state.creator == me {
                                            Button(String(localized: "Void", bundle: .module), role: .destructive) {
                                                Task { await model.interactive.void(entry, in: root) }
                                            }
                                        }
                                    }
                            }
                        } header: {
                            Text("Total \(LedgerMoney.format(state.totalSpentMinor, state.currency))", bundle: .module)
                        } footer: {
                            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                                if state.isFull { Text("This ledger is full (500 entries). Start a new one.", bundle: .module) }
                                ListFailures(root: root, model: model)
                            }
                        }
                    }
                    .haloFeedback(.success, trigger: settleFeedback)
                    .navigationTitle(state.title)
                    .toolbar {
                        ToolbarItem(placement: .bottomBar) {
                            Button { addingExpense = true } label: { Label(String(localized: "Add expense", bundle: .module), systemImage: "plus") }
                                .buttonStyle(.haloPrimary(.compact))
                                .disabled(state.isFull)
                                .accessibilityIdentifier("ledger-add-expense")
                        }
                    }
                    .sheet(isPresented: $addingExpense) {
                        ExpenseComposer(root: root, currency: state.currency, model: model)
                    }
                } else {
                    ContentUnavailableView(String(localized: "This ledger is no longer loaded", bundle: .module), systemImage: "dollarsign.circle")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onOpenInChat {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(localized: "Show in chat", bundle: .module)) {
                            dismiss()
                            onOpenInChat()
                        }
                        .accessibilityIdentifier("sheet-open-in-chat")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { dismiss() } }
            }
            .onAppear { model.loadMembersIfNeeded() }
        }
    }
}

struct LedgerEntryRow: View {
    let entry: LedgerModule.Entry
    let currency: String
    let model: any InteractiveListHost

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch entry.value {
            case .expense(let expense):
                HStack {
                    Text(expense.description).font(HaloTypography.body)
                    Spacer(minLength: HaloSpacing.s)
                    Text(LedgerMoney.format(expense.amountMinor, currency)).font(HaloTypography.body.monospacedDigit())
                }
                Text("Paid by \(name(expense.payer))", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            case .settlement(let settlement):
                HStack {
                    Text("\(name(settlement.from)) paid \(name(settlement.to))", bundle: .module).font(HaloTypography.body)
                    Spacer(minLength: HaloSpacing.s)
                    Text(LedgerMoney.format(settlement.amountMinor, currency)).font(HaloTypography.body.monospacedDigit())
                }
            }
        }
        .strikethrough(entry.isVoided)
        .opacity(entry.isVoided ? 0.5 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.isVoided ? String(localized: "Voided", bundle: .module) : "")
        .accessibilityIdentifier("ledger-entry")
    }

    private func name(_ raw: String) -> String {
        guard let user = try? UserID(raw) else { return raw }
        return user == model.interactive.ownUserID ? String(localized: "You", bundle: .module) : ListText.name(user, in: model)
    }
}

/// A new expense: amount, what for, who paid, and how it's split (equally between chosen people, or by amounts).
struct ExpenseComposer: View {
    private enum Field: Hashable { case amount, description, share(UserID) }

    let root: EventID
    let currency: String
    let model: any InteractiveListHost
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Decimal?
    @State private var description = ""
    @State private var payer: UserID?
    @State private var byAmounts = false
    @State private var between: Set<UserID> = []
    @State private var shares: [UserID: Decimal] = [:]
    @State private var sending = false
    @FocusState private var focused: Field?

    private var people: [UserID] {
        var all = model.members.map(\.user)
        if let me = model.interactive.ownUserID, !all.contains(me) { all.insert(me, at: 0) }
        return all
    }
    private var amountMinor: Int64? { amount.flatMap { LedgerMoney.minor($0, currency) } }
    private var split: LedgerModule.Split? {
        if byAmounts {
            var result: [String: Int64] = [:]
            for (user, value) in shares where value > 0 {
                guard let minor = LedgerMoney.minor(value, currency) else { return nil }
                result[user.rawValue] = minor
            }
            return result.isEmpty ? nil : .amounts(result)
        }
        return between.isEmpty ? nil : .equal(between: between.map(\.rawValue))
    }
    private var expense: LedgerModule.Expense? {
        guard let amountMinor, let payer, let split, LedgerModule.isValidText(description) else { return nil }
        return .init(id: "preview", payer: payer.rawValue, amountMinor: amountMinor, description: description, split: split)
    }
    private var isValid: Bool { expense.flatMap(LedgerModule.shares(of:)) != nil }
    private func label(_ user: UserID) -> String {
        user == model.interactive.ownUserID ? String(localized: "You", bundle: .module) : ListText.name(user, in: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Amount", bundle: .module), value: $amount, format: .currency(code: currency))
                        .keyboardType(.decimalPad)
                        .focused($focused, equals: .amount)
                        .accessibilityIdentifier("expense-amount")
                    TextField(String(localized: "What for", bundle: .module), text: $description)
                        .focused($focused, equals: .description)
                        .submitLabel(.done)
                        .accessibilityIdentifier("expense-description")
                    Picker(String(localized: "Paid by", bundle: .module), selection: $payer) {
                        ForEach(people, id: \.self) { Text(label($0)).tag(Optional($0)) }
                    }
                    .accessibilityIdentifier("expense-payer")
                }
                Section {
                    Picker(String(localized: "Split", bundle: .module), selection: $byAmounts) {
                        Text("Equally", bundle: .module).tag(false)
                        Text("By amounts", bundle: .module).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("expense-split-mode")
                    ForEach(people, id: \.self) { user in
                        if byAmounts {
                            LabeledContent(label(user)) {
                                TextField(String(localized: "Share", bundle: .module), value: Binding(get: { shares[user] }, set: { shares[user] = $0 }),
                                          format: .currency(code: currency))
                                    .keyboardType(.decimalPad)
                                    .focused($focused, equals: .share(user))
                                    .multilineTextAlignment(.trailing)
                            }
                        } else {
                            Toggle(label(user), isOn: Binding(get: { between.contains(user) },
                                                              set: { if $0 { between.insert(user) } else { between.remove(user) } }))
                                .accessibilityIdentifier("expense-between-\(user.rawValue)")
                        }
                    }
                } footer: {
                    if byAmounts, let amountMinor {
                        let sum = shares.values.compactMap { LedgerMoney.minor($0, currency) }.reduce(0, +)
                        Text("\(LedgerMoney.format(sum, currency)) of \(LedgerMoney.format(amountMinor, currency))", bundle: .module)
                            .foregroundStyle(sum == amountMinor ? HaloColor.textSecondary : HaloColor.danger)
                    } else if !byAmounts, let amountMinor, !between.isEmpty {
                        let perPerson = amountMinor / Int64(between.count)
                        Text("\(LedgerMoney.format(perPerson, currency)) each", bundle: .module)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }
            .navigationTitle(String(localized: "Add expense", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Add", bundle: .module)) {
                        guard let expense, let payer, let split else { return }
                        sending = true
                        Task {
                            if await model.interactive.addExpense(payer: payer, amountMinor: expense.amountMinor, description: description, split: split, to: root) {
                                dismiss()
                            }
                            sending = false
                        }
                    }
                    .disabled(!isValid || sending)
                    .accessibilityIdentifier("expense-add")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(String(localized: "Done", bundle: .module)) { focused = nil }
                }
            }
            .onAppear {
                model.loadMembersIfNeeded()
                payer = payer ?? model.interactive.ownUserID ?? people.first
                if between.isEmpty { between = Set(people) }
                focused = .amount
            }
            .onChange(of: people) { _, all in if between.isEmpty { between = Set(all) } }
        }
    }
}

/// A new shared-expenses ledger, from More → Create. In a room that isn't encrypted it warns once.
struct LedgerComposer: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var currency = LedgerMoney.choices[0]
    @State private var sending = false
    @State private var warning = false
    @State private var encrypted: Bool?
    @FocusState private var editingTitle: Bool

    static let warnedRoomsKey = "halo.interactive.ledgerWarnedRooms"
    private var roomKey: String { model.room?.rawValue ?? "" }
    private var alreadyWarned: Bool { (UserDefaults.standard.stringArray(forKey: Self.warnedRoomsKey) ?? []).contains(roomKey) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Name, like “Lisbon trip”", bundle: .module), text: $title)
                        .focused($editingTitle)
                        .accessibilityIdentifier("ledger-title")
                    Picker(String(localized: "Currency", bundle: .module), selection: $currency) {
                        ForEach(LedgerMoney.choices, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    .accessibilityIdentifier("ledger-currency")
                } footer: {
                    Text("Everyone here can add what they paid. Halo shows who owes whom; it never moves money.", bundle: .module)
                }
                if encrypted == false {
                    Section {
                        Label(String(localized: "This chat isn't encrypted: the server can read these amounts.", bundle: .module), systemImage: "lock.open")
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityIdentifier("ledger-unencrypted-note")
                    }
                }
                if let error = model.interactive.sendError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                }
            }
            .navigationTitle(String(localized: "New ledger", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Create", bundle: .module)) {
                        if encrypted == false && !alreadyWarned { warning = true } else { create() }
                    }
                    .disabled(!LedgerModule.isValidText(title) || sending)
                    .accessibilityIdentifier("ledger-create")
                }
            }
            .alert(String(localized: "This chat isn't encrypted", bundle: .module), isPresented: $warning) {
                Button(String(localized: "Create anyway", bundle: .module)) {
                    var warned = UserDefaults.standard.stringArray(forKey: Self.warnedRoomsKey) ?? []
                    warned.append(roomKey)
                    UserDefaults.standard.set(warned, forKey: Self.warnedRoomsKey)
                    create()
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: {
                Text("The server can read the amounts, names and descriptions in this ledger. Use an encrypted chat to keep them private.", bundle: .module)
            }
            .onAppear { editingTitle = true }
            .task { encrypted = await model.lifecycle.isEncryptedNow() }
        }
    }

    private func create() {
        sending = true
        Task {
            if await model.interactive.createLedger(title: title, currency: currency) {
                dismiss()
                onSent()
            }
            sending = false
        }
    }
}
#endif
