#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The times to send at, in the send button's menu.
struct ScheduleMenuItems: View {
    let model: TimelineViewModel

    var body: some View {
        Section(String(localized: "Schedule message", bundle: .module)) {
            ForEach(model.scheduling.times, id: \.time) { entry in
                Button {
                    Task { await model.schedule(at: entry.date) }
                } label: {
                    Text(entry.time.title)
                    Text(model.scheduling.text(for: entry.date))
                }
            }
            Button(String(localized: "Pick a time…", bundle: .module), systemImage: "calendar") { model.scheduling.beginPicking() }
        }
    }
}

/// Above the message field: how many messages are scheduled in this chat, or that one wasn't sent. Opens the list.
struct ScheduledMessagesLine: View {
    let model: TimelineScheduleModel

    var body: some View {
        let notSent = model.messages.count(where: \.isNotSent)
        Button { model.openList() } label: {
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: notSent > 0 ? "exclamationmark.circle" : "clock").accessibilityHidden(true)
                Text(notSent > 0 ? String(localized: "\(notSent) scheduled messages not sent", bundle: .module)
                    : String(localized: "\(model.messages.count) scheduled messages", bundle: .module))
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(HaloColor.textSecondary).accessibilityHidden(true)
            }
            .font(HaloTypography.caption)
            .foregroundStyle(notSent > 0 ? HaloColor.danger : HaloColor.textPrimary)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .padding(.vertical, -HaloSpacing.s)
        .buttonStyle(.plain)
        .accessibilityIdentifier("scheduled-messages")
    }
}

/// Picks any time the server allows.
private struct ScheduleTimeSheet: View {
    let model: TimelineViewModel
    @State private var date: Date

    init(model: TimelineViewModel) {
        self.model = model
        _date = State(initialValue: model.scheduling.suggestedDate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.m) {
                    DatePicker(String(localized: "Send at", bundle: .module), selection: $date, in: model.scheduling.pickableDates)
                        .datePickerStyle(.graphical)
                        .accessibilityIdentifier("schedule-date")
                    Text("Your server sends it, even while Halo is closed.", bundle: .module)
                    if model.scheduling.isEncryptedGroup {
                        Text("It's encrypted now, so people who join this chat before it's sent can't read it.", bundle: .module)
                    }
                }
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .padding(.horizontal, HaloSpacing.l)
            }
            .navigationTitle(String(localized: "Schedule message", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { model.scheduling.sheet = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Schedule", bundle: .module)) { Task { await model.schedule(at: date) } }
                        .accessibilityIdentifier("schedule-confirm")
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// This chat's scheduled messages, what became of them, and what can be done.
private struct ScheduledMessagesSheet: View {
    let model: TimelineViewModel

    var body: some View {
        NavigationStack {
            Group {
                if model.scheduling.messages.isEmpty {
                    EmptyState(
                        icon: "clock", title: String(localized: "No scheduled messages", bundle: .module),
                        message: String(localized: "Touch and hold Send to schedule a message.", bundle: .module))
                } else {
                    List(model.scheduling.messages) { ScheduledMessageRow(message: $0, model: model) }
                }
            }
            .navigationTitle(String(localized: "Scheduled messages", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { model.scheduling.sheet = nil } }
            }
        }
        .modifier(ScheduleNoticeModifier(model: model.scheduling))
        .presentationBackground(HaloColor.bgPrimary)
        .presentationDetents([.medium, .large])
    }
}

private struct ScheduledMessageRow: View {
    let message: ScheduledMessage
    let model: TimelineViewModel
    @State private var isBusy = false

    var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text(message.text)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(4)
                Text(status)
                    .font(HaloTypography.caption)
                    .foregroundStyle(message.isNotSent ? HaloColor.danger : HaloColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Menu {
                if message.state == .scheduled {
                    Button(String(localized: "Send now", bundle: .module), systemImage: "paperplane") { run { await model.scheduling.sendNow(message) } }
                }
                Button(String(localized: "Edit", bundle: .module), systemImage: "pencil") { run { await model.editScheduled(message) } }
                Button(
                    message.isNotSent ? String(localized: "Remove", bundle: .module) : String(localized: "Cancel message", bundle: .module), systemImage: "trash",
                    role: .destructive
                ) { run { await model.scheduling.cancel(message) } }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .disabled(isBusy)
            .accessibilityLabel(String(localized: "Message options", bundle: .module))
            .accessibilityIdentifier("scheduled-options")
        }
    }

    private func run(_ action: @escaping @MainActor () async -> Void) {
        isBusy = true
        Task {
            await action()
            isBusy = false
        }
    }

    private var status: String {
        let time = model.scheduling.text(for: message.sendAt)
        return switch message.state {
        case .scheduled where model.scheduling.isLate(message): String(localized: "Due \(time). Your server hasn't sent it yet.", bundle: .module)
        case .scheduled: time
        case .scheduling: String(localized: "\(time). Waiting for your server to confirm.", bundle: .module)
        case .cancelling: String(localized: "Cancelling…", bundle: .module)
        case .checking: String(localized: "Checking whether it was sent…", bundle: .module)
        case .notSent(.missing): String(localized: "Not sent (\(time)).", bundle: .module)
        case .notSent(.unconfirmed): String(localized: "Halo can't tell whether this was sent (\(time)).", bundle: .module)
        case .notSent(.chatNowEncrypted): String(localized: "Not sent: this chat became encrypted after you scheduled it.", bundle: .module)
        }
    }
}

/// The scheduling sheets, and what happened last.
struct ScheduledSendModifier: ViewModifier {
    let model: TimelineViewModel

    func body(content: Content) -> some View {
        content
            .sheet(item: Bindable(model.scheduling).sheet) { sheet in
                switch sheet {
                case .time: ScheduleTimeSheet(model: model)
                case .list: ScheduledMessagesSheet(model: model)
                }
            }
            // The list shows it itself while it covers the chat.
            .modifier(ScheduleNoticeModifier(model: model.scheduling, isShown: model.scheduling.sheet == nil))
    }
}

private struct ScheduleNoticeModifier: ViewModifier {
    let model: TimelineScheduleModel
    var isShown = true

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if isShown, let notice = model.notice {
                HaloToastBanner(tone: Self.tone(notice), icon: Self.icon(notice), message: Self.text(notice), onDismiss: { model.dismissNotice() })
                    .padding(.top, HaloSpacing.s)
                    .transition(.opacity)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("schedule-notice")
                    .task(id: notice) {
                        AccessibilityNotification.Announcement(Self.text(notice)).post()
                        if case .failed = notice { return }
                        do { try await Task.sleep(for: .seconds(4)) } catch { return }
                        model.dismissNotice()
                    }
            }
        }
    }

    private static func tone(_ notice: TimelineScheduleModel.Notice) -> HaloBanner.Tone {
        switch notice {
        case .scheduled, .messageCancelled: .info
        case .unconfirmed, .alreadySent, .checking, .composerInUse, .replyNotKept: .warning
        case .failed: .danger
        }
    }

    private static func icon(_ notice: TimelineScheduleModel.Notice) -> String {
        if case .failed = notice { "exclamationmark.triangle.fill" } else { "clock.fill" }
    }

    private static func text(_ notice: TimelineScheduleModel.Notice) -> String {
        switch notice {
        case .scheduled(let time): String(localized: "Scheduled: \(time)", bundle: .module)
        case .unconfirmed: String(localized: "Your server hasn't confirmed it yet. Halo keeps checking.", bundle: .module)
        case .messageCancelled: String(localized: "Scheduled message cancelled", bundle: .module)
        case .alreadySent: String(localized: "It was already sent.", bundle: .module)
        case .checking: String(localized: "Your server doesn't have it any more. Halo is checking whether it was sent.", bundle: .module)
        case .composerInUse: String(localized: "Send or clear the message you're writing first.", bundle: .module)
        case .replyNotKept: String(localized: "The message is back, but no longer as a reply.", bundle: .module)
        case .failed(let message): message
        }
    }
}
#endif
