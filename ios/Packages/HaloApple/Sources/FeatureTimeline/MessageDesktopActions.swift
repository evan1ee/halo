#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Pointer hover quick-action pill and right-click context menu for message rows on regular-width iPad / Mac.
/// Kept as standalone shallow views/modifiers so `RowView.Body` stays well within iOS's 1 MB main-thread stack limit.
struct MessageDesktopActionsModifier: ViewModifier {
    let row: TimelineRow
    let model: TimelineViewModel
    let hasActions: Bool
    let onOpenThread: ((EventID) -> Void)?
    let onTriggerActions: () -> Void
    let onReactionHaptic: () -> Void
    let onShowInfo: () -> Void
    let onShowSource: () -> Void
    let onRequestDelete: () -> Void
    let onRequestReport: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func body(content: Content) -> some View {
        if horizontalSizeClass == .regular && hasActions && !model.selection.isSelecting {
            content
                .overlay(alignment: row.style == .ownMessage ? .topTrailing : .topLeading) {
                    if isHovered {
                        MessageHoverActionPill(
                            row: row,
                            model: model,
                            onOpenThread: onOpenThread,
                            onTriggerActions: onTriggerActions,
                            onReactionHaptic: onReactionHaptic
                        )
                        .offset(y: -18)
                        .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
                        .zIndex(20)
                    }
                }
                .onHover { hovering in
                    HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) {
                        isHovered = hovering
                    }
                }
                .contextMenu {
                    MessageContextMenuContent(
                        row: row,
                        model: model,
                        onOpenThread: onOpenThread,
                        onShowInfo: onShowInfo,
                        onShowSource: onShowSource,
                        onRequestDelete: onRequestDelete,
                        onRequestReport: onRequestReport,
                        onSaveAsSticker: onSaveAsSticker
                    )
                }
        } else {
            content
        }
    }
}

private struct MessageHoverActionPill: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onTriggerActions: () -> Void
    let onReactionHaptic: () -> Void

    private static let quickEmojis = ["👍", "❤️", "😂"]

    var body: some View {
        HStack(spacing: HaloSpacing.xxs) {
            if row.eventID != nil {
                ForEach(Self.quickEmojis, id: \.self) { emoji in
                    Button {
                        onReactionHaptic()
                        Task { await model.toggleReaction(on: row, key: emoji) }
                    } label: {
                        Text(emoji)
                            .font(HaloTypography.subheadline)
                            .frame(width: 28, height: 28)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    #if os(iOS)
                    .hoverEffect(.highlight)
                    #endif
                    .accessibilityLabel(String(localized: "React \(emoji)", bundle: .module))
                }
                Divider()
                    .frame(height: 16)
                    .padding(.horizontal, HaloSpacing.xxs)
                Button {
                    model.composer.beginReply(row)
                } label: {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .frame(width: 28, height: 28)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                #if os(iOS)
                .hoverEffect(.highlight)
                #endif
                .accessibilityLabel(String(localized: "Reply", bundle: .module))
                if let onOpenThread, let eventID = row.eventID {
                    Button {
                        onOpenThread(row.threadRoot ?? eventID)
                    } label: {
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .frame(width: 28, height: 28)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    #if os(iOS)
                    .hoverEffect(.highlight)
                    #endif
                    .accessibilityLabel(String(localized: "Reply in thread", bundle: .module))
                }
            }
            Button(action: onTriggerActions) {
                Image(systemName: "ellipsis")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .frame(width: 28, height: 28)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
            .accessibilityLabel(String(localized: "More actions", bundle: .module))
        }
        .padding(.horizontal, HaloSpacing.xs)
        .padding(.vertical, 3)
        .haloGlass(.regular.interactive(), in: .capsule)
    }
}

private struct MessageContextMenuContent: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onShowInfo: () -> Void
    let onShowSource: () -> Void
    let onRequestDelete: () -> Void
    let onRequestReport: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?

    private static let menuReactions = ["👍", "❤️", "😂", "🔥", "🎉"]

    var body: some View {
        if row.eventID != nil {
            Button(String(localized: "Reply", bundle: .module), systemImage: "arrowshape.turn.up.left") {
                model.composer.beginReply(row)
            }
            if let onOpenThread, let eventID = row.eventID {
                Button(String(localized: "Reply in thread", bundle: .module), systemImage: "bubble.left.and.text.bubble.right") {
                    onOpenThread(row.threadRoot ?? eventID)
                }
            }
            Menu {
                ForEach(Self.menuReactions, id: \.self) { emoji in
                    Button(emoji) {
                        Task { await model.toggleReaction(on: row, key: emoji) }
                    }
                }
                Button(String(localized: "More reactions…", bundle: .module), systemImage: "face.smiling") {
                    model.composer.beginReactionPicker(row)
                }
            } label: {
                Label(String(localized: "React", bundle: .module), systemImage: "face.smiling")
            }
            #if canImport(UIKit)
            if let text = row.copyableText {
                Button(String(localized: "Copy", bundle: .module), systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = text
                }
            }
            if let transcript = model.transcripts.transcript(of: row) {
                Button(String(localized: "Copy transcript", bundle: .module), systemImage: "text.quote") {
                    UIPasteboard.general.string = transcript.text
                }
            }
            if let translation = model.translations.translation(of: row) {
                Button(String(localized: "Copy translation", bundle: .module), systemImage: "translate") {
                    UIPasteboard.general.string = translation.text
                }
            }
            #endif
            if model.translations.canTranslate(row) {
                Button(String(localized: "Translate", bundle: .module), systemImage: "translate") { model.translations.translate(row) }
            } else if model.translations.state(of: row) != nil {
                Button(String(localized: "Hide translation", bundle: .module), systemImage: "eye.slash") { model.translations.hide(row) }
            }
            if row.canForward, model.canForward {
                Button(String(localized: "Forward", bundle: .module), systemImage: "arrowshape.turn.up.right") {
                    model.beginForward(row)
                }
            }
            if row.isSelectable {
                Button(String(localized: "Select", bundle: .module), systemImage: "checkmark.circle") {
                    Task { await model.selection.begin(with: row) }
                }
            }
            if let image = row.image, let onSaveAsSticker {
                Button(String(localized: "Add to Stickers", bundle: .module), systemImage: "face.smiling") {
                    let isSticker = row.isSticker
                    let filename = row.text.isEmpty ? "sticker.png" : row.text
                    Task {
                        let loaded: Data?
                        if isSticker {
                            if let full = await model.mediaState.stickerContent(for: image) {
                                loaded = full
                            } else {
                                loaded = await model.mediaState.thumbnail(for: image)
                            }
                        } else {
                            if let full = await model.mediaState.fullImageData(for: image) {
                                loaded = full
                            } else {
                                loaded = await model.mediaState.thumbnail(for: image)
                            }
                        }
                        if let loaded { onSaveAsSticker(loaded, filename) }
                    }
                }
            }
            let pinned = model.isPinned(row)
            Button(pinned ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module), systemImage: pinned ? "pin.slash" : "pin") {
                Task { await model.togglePin(row) }
            }
            if model.reminders.canRemind(row) {
                Menu {
                    ReminderMenuItems(row: row, model: model.reminders)
                } label: {
                    Label(ReminderMenuItems.title(for: row, model: model.reminders), systemImage: "bell")
                }
            }
            Divider()
            Button(String(localized: "Message info", bundle: .module), systemImage: "info.circle", action: onShowInfo)
            if row.isEdited {
                Button(String(localized: "View edit history", bundle: .module), systemImage: "clock.arrow.circlepath") {
                    Task { await model.showEditHistory(row) }
                }
            }
            if row.source != nil {
                Button(String(localized: "View source", bundle: .module), systemImage: "chevron.left.forwardslash.chevron.right", action: onShowSource)
            }
            if row.isOwn, row.canEdit {
                Button(String(localized: "Edit", bundle: .module), systemImage: "pencil") {
                    model.composer.beginEdit(row)
                }
            }
            Divider()
            if row.isOwn {
                Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive, action: onRequestDelete)
            } else if model.canReport(row) {
                Button(String(localized: "Report…", bundle: .module), systemImage: "exclamationmark.bubble", role: .destructive, action: onRequestReport)
            }
        } else if row.failedLocalID != nil {
            Button(String(localized: "Message info", bundle: .module), systemImage: "info.circle", action: onShowInfo)
            if row.canSendAnyway {
                Button(String(localized: "Send anyway", bundle: .module), systemImage: "paperplane") {
                    Task { await model.sendAnyway(row) }
                }
            }
            Button(String(localized: "Try again", bundle: .module), systemImage: "arrow.clockwise") {
                Task { await model.retry(row) }
            }
            Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
                Task { await model.discard(row) }
            }
        }
    }
}
#endif
