#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The times of "Remind me", for the message sheet and the context menu.
struct ReminderMenuItems: View {
    let row: TimelineRow
    let model: TimelineReminderModel
    /// Before anything happens: the message sheet closes itself, so the picker can open after it.
    var onChoose: () -> Void = {}

    var body: some View {
        ForEach(model.times, id: \.time) { entry in
            Button {
                onChoose()
                Task { await model.set(row, at: entry.date) }
            } label: {
                Text(entry.time.title)
                Text(ReminderText.time(entry.date))
            }
        }
        Button(String(localized: "Pick a time…", bundle: .module), systemImage: "calendar") {
            onChoose()
            model.beginPicking(row)
        }
        if model.reminder(for: row) != nil {
            Divider()
            Button(String(localized: "Remove reminder", bundle: .module), systemImage: "bell.slash", role: .destructive) {
                onChoose()
                Task { await model.remove(row) }
            }
        }
    }

    /// "Remind me", or when the message's reminder is.
    static func title(for row: TimelineRow, model: TimelineReminderModel) -> String {
        guard let reminder = model.reminder(for: row) else { return String(localized: "Remind me", bundle: .module) }
        return String(localized: "Reminder: \(ReminderText.time(reminder.fireAt))", bundle: .module)
    }
}

/// Picks any time for a reminder.
struct ReminderTimeSheet: View {
    let row: TimelineRow
    let model: TimelineReminderModel
    @State private var date: Date

    init(row: TimelineRow, model: TimelineReminderModel) {
        self.row = row
        self.model = model
        _date = State(initialValue: model.suggestedDate(for: row))
    }

    private var pickedDate: Binding<Date> {
        Binding(get: { date }, set: { date = model.pickable($0) })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.m) {
                    Text(row.shortPreview)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(2)
                    // Two pickers: the system's combined one corrects a time that has passed but goes on showing it.
                    DatePicker(String(localized: "Remind me", bundle: .module), selection: pickedDate, in: model.earliestDate..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .accessibilityIdentifier("reminder-date")
                    DatePicker(String(localized: "Time", bundle: .module), selection: pickedDate, in: model.earliestDate..., displayedComponents: .hourAndMinute)
                        .datePickerStyle(.compact)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .accessibilityIdentifier("reminder-time")
                }
                .padding(.horizontal, HaloSpacing.l)
            }
            .navigationTitle(String(localized: "Remind me", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { model.cancelPicking() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Set", bundle: .module)) { Task { await model.set(row, at: date) } }
                        .accessibilityIdentifier("set-reminder")
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// The reminder's time picker, and what happened to the last reminder.
struct TimelineReminderModifier: ViewModifier {
    let model: TimelineReminderModel

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { model.picking }, set: { if $0 == nil { model.cancelPicking() } })) { row in
                ReminderTimeSheet(row: row, model: model)
            }
            .overlay(alignment: .top) {
                if let notice = model.notice {
                    banner(notice)
                        .padding(.top, HaloSpacing.s)
                        .transition(.opacity)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("reminder-notice")
                        .task(id: notice) {
                            AccessibilityNotification.Announcement(Self.text(notice)).post()
                            guard Self.closesItself(notice) else { return }
                            do { try await Task.sleep(for: .seconds(4)) } catch { return }
                            model.dismissNotice()
                        }
                }
            }
    }

    private func banner(_ notice: TimelineReminderModel.Notice) -> some View {
        switch notice {
        case .set, .removed:
            HaloToastBanner(tone: .info, icon: "bell.fill", message: Self.text(notice), onDismiss: { model.dismissNotice() })
        case .setWithoutAlert:
            HaloToastBanner(tone: .warning, icon: "bell.slash.fill", message: Self.text(notice), actionTitle: String(localized: "Open Settings", bundle: .module),
                            onAction: { model.openSettings() }, onDismiss: { model.dismissNotice() })
        case .failed:
            HaloToastBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: Self.text(notice), onDismiss: { model.dismissNotice() })
        }
    }

    private static func closesItself(_ notice: TimelineReminderModel.Notice) -> Bool {
        switch notice {
        case .set, .removed: true
        case .setWithoutAlert, .failed: false
        }
    }

    private static func text(_ notice: TimelineReminderModel.Notice) -> String {
        switch notice {
        case .set(let time): String(localized: "Reminder set: \(time)", bundle: .module)
        case .setWithoutAlert(let time): String(localized: "Reminder saved: \(time). Halo can't alert you while its notifications are off.", bundle: .module)
        case .removed: String(localized: "Reminder removed", bundle: .module)
        case .failed(let message): message
        }
    }
}
#endif
