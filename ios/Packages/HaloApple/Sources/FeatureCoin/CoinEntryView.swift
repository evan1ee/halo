#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// What one chain entry did, in the wallet's words: its kind, who it moved points from and to, and how many.
struct CoinEntrySummary {
    let title: String
    let from: CoinAccount?
    let to: CoinAccount?
    let amount: Int64?
    let request: EventID?
    let note: String?

    init(_ entry: CoinAppliedEntry) {
        switch entry.operation {
        case .mint(let to, let amount):
            self.init(String(localized: "Added", bundle: .module), nil, to, amount)
        case .reward(let to, let amount, let reason):
            self.init(String(localized: "Reward", bundle: .module), .treasury, CoinAccount(to), amount, note: reason)
        case .systemTransfer(let to, let amount, let reason):
            self.init(String(localized: "Handed out", bundle: .module), .treasury, CoinAccount(to), amount, note: reason)
        case .transfer(let intent, let from, let to, let amount):
            self.init(String(localized: "Transfer", bundle: .module), CoinAccount(from), CoinAccount(to), amount, request: intent)
        case .burn(let intent, let from, let amount):
            self.init(String(localized: "Given back", bundle: .module), CoinAccount(from), nil, amount, request: intent)
        case .reject(let intent, let reason):
            self.init(String(localized: "Request refused", bundle: .module), nil, nil, nil, request: intent, note: reason.rawValue)
        case .update:
            self.init(String(localized: "Details changed", bundle: .module), nil, nil, nil)
        case .authority, .takeover:
            self.init(String(localized: "Coordinator changed", bundle: .module), nil, nil, nil)
        case .resolve:
            self.init(String(localized: "Split resolved", bundle: .module), nil, nil, nil)
        case .checkpoint:
            self.init(String(localized: "Checkpoint", bundle: .module), nil, nil, nil)
        case nil:
            self.init(entry.op, nil, nil, nil)
        }
    }

    private init(_ title: String, _ from: CoinAccount?, _ to: CoinAccount?, _ amount: Int64?, request: EventID? = nil,
                 note: String? = nil) {
        self.title = title
        self.from = from
        self.to = to
        self.amount = amount
        self.request = request
        self.note = note
    }
}

/// One history row, like a block explorer's list: kind and position, who to whom, the amount, and when.
struct CoinHistoryRow: View {
    let model: CoinWalletViewModel
    let entry: CoinAppliedEntry
    let currency: CoinCurrency

    var body: some View {
        let summary = CoinEntrySummary(entry)
        CoinRowLayout {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(verbatim: "\(summary.title) · #\(entry.position.seq)").font(HaloTypography.bodyEmphasis)
                if let parties = parties(summary) {
                    Text(verbatim: parties).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
            }
        } trailing: {
            VStack(alignment: .trailing, spacing: HaloSpacing.xxs) {
                if let amount = summary.amount {
                    Text(verbatim: "\(CoinAmountText.format(amount, decimals: currency.decimals)) \(currency.code)")
                        .font(HaloTypography.body.monospacedDigit())
                }
                Text(CoinEntryText.date(entry), format: .relative(presentation: .named, unitsStyle: .abbreviated)).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
        }
    }

    private func parties(_ summary: CoinEntrySummary) -> String? {
        switch (summary.from, summary.to) {
        case let (from?, to?): "\(CoinEntryText.name(from, model)) → \(CoinEntryText.name(to, model))"
        case let (nil, to?): CoinEntryText.name(to, model)
        case let (from?, nil): CoinEntryText.name(from, model)
        case (nil, nil): nil
        }
    }
}

@MainActor
enum CoinEntryText {
    nonisolated static func date(_ entry: CoinAppliedEntry) -> Date { Date(timeIntervalSince1970: Double(entry.timestamp) / 1000) }

    static func name(_ account: CoinAccount, _ model: CoinWalletViewModel) -> String {
        account.user.map { model.name(of: $0) } ?? String(localized: "Not handed out", bundle: .module)
    }
}

/// One entry of a ledger on its own page, like a block explorer's transaction page: what it did, its standing
/// on this device's verified chain, and every identifier that ties it to the chain, each one copyable. Reached from a history
/// row or a transfer notice's "View in Wallet".
public struct CoinEntryView: View {
    @Bindable var model: CoinWalletViewModel
    let id: EventID
    @State private var seq: Int64
    @State private var copiedFieldID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// From a notice there is no ledger page beneath, so this page links to it.
    var linksLedger = false

    public init(model: CoinWalletViewModel, id: EventID, seq: Int64) {
        self.model = model
        self.id = id
        _seq = State(initialValue: seq)
        self.linksLedger = true
    }

    init(model: CoinWalletViewModel, id: EventID, seq: Int64, linksLedger: Bool) {
        self.model = model
        self.id = id
        _seq = State(initialValue: seq)
        self.linksLedger = linksLedger
    }

    public var body: some View {
        content
            .navigationTitle(String(localized: "Entry #\(seq)", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .haloFeedback(.success, trigger: copiedFieldID)
            .task(id: copiedFieldID) {
                guard copiedFieldID != nil else { return }
                try? await Task.sleep(for: .seconds(1.5))
                copiedFieldID = nil
            }
            .task {
                if model.ledger(id) == nil { await model.open(id) }
                await model.run()
            }
    }

    @ViewBuilder
    private var content: some View {
        if let ledger = model.ledger(id), let index = ledger.state.history.firstIndex(where: { $0.position.seq == seq }) {
            page(ledger, ledger.state.history[index], previous: index > 0 ? ledger.state.history[index - 1] : nil,
                 later: ledger.state.history.count - 1 - index)
        } else if model.content == .loading || model.ledger(id) != nil {
            // The ledger is here but hasn't reached this entry yet: the notice was faster than this device's copy.
            VStack(spacing: HaloSpacing.s) {
                ProgressView()
                Text("Waiting for this entry to reach your copy of the ledger…", bundle: .module)
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView(String(localized: "These points are gone", bundle: .module), systemImage: "circle.slash")
        }
    }

    private func page(_ ledger: CoinWalletLedger, _ entry: CoinAppliedEntry, previous: CoinAppliedEntry?, later: Int) -> some View {
        let currency = ledger.state.currency
        let summary = CoinEntrySummary(entry)
        return HaloGroupedList {
            Section {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text(summary.title).font(HaloTypography.meta.weight(.medium)).foregroundStyle(HaloColor.textSecondary)
                    if let amount = summary.amount {
                        Text(verbatim: "\(CoinAmountText.format(amount, decimals: currency.decimals)) \(currency.code)")
                            .font(HaloTypography.title.monospacedDigit())
                    }
                    Label(String(localized: "Verified on this device", bundle: .module), systemImage: "checkmark.seal.fill")
                        .font(HaloTypography.meta.weight(.semibold))
                        .foregroundStyle(HaloColor.success)
                }
                .padding(.vertical, HaloSpacing.xs)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("coin-entry-summary")
            }

            Section(String(localized: "Overview", bundle: .module)) {
                field(String(localized: "Entry", bundle: .module)) {
                    Text(later == 0 ? String(localized: "#\(entry.position.seq), the latest", bundle: .module)
                                    : String(localized: "#\(entry.position.seq), \(later) after it", bundle: .module))
                }
                field(String(localized: "Time", bundle: .module)) {
                    Text(CoinEntryText.date(entry).formatted(date: .abbreviated, time: .standard))
                }
                if let from = summary.from { person(String(localized: "From", bundle: .module), from) }
                if let to = summary.to { person(String(localized: "To", bundle: .module), to) }
                if let amount = summary.amount {
                    field(String(localized: "Amount", bundle: .module)) {
                        Text(verbatim: "\(CoinAmountText.format(amount, decimals: currency.decimals)) \(currency.code) (\(currency.name))")
                    }
                }
                if let note = summary.note, !note.isEmpty {
                    field(String(localized: "Note", bundle: .module)) { Text(verbatim: note) }
                }
                if ledger.state.status != .complete {
                    field(String(localized: "Ledger", bundle: .module)) { CoinStatusLabel(status: ledger.state.status) }
                }
            }

            Section {
                code(String(localized: "Entry hash", bundle: .module), entry.position.hash, id: "coin-entry-hash")
                if let previous {
                    code(String(localized: "Previous hash", bundle: .module), previous.position.hash, id: "coin-entry-previous")
                } else {
                    field(String(localized: "Previous", bundle: .module)) {
                        Text("The ledger's start", bundle: .module)
                    }
                }
                code(String(localized: "Event", bundle: .module), entry.position.eventID.rawValue, id: "coin-entry-event")
                if let request = summary.request {
                    code(String(localized: "Request", bundle: .module), request.rawValue, id: "coin-entry-request")
                }
                person(String(localized: "Written by", bundle: .module), CoinAccount(entry.sender))
            } header: {
                Text("Chain", bundle: .module)
            } footer: {
                Text("Each entry's hash covers the one before it. This device checked the whole chain up to here itself; a chat message can't change it.", bundle: .module)
            }

            Section(String(localized: "Ledger", bundle: .module)) {
                let points = "\(currency.name) (\(currency.code))"
                field(String(localized: "Points", bundle: .module)) { Text(verbatim: points) }
                if let room = ledger.roomName { field(String(localized: "Chat", bundle: .module)) { Text(verbatim: room) } }
                person(String(localized: "Coordinator", bundle: .module), CoinAccount(ledger.state.coordinator.user))
                code(String(localized: "Ledger ID", bundle: .module), ledger.id.rawValue, id: "coin-entry-ledger")
                if linksLedger {
                    NavigationLink {
                        CoinLedgerDetailView(model: model, id: id, focus: seq)
                    } label: {
                        Text("Open the whole ledger", bundle: .module)
                    }
                    .accessibilityIdentifier("coin-entry-open-ledger")
                }
            }

            Section { CoinLegalFooter() }
        }
        .accessibilityIdentifier("coin-entry-detail")
        .toolbar {
            // In the navigation bar, aligned with newest-first history: up = newer, down = older.
            ToolbarItemGroup(placement: .topBarTrailing) {
                neighbour(ledger, seq: seq + 1, symbol: "chevron.up", label: String(localized: "Newer entry", bundle: .module))
                neighbour(ledger, seq: seq - 1, symbol: "chevron.down", label: String(localized: "Older entry", bundle: .module))
            }
        }
    }

    /// Updates the displayed entry in place without stacking pages; disabled at either end.
    @ViewBuilder
    private func neighbour(_ ledger: CoinWalletLedger, seq target: Int64, symbol: String, label: String) -> some View {
        if ledger.state.history.contains(where: { $0.position.seq == target }) {
            Button {
                self.seq = target
            } label: {
                Image(systemName: symbol)
            }
            .accessibilityLabel(label)
        } else {
            Image(systemName: symbol).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
    }

    private func field(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        CoinRowLayout {
            Text(title).foregroundStyle(HaloColor.textSecondary)
        } trailing: {
            value().multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func person(_ title: String, _ account: CoinAccount) -> some View {
        CoinRowLayout {
            Text(title).foregroundStyle(HaloColor.textSecondary)
        } trailing: {
            VStack(alignment: .trailing, spacing: HaloSpacing.xxs) {
                Text(verbatim: CoinEntryText.name(account, model))
                if let user = account.user {
                    Text(verbatim: user.rawValue).font(HaloTypography.meta.monospaced()).foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    /// A long identifier: one monospaced line cut in the middle (never hyphenated, which would read as part of it), selectable,
    /// with a copy button for the whole value.
    private func code(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            HStack {
                Text(title).foregroundStyle(HaloColor.textSecondary)
                Spacer(minLength: HaloSpacing.s)
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = value
                    #endif
                    copiedFieldID = id
                    AccessibilityNotification.Announcement(String(localized: "\(title) copied", bundle: .module)).post()
                } label: {
                    Image(systemName: copiedFieldID == id ? "checkmark" : "doc.on.doc")
                        .haloSymbolReplace(reduceMotion: reduceMotion)
                        .foregroundStyle(copiedFieldID == id ? HaloColor.success : HaloColor.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .padding(-HaloSpacing.s)
                .buttonStyle(.borderless)
                .accessibilityLabel(String(localized: "Copy \(title)", bundle: .module))
            }
            Text(verbatim: value)
                .font(HaloTypography.meta.monospaced())
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .accessibilityIdentifier(id)
        }
    }
}
#endif
