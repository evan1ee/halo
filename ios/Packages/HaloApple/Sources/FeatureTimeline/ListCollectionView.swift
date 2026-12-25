#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The To-dos page, or the Expenses page: everything of that kind from every chat, edited with the same sheets as in a chat.
public struct ListCollectionView: View {
    private var model: ListCollectionViewModel
    private let openInChat: @MainActor (RoomID, EventID) -> Void
    @State private var opened: ListCollection.Entry?
    @State private var showsDone = false

    /// Unticked items a to-do card shows before "+n more".
    private static let preview = 2

    public init(model: ListCollectionViewModel, openInChat: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.model = model
        self.openInChat = openInChat
    }

    public var body: some View {
        content
            .background(HaloColor.bgPrimary)
        .haloGlassHeader(model.kind == .todos ? Text("To-dos", bundle: .module) : Text("Expenses", bundle: .module), surface: .bgPrimary)
        .sheet(item: $opened) { entry in
            sheet(entry).presentationDetents([.medium, .large])
        }
        .task { await model.run() }
        .accessibilityIdentifier(model.kind == .todos ? "todo-collection" : "expense-collection")
    }

    @ViewBuilder private var content: some View {
        switch model.content {
        case .loading:
            LoadingState(.rows(count: 4))
                .padding(.horizontal, HaloSpacing.l)
        case .locked:
            EmptyState(
                icon: "lock",
                title: model.kind == .todos ? String(localized: "Unlock to see your to-dos", bundle: .module) : String(localized: "Unlock to see your expenses", bundle: .module)
            )
        case .failed(let message):
            ErrorState(
                title: model.kind == .todos ? String(localized: "Couldn't load to-dos", bundle: .module) : String(localized: "Couldn't load expenses", bundle: .module),
                message: message
            ) {
                Task { await model.refresh() }
            }
        case .loaded:
            if model.visible.isEmpty {
                EmptyState(
                    icon: model.kind == .todos ? "checklist" : "dollarsign.circle",
                    title: model.kind == .todos ? String(localized: "No to-dos yet", bundle: .module) : String(localized: "No expenses yet", bundle: .module),
                    message: String(localized: "Ones sent in your chats appear here.", bundle: .module)
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: HaloSpacing.m) {
                        ForEach(model.unfinished) { entry in card(entry) }
                        if !model.finished.isEmpty { done }
                    }
                    .padding(HaloSpacing.l)
                }
                .refreshable { await model.refresh() }
            }
        }
    }

    @ViewBuilder private func sheet(_ entry: ListCollection.Entry) -> some View {
        let openAction: () -> Void = {
            opened = nil
            openInChat(entry.room, entry.id)
        }
        switch entry.object {
        case .list: ListDetailSheet(root: entry.id, model: model.host(for: entry), onOpenInChat: openAction)
        default: LedgerSheet(root: entry.id, model: model.host(for: entry), onOpenInChat: openAction)
        }
    }

    @ViewBuilder private func card(_ entry: ListCollection.Entry) -> some View {
        Group {
            switch entry.object {
            case .list(let state): todoCard(entry, state)
            case .ledger(let state): expenseCard(entry, state)
            default: EmptyView()
            }
        }
        .padding(HaloSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HaloColor.bgSecondary, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
    }

    private func todoCard(_ entry: ListCollection.Entry, _ state: ListModule.State) -> some View {
        let host = model.host(for: entry)
        let open = state.isClosed ? [] : state.items.filter { !$0.isChecked }
        let more = open.count - Self.preview
        return VStack(alignment: .leading, spacing: HaloSpacing.s) {
            opener(entry) {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    HStack {
                        title(state.title)
                        Spacer(minLength: HaloSpacing.s)
                        meta(ListText.progress(state))
                    }
                    if !state.items.isEmpty {
                        ProgressView(value: Double(state.checkedCount), total: Double(state.items.count))
                            .tint(state.checkedCount == state.items.count ? HaloColor.success : HaloColor.accent)
                            .accessibilityHidden(true)
                    }
                }
            }
            ForEach(open.prefix(Self.preview)) { item in
                ListItemRow(item: item, root: entry.id, state: state, model: host, compact: true)
            }
            ListFailures(root: entry.id, model: host)
            let footer = [more > 0 ? String(localized: "+\(more) more", bundle: .module) : nil, model.chatNames[entry.room]]
                .compactMap(\.self).joined(separator: " · ")
            if !footer.isEmpty { opener(entry) { meta(footer) } }
        }
    }

    private func expenseCard(_ entry: ListCollection.Entry, _ state: LedgerModule.State) -> some View {
        let total = String(localized: "Total \(LedgerMoney.format(state.totalSpentMinor, state.currency))", bundle: .module)
        return opener(entry) {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                title(state.title)
                meta([model.chatNames[entry.room], total].compactMap(\.self).joined(separator: " · "))
                standingLine(entry, currency: state.currency)
                    .font(HaloTypography.bodyEmphasis.monospacedDigit())
                    .padding(.top, HaloSpacing.s)
            }
        }
    }

    @ViewBuilder private func standingLine(_ entry: ListCollection.Entry, currency: String) -> some View {
        switch model.standing(entry) {
        case .owed(let amount):
            Text("You're owed \(LedgerMoney.format(amount, currency))", bundle: .module).foregroundStyle(HaloColor.success)
        case .owes(let amount, let creditor?):
            Text("You owe \(model.name(creditor, in: entry.room)) \(LedgerMoney.format(amount, currency))", bundle: .module)
                .foregroundStyle(HaloColor.danger)
        case .owes(let amount, nil):
            Text("You owe \(LedgerMoney.format(amount, currency))", bundle: .module).foregroundStyle(HaloColor.danger)
        case .settled:
            Label(String(localized: "Settled up", bundle: .module), systemImage: "checkmark").foregroundStyle(HaloColor.textSecondary)
        case .square:
            Text("Nothing for you to settle", bundle: .module).foregroundStyle(HaloColor.textSecondary)
        case nil:
            EmptyView()
        }
    }

    /// The finished to-dos, folded away until asked for.
    @ViewBuilder private var done: some View {
        Button { showsDone.toggle() } label: {
            HStack {
                meta(String(localized: "Done (\(model.finished.count))", bundle: .module))
                Spacer()
                Image(systemName: showsDone ? "chevron.down" : "chevron.right")
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, HaloSpacing.s)
        .accessibilityIdentifier("collection-done")
        if showsDone {
            ForEach(model.finished) { entry in
                opener(entry) {
                    VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                        title(Self.title(entry.object))
                        if let chat = model.chatNames[entry.room] { meta(chat) }
                    }
                }
                .padding(HaloSpacing.m)
                .background(HaloColor.bgSecondary, in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
            }
        }
    }

    /// Opens the entry's sheet; long press for its place in the chat.
    private func opener(_ entry: ListCollection.Entry, @ViewBuilder label: () -> some View) -> some View {
        Button { opened = entry } label: { label().frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
            .buttonStyle(.plain)
            .contextMenu {
                Button(String(localized: "Show in chat", bundle: .module), systemImage: "bubble.left") { openInChat(entry.room, entry.id) }
            }
            .accessibilityIdentifier("collection-row")
    }

    private func title(_ text: String) -> some View {
        Text(text).font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.textPrimary)
    }

    private func meta(_ text: String) -> some View {
        Text(text).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
    }

    private static func title(_ object: InteractiveTimelineState.Object) -> String {
        switch object {
        case .list(let state): state.title
        case .ledger(let state): state.title
        default: ""
        }
    }
}
#endif
