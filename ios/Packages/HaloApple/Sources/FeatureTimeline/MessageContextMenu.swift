#if canImport(UIKit)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import UIKit

/// What a message's context menu offers, in sections with a line between them.
@MainActor
struct MessageMenu {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onShowInfo: () -> Void
    let onShowSource: () -> Void
    let onRequestDelete: () -> Void
    let onRequestReport: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?

    private static let reactions = ["👍", "❤️", "😂", "🔥", "🎉"]

    var sections: [[HaloMenuEntry]] {
        if row.eventID != nil { return [respond, details, remove].filter { !$0.isEmpty } }
        return row.failedLocalID == nil ? [] : [unsent]
    }

    private var respond: [HaloMenuEntry] {
        var entries = [HaloMenuEntry(title: String(localized: "Reply", bundle: .module), symbol: "arrowshape.turn.up.left") {
            model.composer.beginReply(row)
        }]
        if let onOpenThread, let eventID = row.eventID {
            entries.append(.init(title: String(localized: "Reply in thread", bundle: .module), symbol: "bubble.left.and.text.bubble.right") {
                onOpenThread(row.threadRoot ?? eventID)
            })
        }
        entries.append(.init(title: String(localized: "React", bundle: .module), symbol: "face.smiling", children: [react]))
        entries += copies
        if model.translations.canTranslate(row) {
            entries.append(.init(title: String(localized: "Translate", bundle: .module), symbol: "translate") { model.translations.translate(row) })
        } else if model.translations.state(of: row) != nil {
            entries.append(.init(title: String(localized: "Hide translation", bundle: .module), symbol: "eye.slash") { model.translations.hide(row) })
        }
        if row.canForward, model.canForward {
            entries.append(.init(title: String(localized: "Forward", bundle: .module), symbol: "arrowshape.turn.up.right") { model.beginForward(row) })
        }
        if row.isSelectable {
            entries.append(.init(title: String(localized: "Select", bundle: .module), symbol: "checkmark.circle") {
                Task { await model.selection.begin(with: row) }
            })
        }
        if let image = row.image, let onSaveAsSticker {
            entries.append(.init(title: String(localized: "Add to Stickers", bundle: .module), symbol: "face.smiling") {
                saveAsSticker(image, onSaveAsSticker)
            })
        }
        let pinned = model.isPinned(row)
        entries.append(.init(
            title: pinned ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module), symbol: pinned ? "pin.slash" : "pin"
        ) {
            Task { await model.togglePin(row) }
        })
        if model.reminders.canRemind(row) {
            entries.append(.init(title: ReminderMenuItems.title(for: row, model: model.reminders), symbol: "bell", children: remind))
        }
        return entries
    }

    private var react: [HaloMenuEntry] {
        Self.reactions.map { emoji in
            HaloMenuEntry(title: emoji) { Task { await model.toggleReaction(on: row, key: emoji) } }
        } + [HaloMenuEntry(title: String(localized: "More reactions…", bundle: .module), symbol: "face.smiling") {
            model.composer.beginReactionPicker(row)
        }]
    }

    private var copies: [HaloMenuEntry] {
        [
            (row.copyableText, String(localized: "Copy", bundle: .module), "doc.on.doc"),
            (model.transcripts.transcript(of: row)?.text, String(localized: "Copy transcript", bundle: .module), "text.quote"),
            (model.translations.translation(of: row)?.text, String(localized: "Copy translation", bundle: .module), "translate"),
        ].compactMap { text, title, symbol in
            text.map { text in HaloMenuEntry(title: title, symbol: symbol) { UIPasteboard.general.string = text } }
        }
    }

    /// The same times as `ReminderMenuItems`, which the actions sheet shows.
    private var remind: [[HaloMenuEntry]] {
        let reminders = model.reminders
        let times = reminders.times.map { entry in
            HaloMenuEntry(title: entry.time.title, subtitle: ReminderText.time(entry.date)) {
                Task { await reminders.set(row, at: entry.date) }
            }
        }
        let pick = HaloMenuEntry(title: String(localized: "Pick a time…", bundle: .module), symbol: "calendar") { reminders.beginPicking(row) }
        guard reminders.reminder(for: row) != nil else { return [times + [pick]] }
        return [times + [pick], [.init(title: String(localized: "Remove reminder", bundle: .module), symbol: "bell.slash", isDestructive: true) {
            Task { await reminders.remove(row) }
        }]]
    }

    private var details: [HaloMenuEntry] {
        var entries = [HaloMenuEntry(title: String(localized: "Message info", bundle: .module), symbol: "info.circle") { onShowInfo() }]
        if row.isEdited {
            entries.append(.init(title: String(localized: "View edit history", bundle: .module), symbol: "clock.arrow.circlepath") {
                Task { await model.showEditHistory(row) }
            })
        }
        if row.source != nil {
            entries.append(.init(
                title: String(localized: "View source", bundle: .module), symbol: "chevron.left.forwardslash.chevron.right") { onShowSource() })
        }
        if row.isOwn, row.canEdit {
            entries.append(.init(title: String(localized: "Edit", bundle: .module), symbol: "pencil") { model.composer.beginEdit(row) })
        }
        return entries
    }

    private var remove: [HaloMenuEntry] {
        if row.isOwn {
            return [.init(title: String(localized: "Delete", bundle: .module), symbol: "trash", isDestructive: true) { onRequestDelete() }]
        }
        guard model.canReport(row) else { return [] }
        return [.init(title: String(localized: "Report…", bundle: .module), symbol: "exclamationmark.bubble", isDestructive: true) { onRequestReport() }]
    }

    private var unsent: [HaloMenuEntry] {
        var entries = [HaloMenuEntry(title: String(localized: "Message info", bundle: .module), symbol: "info.circle") { onShowInfo() }]
        if row.canSendAnyway {
            entries.append(.init(title: String(localized: "Send anyway", bundle: .module), symbol: "paperplane") { Task { await model.sendAnyway(row) } })
        }
        entries.append(.init(title: String(localized: "Try again", bundle: .module), symbol: "arrow.clockwise") { Task { await model.retry(row) } })
        entries.append(.init(title: String(localized: "Delete", bundle: .module), symbol: "trash", isDestructive: true) {
            Task { await model.discard(row) }
        })
        return entries
    }

    private func saveAsSticker(_ image: TimelineRow.Image, _ save: @escaping (Data, String) -> Void) {
        let filename = row.text.isEmpty ? "sticker.png" : row.text
        let isSticker = row.isSticker
        Task {
            let full = isSticker ? await model.mediaState.stickerContent(for: image) : await model.mediaState.fullImageData(for: image)
            var loaded = full
            if loaded == nil { loaded = await model.mediaState.thumbnail(for: image) }
            if let loaded { save(loaded, filename) }
        }
    }
}
#endif
