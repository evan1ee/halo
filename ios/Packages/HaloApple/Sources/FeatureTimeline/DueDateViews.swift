#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Sets, moves or takes away a to-do's due date: today, tomorrow, in a week, or any day.
struct DueDateMenu: View {
    let due: DueDay?
    let today: DueDay
    /// What the to-do says, for the picker and VoiceOver.
    let text: String
    let onPick: (DueDay?) -> Void
    @State private var picking = false

    var body: some View {
        Menu {
            quick(String(localized: "Today", bundle: .module), today)
            quick(String(localized: "Tomorrow", bundle: .module), today.adding(days: 1))
            quick(String(localized: "In a week", bundle: .module), today.adding(days: 7))
            Button(String(localized: "Pick a date…", bundle: .module), systemImage: "calendar") { picking = true }
            if due != nil {
                Divider()
                Button(String(localized: "Remove due date", bundle: .module), systemImage: "calendar.badge.minus", role: .destructive) { onPick(nil) }
            }
        } label: {
            Image(systemName: due == nil ? "calendar.badge.plus" : "calendar")
                .font(HaloTypography.body)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(HaloColor.accent)
                .frame(minWidth: 32, minHeight: 32)
        }
        .accessibilityLabel(String(localized: "Due date", bundle: .module))
        .accessibilityValue(due?.title(today: today) ?? String(localized: "None", bundle: .module))
        .sheet(isPresented: $picking) {
            DueDateSheet(text: text, initial: due ?? today) { day in
                picking = false
                if let day { onPick(day) }
            }
        }
    }

    private func quick(_ title: String, _ day: DueDay) -> some View {
        Button { onPick(day) } label: {
            if due == day { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }
}

/// Picks any day; `onDone` gets nil when it is cancelled.
private struct DueDateSheet: View {
    let text: String
    let onDone: (DueDay?) -> Void
    @State private var date: Date

    init(text: String, initial: DueDay, onDone: @escaping (DueDay?) -> Void) {
        self.text = text
        self.onDone = onDone
        _date = State(initialValue: initial.time(12) ?? Date())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.m) {
                    if !text.isEmpty {
                        Text(text)
                            .font(HaloTypography.body)
                            .foregroundStyle(HaloColor.textSecondary)
                            .lineLimit(2)
                    }
                    DatePicker(String(localized: "Due date", bundle: .module), selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .accessibilityIdentifier("due-date")
                }
                .padding(.horizontal, HaloSpacing.l)
            }
            .navigationTitle(String(localized: "Due date", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { onDone(nil) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Set", bundle: .module)) { onDone(DueDay(date)) }
                        .accessibilityIdentifier("set-due-date")
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// A to-do's due date under its text: red once it is overdue, dimmed with a clock while the change is on its way.
struct DueDateLabel: View {
    let day: DueDay
    let today: DueDay
    let isDone: Bool
    let isPending: Bool

    private var isOverdue: Bool { day < today && !isDone }

    var body: some View {
        HStack(spacing: HaloSpacing.xxs) {
            Image(systemName: isPending ? "clock" : "calendar").accessibilityHidden(true)
            Text(day.title(today: today, isDone: isDone))
        }
        .font(HaloTypography.caption.weight(isOverdue ? .semibold : .regular))
        .foregroundStyle(isOverdue ? HaloColor.danger : HaloColor.textSecondary)
        .opacity(isPending ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DueText.spoken(day, today: today, isDone: isDone))
        .accessibilityHint(isPending ? String(localized: "Saving", bundle: .module) : "")
        .accessibilityIdentifier("list-due")
    }
}

enum DueText {
    /// "Due Tomorrow", or "Overdue: Dec 20".
    static func spoken(_ day: DueDay, today: DueDay, isDone: Bool) -> String {
        let title = day.title(today: today, isDone: isDone)
        return day < today && !isDone ? title : String(localized: "Due \(title)", bundle: .module)
    }
}
#endif
