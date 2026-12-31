import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The two tabs of a chat's details.
public enum RoomDetailsTab: Hashable, Sendable { case info, dashboard }

/// Whom a card or a debt is with: their name in this chat, else the first part of their ID.
struct RoomDashboardNames {
    let members: [RoomMemberInfo]

    func callAsFunction(_ user: UserID) -> String {
        if let name = members.first(where: { $0.userID == user.rawValue })?.displayName, !name.isEmpty { return name }
        return String(user.rawValue.dropFirst().prefix { $0 != ":" })
    }
}

/// The Dashboard tab: what is still open in this chat, one section per kind, each row leading to its message.
struct RoomDashboardView: View {
    let dashboard: RoomDashboardModel
    let details: RoomDetailsViewModel
    let names: RoomDashboardNames
    let showInChat: @MainActor (EventID) -> Void
    let openBadges: (@MainActor () -> Void)?
    @State private var expanded: Set<RoomDashboard.Highlight.Kind> = []

    /// Rows a section shows before "Show all".
    private static let preview = 3

    private var board: RoomDashboard { dashboard.dashboard }
    private var isLoaded: Bool { dashboard.itemsStatus == .loaded && dashboard.pollsStatus == .loaded && dashboard.badgesStatus == .loaded }

    var body: some View {
        HaloGroupedList {
            status(dashboard.itemsStatus, loading: String(localized: "Loading lists, expenses and cards", bundle: .module),
                   locked: String(localized: "Unlock to see lists, expenses and cards", bundle: .module),
                   failed: String(localized: "Couldn't load lists, expenses and cards", bundle: .module))
            if board.isEmpty && isLoaded {
                EmptyState(icon: "checkmark.circle", title: String(localized: "Nothing open", bundle: .module),
                           message: String(localized: "To-dos, expenses, polls, cards and badges sent in this chat appear here until they are done.", bundle: .module))
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("dashboard-empty")
            }
            section(.todos, String(localized: "To-dos", bundle: .module), board.lists) { list in
                RoomDashboardRow(todo: list, today: DueDay(Date())) { showInChat(list.id) }.accessibilityIdentifier("dashboard-todo")
            }
            section(.expenses, String(localized: "Expenses", bundle: .module), board.expenses) { expense in
                RoomDashboardRow(expense: expense, names: names) { showInChat(expense.id) }.accessibilityIdentifier("dashboard-expense")
            }
            polls
            section(.cards, String(localized: "Cards", bundle: .module), board.cards) { card in
                RoomDashboardRow(card: card, names: names) { showInChat(card.id) }.accessibilityIdentifier("dashboard-card")
            }
            badges
            media
        }
        .contentMargins(.top, HaloSpacing.s, for: .scrollContent)
        .refreshable {
            await dashboard.refresh()
            await details.loadRecentMedia()
        }
        .haloTopFade(.grouped)
        .task { await dashboard.open() }
        .accessibilityIdentifier("roomDashboard")
    }

    // MARK: Sections

    @ViewBuilder
    private func section<Item: Identifiable>(_ kind: RoomDashboard.Highlight.Kind, _ title: String, _ items: [Item],
                                             row: @escaping (Item) -> some View) -> some View {
        if !items.isEmpty { Section(title) { rows(kind, items, row: row) } }
    }

    @ViewBuilder
    private func rows<Item: Identifiable>(_ kind: RoomDashboard.Highlight.Kind, _ items: [Item], row: @escaping (Item) -> some View) -> some View {
        ForEach(expanded.contains(kind) ? items : Array(items.prefix(Self.preview))) { row($0) }
        if items.count > Self.preview, !expanded.contains(kind) {
            Button(String(localized: "Show all \(items.count)", bundle: .module)) { _ = expanded.insert(kind) }
                .accessibilityIdentifier("dashboard-show-all")
        }
    }

    /// Polls aren't in the index: what hasn't been searched is said, not left out silently.
    @ViewBuilder private var polls: some View {
        let canLookFurther = dashboard.pollsStatus == .loaded && dashboard.hasOlderPolls
        if !board.polls.isEmpty || dashboard.pollsStatus != .loaded || canLookFurther {
            Section {
                status(dashboard.pollsStatus, loading: String(localized: "Loading polls", bundle: .module),
                       locked: String(localized: "Unlock to see polls", bundle: .module), failed: String(localized: "Couldn't load polls", bundle: .module))
                rows(.polls, board.polls) { poll in
                    RoomDashboardRow(poll: poll) { showInChat(poll.id) }.accessibilityIdentifier("dashboard-poll")
                }
                if canLookFurther {
                    Button { Task { await dashboard.lookForOlderPolls() } } label: {
                        HStack {
                            Text("Look for older polls", bundle: .module)
                            if dashboard.isLookingForPolls {
                                Spacer()
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(dashboard.isLookingForPolls)
                    .accessibilityIdentifier("dashboard-older-polls")
                }
            } header: {
                Text("Polls", bundle: .module)
            } footer: {
                if canLookFurther { Text("Only recent messages were searched for polls.", bundle: .module) }
            }
        }
    }

    @ViewBuilder private var badges: some View {
        if !board.badges.isEmpty || dashboard.badgesStatus != .loaded {
            Section(String(localized: "Badges", bundle: .module)) {
                status(dashboard.badgesStatus, loading: String(localized: "Loading badges", bundle: .module),
                       locked: String(localized: "Unlock to see badges", bundle: .module), failed: String(localized: "Couldn't load badges", bundle: .module))
                rows(.badges, board.badges.waiting) { grant in
                    RoomDashboardRow(badge: grant.definition.definition.name, from: names(grant.issuer)) { openBadges?() }.accessibilityIdentifier("dashboard-badge")
                }
                if board.badges.held > 0 {
                    RoomDashboardRow(badgesHeld: board.badges.held, byMe: board.badges.heldByMe) { openBadges?() }.accessibilityIdentifier("dashboard-badges-held")
                }
            }
        }
    }

    private var media: some View {
        Section(String(localized: "Media", bundle: .module)) {
            NavigationLink {
                RoomMediaGalleryView(model: details)
            } label: {
                RoomPhotosCard(photos: details.recentPhotos) { await details.galleryThumbnailData(for: $0, pixels: 400) }
            }
            .accessibilityIdentifier("dashboard-media")
        }
    }

    // MARK: Status

    /// A source that isn't there says so in its place; what it read before stays below.
    @ViewBuilder
    private func status(_ status: RoomDashboardModel.Status, loading: String, locked: String, failed: String) -> some View {
        switch status {
        case .loaded:
            EmptyView()
        case .loading:
            HStack(spacing: HaloSpacing.s) {
                ProgressView()
                Text(loading)
            }
            .font(HaloTypography.meta)
            .foregroundStyle(HaloColor.textSecondary)
        case .locked:
            Label(locked, systemImage: "lock")
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
        case .failed(let error):
            ErrorState(layout: .inline, title: failed, message: HaloErrorCopy.message(for: error)) { Task { await dashboard.refresh() } }
        }
    }
}

/// One open thing: its kind, its name, how it stands, and the way to it.
struct RoomDashboardRow: View {
    enum Emphasis { case none, waiting, late }

    let symbol: String
    let tone: FeatureIconTone
    let title: String
    let detail: String?
    var value: String?
    var emphasis = Emphasis.none
    let action: @MainActor () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { action() } label: {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: symbol, tone: tone, size: 28)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(title)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    if let detail {
                        Text(detail)
                            .font(emphasis == .none ? HaloTypography.meta : HaloTypography.meta.weight(.semibold))
                            .foregroundStyle(color)
                    }
                    if typeSize.isAccessibilitySize { amount }
                }
                Spacer(minLength: HaloSpacing.s)
                if !typeSize.isAccessibilitySize { amount }
                Image(systemName: "chevron.forward")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.haloPressRow)
    }

    @ViewBuilder private var amount: some View {
        if let value {
            Text(value).font(HaloTypography.meta.monospacedDigit()).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private var color: Color {
        switch emphasis {
        case .none: HaloColor.textSecondary
        case .waiting: HaloColor.accent
        case .late: HaloColor.danger
        }
    }
}

extension RoomDashboardRow {
    init(todo list: RoomDashboard.TodoList, today: DueDay, action: @escaping @MainActor () -> Void) {
        let isLate = list.due.map { $0 < today } ?? false
        let open = String(localized: "\(list.openCount) of \(list.totalCount) open", bundle: .module)
        let due = list.due.map { isLate ? $0.title(today: today, isDone: false) : String(localized: "Due: \($0.title(today: today))", bundle: .module) }
        self.init(symbol: "checklist", tone: .teal, title: list.title, detail: [open, due].compactMap(\.self).joined(separator: " · "),
                  emphasis: isLate ? .late : .none, action: action)
    }

    init(expense: RoomDashboard.Expense, names: RoomDashboardNames, action: @escaping @MainActor () -> Void) {
        func money(_ amount: Int64) -> String { MinorUnits.format(amount, expense.currency) }
        let detail = switch expense.standing {
        case _ where expense.isEmpty: String(localized: "No expenses yet", bundle: .module)
        case .owed(let amount): String(localized: "You're owed \(money(amount))", bundle: .module)
        case .owes(let amount, let creditor?): String(localized: "You owe \(names(creditor)) \(money(amount))", bundle: .module)
        case .owes(let amount, nil): String(localized: "You owe \(money(amount))", bundle: .module)
        case .square, .settled: String(localized: "Nothing for you to settle", bundle: .module)
        }
        self.init(symbol: "dollarsign.circle", tone: .green, title: expense.title, detail: detail, value: expense.isEmpty ? nil : String(localized: "Total \(money(expense.totalMinor))", bundle: .module), action: action)
    }

    init(poll: RoomPoll, action: @escaping @MainActor () -> Void) {
        let voters = poll.details.totalVoters, voted = !poll.details.ownSelectedIDs.isEmpty
        let mine = voted ? String(localized: "You voted", bundle: .module) : String(localized: "You haven't voted", bundle: .module)
        let everyone = voters == 0 ? String(localized: "No votes yet", bundle: .module) : String(localized: "\(voters) people voted", bundle: .module)
        self.init(symbol: "chart.bar.xaxis", tone: .blue, title: poll.details.question, detail: voters == 0 ? everyone : "\(mine) · \(everyone)",
                  emphasis: voted ? .none : .waiting, action: action)
    }

    init(card: RoomDashboard.Card, names: RoomDashboardNames, action: @escaping @MainActor () -> Void) {
        let name = names(card.counterpart)
        let state = switch card.group {
        case .waitingForMe: String(localized: "Waiting for you", bundle: .module)
        case .ready where card.isFromMe: String(localized: "\(name) can use it", bundle: .module)
        case .ready: String(localized: "Ready to use, from \(name)", bundle: .module)
        default: String(localized: "Waiting for \(name)", bundle: .module)
        }
        let expiry = card.expiresAt.map { String(localized: "Expires \($0.formatted(.dateTime.month().day()))", bundle: .module) }
        self.init(symbol: "giftcard", tone: .violet, title: card.title, detail: [state, expiry].compactMap(\.self).joined(separator: " · "),
                  emphasis: card.group == .waitingForMe ? .waiting : .none, action: action)
    }

    init(badge name: String, from issuer: String, action: @escaping @MainActor () -> Void) {
        self.init(symbol: "rosette", tone: .amber, title: name, detail: String(localized: "\(issuer) gave you this. Accept it?", bundle: .module), emphasis: .waiting, action: action)
    }

    init(badgesHeld count: Int, byMe mine: Int, action: @escaping @MainActor () -> Void) {
        self.init(symbol: "rosette", tone: .amber, title: String(localized: "\(count) badges held here", bundle: .module),
                  detail: mine > 0 ? String(localized: "\(mine) of them yours", bundle: .module) : nil, action: action)
    }
}
