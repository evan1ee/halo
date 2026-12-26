#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Where a row of the Today page leads.
public enum TodayDestination: Sendable, Equatable {
    case message(RoomID, EventID, thread: EventID?)
    case chat(RoomID)
    case cards
}

/// Everything that wants the person today, from every chat: to-dos and reminders by day, cards and mentions.
public struct TodayView: View {
    private let model: TodayViewModel
    private let open: @MainActor (TodayDestination) -> Void

    public init(model: TodayViewModel, open: @escaping @MainActor (TodayDestination) -> Void) {
        self.model = model
        self.open = open
    }

    public var body: some View {
        // Each minute: "Tonight" ends, and at midnight every row has another day.
        TimelineView(.everyMinute) { context in content(at: context.date) }
            .background(HaloColor.bgPrimary)
            .haloGlassHeader(Text("Today", bundle: .module), surface: .bgPrimary)
            .overlay(alignment: .top) {
                if let error = model.error {
                    HaloToastBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                        .padding(.top, HaloSpacing.s)
                }
            }
            .task { await model.refresh() }
            .accessibilityIdentifier("today")
    }

    @ViewBuilder private func content(at now: Date) -> some View {
        if model.isEmpty(at: now) {
            EmptyState(icon: "sun.max", title: String(localized: "Nothing for today", bundle: .module),
                       message: String(localized: "To-dos with a due date and messages you ask to be reminded of appear here.", bundle: .module))
        } else {
            let agenda = model.agenda(at: now), today = DueDay(now)
            List {
                todoStatus
                section(String(localized: "Overdue", bundle: .module), agenda.overdue, today: today, now: now)
                section(String(localized: "Today", bundle: .module), agenda.today, today: today, now: now)
                if model.waitingCards > 0 { cards(model.waitingCards) }
                if !model.mentions.isEmpty { mentions(model.mentions) }
                section(String(localized: "Next 7 days", bundle: .module), agenda.week, today: today, now: now)
                section(String(localized: "Later", bundle: .module), agenda.later, today: today, now: now)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await model.refresh() }
        }
    }

    /// The to-dos can be loading, locked or failed while everything else is there.
    @ViewBuilder private var todoStatus: some View {
        switch model.todoContent {
        case .loaded:
            EmptyView()
        case .loading:
            HStack(spacing: HaloSpacing.s) {
                ProgressView()
                Text("Loading to-dos", bundle: .module)
            }
            .font(HaloTypography.meta)
            .foregroundStyle(HaloColor.textSecondary)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        case .locked:
            Label(String(localized: "Unlock to see your to-dos", bundle: .module), systemImage: "lock")
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        case .failed(let error):
            HStack {
                Label(HaloErrorCopy.message(for: error), systemImage: "exclamationmark.triangle")
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                Spacer(minLength: HaloSpacing.s)
                Button(String(localized: "Retry", bundle: .module)) { Task { await model.refresh() } }
                    .buttonStyle(.haloSecondary(.small))
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private func section(_ title: String, _ entries: [TodayAgenda.Entry], today: DueDay, now: Date) -> some View {
        if !entries.isEmpty {
            Section(title) {
                ForEach(entries) { entry in
                    Group {
                        switch entry {
                        case .todo(let todo): TodayTodoRow(todo: todo, today: today, model: model, open: open)
                        case .reminder(let reminder): TodayReminderRow(reminder: reminder, today: today, now: now, model: model, open: open)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            }
        }
    }

    private func cards(_ count: Int) -> some View {
        Section(String(localized: "Cards", bundle: .module)) {
            TodayLinkRow(symbol: "giftcard", tone: .violet, title: String(localized: "\(count) cards waiting for you", bundle: .module), detail: nil) { open(.cards) }
                .accessibilityIdentifier("today-cards")
        }
    }

    private func mentions(_ mentions: [TodayMention]) -> some View {
        Section(String(localized: "Mentions", bundle: .module)) {
            ForEach(mentions) { mention in
                TodayLinkRow(symbol: "at", tone: .blue, title: mention.name, detail: String(localized: "\(mention.count) mentions", bundle: .module)) { open(.chat(mention.room)) }
                    .accessibilityIdentifier("today-mention")
            }
        }
    }
}

/// A round button that finishes the row's entry.
private struct TodayTick: View {
    let label: String
    let isPending: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isPending {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "circle").font(HaloTypography.title3).foregroundStyle(HaloColor.textSecondary)
                }
            }
            .frame(width: 32, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isPending)
        .accessibilityLabel(label)
        .accessibilityValue(isPending ? String(localized: "Saving", bundle: .module) : "")
        .accessibilityIdentifier("today-tick")
    }
}

private struct TodayTodoRow: View {
    let todo: DueTodo
    let today: DueDay
    let model: TodayViewModel
    let open: @MainActor (TodayDestination) -> Void

    var body: some View {
        let isTicking = model.isTicking(todo)
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            TodayTick(label: String(localized: "Mark “\(todo.item.text)” done", bundle: .module), isPending: isTicking) { Task { await model.tick(todo) } }
            Button { open(.message(todo.room, todo.list, thread: nil)) } label: {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(todo.item.text)
                        .font(HaloTypography.body)
                        .foregroundStyle(isTicking ? HaloColor.textSecondary : HaloColor.textPrimary)
                    Text([todo.listTitle, model.chatName(todo.room)].compactMap(\.self).joined(separator: " · "))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    if todo.day != today {
                        Text(todo.day.title(today: today, isDone: false))
                            .font(HaloTypography.meta)
                            .foregroundStyle(todo.day < today ? HaloColor.danger : HaloColor.textSecondary)
                    }
                    if let failure = model.failure(todo) {
                        Text(failure).font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Opens the list in its chat", bundle: .module))
            .accessibilityIdentifier("today-todo")
        }
    }
}

private struct TodayReminderRow: View {
    let reminder: MessageReminder
    let today: DueDay
    let now: Date
    let model: TodayViewModel
    let open: @MainActor (TodayDestination) -> Void

    private var title: String { reminder.preview ?? String(localized: "A message", bundle: .module) }
    private var isOverdue: Bool { DueDay(reminder.fireAt) < today }

    var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            TodayTick(label: String(localized: "Finish the reminder “\(title)”", bundle: .module), isPending: false) { Task { await model.finish(reminder) } }
            Button { open(.message(reminder.room, reminder.event, thread: reminder.threadRoot)) } label: {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(title)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(2)
                    Text([reminder.senderName, model.chatName(reminder.room)].compactMap(\.self).joined(separator: " · "))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    Label(ReminderText.time(reminder.fireAt), systemImage: "bell")
                        .font(HaloTypography.meta)
                        .foregroundStyle(isOverdue ? HaloColor.danger : HaloColor.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Opens the message", bundle: .module))
            .accessibilityIdentifier("today-reminder")
            Menu {
                ForEach(ReminderTime.allCases) { time in
                    if let date = time.date(after: now, calendar: .autoupdatingCurrent) {
                        Button { Task { await model.move(reminder, to: date) } } label: {
                            Text(time.title)
                            Text(ReminderText.time(date))
                        }
                    }
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.accent)
                    .frame(width: 32, height: 44)
            }
            .accessibilityLabel(String(localized: "Remind me later", bundle: .module))
            .accessibilityIdentifier("today-later")
        }
    }
}

private struct TodayLinkRow: View {
    let symbol: String
    let tone: FeatureIconTone
    let title: String
    let detail: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HaloSpacing.s) {
                FeatureIconBadge(systemName: symbol, tone: tone, size: 32)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(title).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                    if let detail { Text(detail).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary) }
                }
                Spacer(minLength: HaloSpacing.s)
                Image(systemName: "chevron.right")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
    }
}
#endif
