#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloLifeRendering
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// What a row can put in front of the chat.
enum RowPresentation: Hashable { case actions, readers, info, source, delete, report }

/// What is up now, each with the message it was asked for. The open photo of a stack can change while a question is up (someone
/// deletes it): the question then closes, so a "Delete" never goes to another message.
struct RowPresentations: Equatable {
    private var rowIDs: [RowPresentation: String] = [:]

    func shows(_ presentation: RowPresentation, for rowID: String) -> Bool { rowIDs[presentation] == rowID }
    mutating func show(_ presentation: RowPresentation, for rowID: String) { rowIDs[presentation] = rowID }
    mutating func hide(_ presentation: RowPresentation) { rowIDs[presentation] = nil }
}

private extension VerticalAlignment {
    private enum BareMiddle: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
    }

    /// The middle of a bare emoji itself, not of a quoted reply stacked over it.
    static let bareMiddle = VerticalAlignment(BareMiddle.self)
}

private struct StatusRequest: Equatable {
    let owner: UserID?
    let round: Int
}

struct RowView: View {
    /// The message, or the open photo of a stack.
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onOpenPhoto: ((String) -> Void)?
    let onSaveAsSticker: ((Data, String) -> Void)?
    /// All photos of the stack, oldest first; empty for a single message.
    var stack: [TimelineRow] = []
    @State private var presented = RowPresentations()
    /// The report sheet being filled in.
    @State private var reporting: ReportModel?
    @State private var reactionHaptic = 0
    @State private var replyHaptic = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasActions: Bool { row.eventID != nil || row.failedLocalID != nil }
    private var shown: TimelineRow { row.shown(in: stack) }

    private func isPresented(_ presentation: RowPresentation) -> Binding<Bool> {
        Binding {
            presented.shows(presentation, for: row.id)
        } set: { shows in
            if shows { presented.show(presentation, for: row.id) } else { presented.hide(presentation) }
        }
    }

    private func present(_ presentation: RowPresentation, for target: TimelineRow) {
        switch presentation {
        case .actions:
            guard target.eventID != nil || target.failedLocalID != nil else { return }
            reactionHaptic += 1
        case .report:
            reporting = model.reportModel(for: target)
            return
        default:
            break
        }
        presented.show(presentation, for: target.id)
    }

    private func triggerActions() { present(.actions, for: row) }

    /// The icon for a placeholder row.
    static func placeholderSymbol(_ placeholder: TimelineRow.Placeholder?) -> String {
        switch placeholder {
        case .deleted: "trash"
        case .unsupported: "questionmark.square.dashed"
        case .unreadable, nil: "lock"
        }
    }

    /// Whose status this row may draw: rows of other people's messages, the only ones that name a sender.
    private var statusOwner: UserID? {
        guard !row.isOwn, row.style == .message || row.style == .placeholder else { return nil }
        return row.senderID.flatMap { try? UserID($0) }
    }

    var body: some View {
        Group {
            switch row.style {
            case .message, .ownMessage:
                MessageRowContent(
                    row: shown,
                    stack: stack,
                    model: model,
                    hasActions: hasActions,
                    onOpenThread: onOpenThread,
                    onOpenPhoto: onOpenPhoto,
                    onTriggerActions: triggerActions,
                    onReactionHaptic: { reactionHaptic += 1 },
                    onShowReaders: { present(.readers, for: row) },
                    onShowInfo: { present(.info, for: row) },
                    onShowSource: { present(.source, for: row) },
                    onRequestDelete: { present(.delete, for: row) },
                    onRequestReport: { reporting = model.reportModel(for: row) },
                    onSaveAsSticker: onSaveAsSticker,
                    onPresent: { present($0, for: $1) }
                )
            case .notice:
                NoticeRowContent(
                    row: row,
                    model: model,
                    hasActions: hasActions,
                    onTriggerActions: triggerActions,
                    onReactionHaptic: { reactionHaptic += 1 },
                    onShowReaders: { present(.readers, for: row) },
                    onShowInfo: { present(.info, for: row) }
                )
            case .emote:
                EmoteRowContent(
                    row: row,
                    model: model,
                    hasActions: hasActions,
                    onTriggerActions: triggerActions,
                    onReactionHaptic: { reactionHaptic += 1 },
                    onShowReaders: { present(.readers, for: row) },
                    onShowInfo: { present(.info, for: row) }
                )
            case .placeholder:
                PlaceholderRowContent(row: row)
            case .state:
                Text(row.text)
                    .font(HaloTypography.captionEmphasis)
                    .multilineTextAlignment(.center)
                    .haloBackdropPill()
                    .padding(.horizontal, HaloSpacing.s)
                    .frame(maxWidth: .infinity)
            case .marker:
                HStack(spacing: HaloSpacing.s) {
                    Rectangle().fill(HaloColor.accent.opacity(0.35)).frame(height: 1)
                    Text(row.text)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.accent)
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, HaloSpacing.xxs)
                        .background(HaloColor.accent.opacity(0.12), in: .capsule)
                        .overlay(Capsule().strokeBorder(HaloColor.accent.opacity(0.28), lineWidth: 1))
                        .fixedSize()
                    Rectangle().fill(HaloColor.accent.opacity(0.35)).frame(height: 1)
                }
                .padding(.vertical, HaloSpacing.xs)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            case .divider:
                Text(row.text)
                    .font(HaloTypography.captionEmphasis)
                    .multilineTextAlignment(.center)
                    .haloBackdropPill()
                    .padding(.vertical, HaloSpacing.s)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .environment(\.senderStatusEmoji, statusOwner.flatMap { model.emojiStatuses?.emoji(of: $0) })
        .task(id: StatusRequest(owner: statusOwner, round: model.emojiStatuses?.round ?? 0)) {
            if let statusOwner { await model.emojiStatuses?.refresh(statusOwner) }
        }
        .modifier(ThreadLinks(row: shown, model: model, onOpenThread: onOpenThread))
        .sheet(isPresented: isPresented(.actions)) {
            MessageActionsSheet(
                row: row,
                model: model,
                onOpenThread: onOpenThread,
                onViewInfo: { present(.info, for: row) },
                onRequestDelete: { present(.delete, for: row) },
                onRequestReport: { reporting = model.reportModel(for: row) },
                onSaveAsSticker: onSaveAsSticker
            )
        }
        .sheet(item: $reporting) { report in ReportSheet(model: report) }
        .sheet(isPresented: isPresented(.readers)) {
            ReadersView(row: shown, model: model) {
                presented.hide(.readers)
                present(.info, for: row)
            }
        }
        .sheet(isPresented: isPresented(.info)) {
            MessageInfoView(
                row: row,
                model: model,
                isPinned: model.isPinned(row),
                isRoomEncrypted: model.lifecycle.isEncrypted,
                onViewEditHistory: row.isEdited ? { Task { await model.showEditHistory(row) } } : nil,
                onViewSource: row.source != nil ? { present(.source, for: row) } : nil
            )
        }
        .sheet(isPresented: isPresented(.source)) { if let source = row.source { MessageSourceView(source: source) } }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if row.eventID != nil, !model.selection.isSelecting {
                Button {
                    replyHaptic += 1
                    model.composer.beginReply(row)
                } label: {
                    Label(String(localized: "Reply", bundle: .module), systemImage: "arrowshape.turn.up.left")
                }
                .tint(HaloColor.accent)
            }
        }
        // On the whole row, not the bar: the first chip arrives before the bar exists.
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: row.reactions)
        .haloFeedback(.reaction, trigger: reactionHaptic)
        .haloFeedback(.swipeThreshold, trigger: replyHaptic)
        // A sent message is removed for everyone and can't be brought back: ask first.
        .alert(String(localized: "Delete this message for everyone?", bundle: .module), isPresented: isPresented(.delete)) {
            Button(String(localized: "Delete", bundle: .module), role: .destructive) { Task { await model.delete(row) } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { Text("It can't be undone.", bundle: .module) }
    }
}

// MARK: - Shallow Row Subviews
// Kept as standalone `View` structs so SwiftUI type metadata stays shallow on iOS's 1 MB main-thread stack.

/// The ways into a thread from the chat: above a stretch of replies in one, and under the message that started one when its
/// bubble doesn't hold the link itself (`ThreadRow`).
private struct ThreadLinks: ViewModifier {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    @Environment(\.haloPaper) private var paper
    @Environment(\.haloBubbleTheme) private var theme
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    private var bubbleHoldsLink: Bool {
        row.holdsThreadRow(
            style: .style(isOwn: row.style == .ownMessage, paper: paper, theme: theme, hasBackdrop: hasBackdrop),
            showsKlipyMedia: model.showsKlipyMedia)
    }

    func body(content: Content) -> some View {
        VStack(alignment: row.isOwn ? .trailing : .leading, spacing: HaloSpacing.xs) {
            if let onOpenThread, let root = row.threadRoot, row.startsThreadStretch {
                link(String(localized: "In thread", bundle: .module), faces: []) { onOpenThread(root) }
                    .accessibilityIdentifier("in-thread")
            }
            content
            if let onOpenThread, let eventID = row.eventID, row.threadReplies > 0, !bubbleHoldsLink {
                link(String(localized: "\(row.threadReplies) replies", bundle: .module), faces: row.threadFaces) { onOpenThread(eventID) }
                    .accessibilityIdentifier("thread-replies")
            }
        }
    }

    private func link(_ title: String, faces: [TimelineRow.ThreadFace], open: @escaping () -> Void) -> some View {
        Button(action: open) {
            // Not a `Label`: in a list its icon takes a whole column.
            HStack(spacing: HaloSpacing.xs) {
                ThreadFaces(faces: faces, model: model)
                Text(title)
            }
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.accentInk)
            .padding(.horizontal, HaloSpacing.s)
            .frame(minHeight: 30)
            .background(HaloColor.accent.opacity(0.12), in: .rect(cornerRadius: HaloRadius.bubble))
            .haloBackdropBase(cornerRadius: HaloRadius.bubble)
        }
        .buttonStyle(.haloPress)
        // Someone else's bubble starts after the picture's column.
        .padding(.leading, !row.isOwn && (row.style == .message || row.style == .placeholder) ? SenderAvatar.messageSize + 6 : 0)
        .accessibilityLabel(title)
        .accessibilityHint(String(localized: "Opens the thread", bundle: .module))
    }
}

/// Who replied last, or a thread symbol when nobody is known.
private struct ThreadFaces: View {
    let faces: [TimelineRow.ThreadFace]
    let model: TimelineViewModel

    var body: some View {
        if faces.isEmpty {
            Image(systemName: "bubble.left.and.text.bubble.right").accessibilityHidden(true)
        } else {
            HStack(spacing: -6) {
                ForEach(faces) { SenderAvatar(name: $0.name, ref: $0.avatar, model: model, size: 20) }
            }
        }
    }
}

/// The last line of a text bubble that started a thread: opens it.
private struct ThreadRow: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let open: () -> Void
    @Environment(\.haloOnSolidBubble) private var onSolidBubble

    var body: some View {
        let title = String(localized: "\(row.threadReplies) replies", bundle: .module)
        Button(action: open) {
            HStack(spacing: HaloSpacing.s) {
                ThreadFaces(faces: row.threadFaces, model: model)
                Text(title)
                Spacer(minLength: HaloSpacing.m)
                Image(systemName: "chevron.forward").font(HaloTypography.captionEmphasis).accessibilityHidden(true)
            }
            .font(HaloTypography.senderName)
            .foregroundStyle(onSolidBubble ? HaloColor.onPaperOwn : HaloColor.accentInk)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s)
            .frame(minHeight: 44)
            .overlay(alignment: .top) {
                Rectangle().fill(HaloBubbleSecondaryInk()).opacity(0.25).frame(height: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .accessibilityLabel(title)
        .accessibilityHint(String(localized: "Opens the thread", bundle: .module))
        .accessibilityIdentifier("thread-replies")
    }
}

private struct ReceiptButtonView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    var onDarkMedia = false
    let onShowReaders: () -> Void

    var body: some View {
        Button(action: onShowReaders) {
            ReceiptAvatars(row: row, model: model, onDarkMedia: onDarkMedia)
                .padding(DeliveryIndicator.hitSlop)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(-DeliveryIndicator.hitSlop)
        .accessibilityIdentifier("incoming-receipts")
    }
}

struct MessageReactionBarView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onReactionHaptic: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        if !row.reactions.isEmpty {
            ReactionFlowLayout(alignment: row.style == .ownMessage ? .trailing : .leading) {
                ForEach(row.reactions) { chip in
                    Button {
                        onReactionHaptic()
                        Task { await model.toggleReaction(on: row, key: chip.key) }
                    } label: {
                        Text("\(chip.key) \(chip.count)")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(chip.reactedByMe ? HaloColor.onAccent : HaloColor.textPrimary)
                            .padding(.horizontal, HaloSpacing.s)
                            .frame(minHeight: 30)
                            // Opaque, as it lies over the edge of the bubble.
                            .background {
                                RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                                    .fill(chip.reactedByMe ? HaloColor.accentInk : HaloColor.bgElevated)
                                    .shadow(color: HaloColor.mediaBackdrop.opacity(0.18), radius: 1.5, y: 1)
                            }
                            .overlay {
                                if !chip.reactedByMe {
                                    RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                                        .strokeBorder(
                                            HaloColor.textSecondary.opacity(colorSchemeContrast == .increased ? 0.45 : 0.16),
                                            lineWidth: HaloAccessibility.strokeWidth(base: 0.5, contrast: colorSchemeContrast, legibilityWeight: nil)
                                        )
                                }
                            }
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityAddTraits(chip.reactedByMe ? .isSelected : [])
                    .accessibilityHint(
                        chip.reactedByMe
                            ? String(localized: "Double-tap to remove reaction", bundle: .module)
                            : String(localized: "Double-tap to react", bundle: .module)
                    )
                    .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
                }
            }
            .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
        }
    }
}

struct MessageFooterMetadataView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    var onDarkMedia = false
    let onShowReaders: () -> Void

    private var metadataForeground: AnyShapeStyle {
        onDarkMedia ? AnyShapeStyle(HaloColor.mediaOverlayForeground) : AnyShapeStyle(HaloBubbleSecondaryInk())
    }

    var body: some View {
        HStack(spacing: HaloSpacing.xs) {
            if model.isPinned(row) {
                Image(systemName: "pin.fill")
                    .font(.caption2)
                    .foregroundStyle(metadataForeground)
                    .accessibilityLabel(String(localized: "Pinned", bundle: .module))
            }
            if row.isEdited {
                Text("Edited", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(metadataForeground)
                    .timelineMetadata()
            }
            if row.endsRun, let time = row.time {
                Text(time)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(metadataForeground)
                    .timelineMetadata()
            }
            if let delivery = row.shownDelivery {
                DeliveryIndicator(delivery: delivery, row: row, model: model, onDarkMedia: onDarkMedia, showReaders: onShowReaders)
            } else if row.style == .message, row.endsRun, row.showsReadStatus, row.seenBy > 0 {
                // Read receipts under others' end-of-run messages sit in the reserved 16 pt footer so height never jumps.
                ReceiptButtonView(row: row, model: model, onDarkMedia: onDarkMedia, onShowReaders: onShowReaders)
            }
        }
        .frame(minHeight: 16)
    }
}

private struct MessageExternalFooterView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onTriggerActions: () -> Void
    let onShowReaders: () -> Void

    private var isFailedDelivery: Bool {
        if case .failed = row.delivery { return true }
        return false
    }

    var body: some View {
        if isFailedDelivery {
            HStack(spacing: HaloSpacing.xs) {
                if model.isPinned(row) {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityLabel(String(localized: "Pinned", bundle: .module))
                }
                if row.isEdited {
                    Text("Edited", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(HaloColor.textSecondary)
                        .timelineMetadata()
                }
                Button(action: onTriggerActions) {
                    HStack(spacing: HaloSpacing.xs) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(HaloTypography.caption)
                        Text(row.status ?? String(localized: "Not sent", bundle: .module))
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(HaloColor.danger)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xs)
                    .background(HaloColor.danger.opacity(0.1), in: .capsule)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.vertical, -HaloSpacing.s)
                .accessibilityLabel(String(localized: "\(row.status ?? String(localized: "Not sent", bundle: .module)). Tap to retry", bundle: .module))
                .accessibilityIdentifier("delivery-failed")
            }
            .frame(minHeight: 16)
            .haloBackdropChip()
        } else {
            MediaSmokedFooterChip { onDarkMedia in
                MessageFooterMetadataView(row: row, model: model, onDarkMedia: onDarkMedia, onShowReaders: onShowReaders)
            }
        }
    }
}

private struct MessageTextBodyView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    @Environment(\.haloOnSolidBubble) private var onSolidBubble

    var body: some View {
        if let richText = row.richText {
            RichTextMessageView(
                document: richText,
                isOwn: row.style == .ownMessage,
                loadEmoticon: { mxc in await model.emoticonData(for: mxc) }
            )
        } else {
            let words = row.styled ?? AttributedString(row.text)
            Text(onSolidBubble ? words.underliningLinks() : words)
        }
    }
}

private struct MessageTextBubbleView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let bubbleFill: HaloBubbleFill
    let bubbleCorners: HaloBubbleCorners
    let embedsSenderInsideBubble: Bool
    let embedsFooterInsideBubble: Bool
    let quotesInTextBubble: Bool
    let onOpenThread: ((EventID) -> Void)?
    let onShowReaders: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.haloPaper) private var paper
    @Environment(\.haloBubbleTheme) private var theme
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    private var style: HaloTextBubbleStyle {
        .style(isOwn: row.style == .ownMessage, paper: paper, theme: theme, hasBackdrop: hasBackdrop)
    }

    private var fill: AnyShapeStyle {
        switch style {
        case .filled: AnyShapeStyle(bubbleFill)
        case .solid: AnyShapeStyle(HaloColor.paperOwn)
        case .bare: AnyShapeStyle(.clear)
        }
    }

    /// Opens the thread this message started; `nil` when the bubble has no line for it.
    private var openThread: (() -> Void)? {
        guard let onOpenThread, let eventID = row.eventID, row.holdsThreadRow(style: style, showsKlipyMedia: model.showsKlipyMedia)
        else { return nil }
        return { onOpenThread(eventID) }
    }

    private var usesBubbleColumn: Bool {
        embedsSenderInsideBubble || (row.reply != nil && quotesInTextBubble)
    }

    @ViewBuilder private var bodyAndFooter: some View {
        if embedsFooterInsideBubble {
            BubbleBodyAndFooterLayout(
                forceStacked: dynamicTypeSize.isAccessibilitySize || row.isEdited || model.translations.state(of: row) != nil || row.text.contains("\n") || row.richText != nil,
                maxInlineTextWidth: horizontalSizeClass == .regular ? 220 : 110,
                fillsProposedWidth: usesBubbleColumn || openThread != nil
            ) {
                words
                MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders)
            }
        } else {
            words
        }
    }

    @ViewBuilder private var words: some View {
        if model.translations.state(of: row) == nil {
            MessageTextBodyView(row: row, model: model)
        } else {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                MessageTextBodyView(row: row, model: model)
                MessageTranslationView(row: row, model: model)
            }
        }
    }

    private var paddedContent: some View {
        Group {
            if usesBubbleColumn {
                ReplyBubbleColumn(spacing: 3, fillsProposedWidth: openThread != nil) {
                    if embedsSenderInsideBubble, let sender = row.sender {
                        SenderNameLabel(name: sender, ink: AnyShapeStyle(AvatarTint.senderColor(for: sender, dark: colorScheme == .dark)))
                            .font(HaloTypography.senderName)
                            .timelineMetadata()
                    }
                    if let reply = row.reply, quotesInTextBubble {
                        ReplyQuoteCard(reply: reply) { Task { await model.navigation.jumpToReplyOriginal(from: row) } }
                    }
                    bodyAndFooter
                }
            } else {
                bodyAndFooter
            }
        }
        .padding(.horizontal, style == .bare ? HaloSpacing.xs : HaloSpacing.m)
        .padding(.top, style == .bare ? HaloSpacing.xxs : (embedsSenderInsideBubble ? 7 : HaloSpacing.s))
        .padding(.bottom, style == .bare ? HaloSpacing.xxs : (embedsFooterInsideBubble ? 7 : HaloSpacing.s))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let openThread {
                    ReplyBubbleColumn(spacing: 0) {
                        paddedContent
                        ThreadRow(row: row, model: model, open: openThread)
                    }
                } else {
                    paddedContent
                }
            }
            .haloTextBubbleInks(style)
            .haloHuggingMaxWidth(horizontalSizeClass == .regular ? HaloLayout.textBubbleMaxWidth : nil)
            .background(fill, in: bubbleCorners.shape)
            .haloBackdropBase(corners: bubbleCorners)
            .haloContrastBorder(corners: bubbleCorners)
            .opacity(row.status == nil ? 1 : 0.6)
            .modifier(OptionalTextDragModifier(text: TimelineDragExtractor.text(for: row)))
            if row.isUnproven {
                Label { Text("Can't be verified: it may not come from this person.", bundle: .module) } icon: { Image(systemName: "exclamationmark.shield") }
                    .font(.caption2)
                    .foregroundStyle(HaloColor.textSecondary)
                    .haloBackdropChip()
                    .accessibilityIdentifier("unproven-sender")
            }
            if row.needsNewerHalo {
                Text("Update Halo to see this message as it was meant.", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(HaloColor.textSecondary)
                    .haloBackdropChip()
            }
        }
    }
}

private struct MediaPhotoTileContainer: View {
    let row: TimelineRow
    let image: TimelineRow.Image
    let model: TimelineViewModel
    let corners: HaloBubbleCorners
    let senderName: String?
    let showsCornerFooter: Bool
    let onOpenPhoto: ((String) -> Void)?
    let onShowReaders: () -> Void

    var body: some View {
        ThumbnailView(
            image: image,
            model: model,
            isSticker: row.isSticker,
            corners: corners,
            onOpen: (!row.isSticker && model.mediaState.showsPreview(of: image)) ? { onOpenPhoto?(row.id) } : nil
        )
        .modifier(OptionalPhotoHairlineModifier(enabled: !row.isSticker, corners: corners))
        .overlay(alignment: .topLeading) {
            if !row.isSticker, let senderName {
                MediaCornerSenderPill(name: senderName)
                    .padding(HaloSpacing.s)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !row.isSticker, showsCornerFooter {
                MediaCornerFooterPill {
                    MessageFooterMetadataView(row: row, model: model, onDarkMedia: true, onShowReaders: onShowReaders)
                }
                .padding(HaloSpacing.s)
            }
        }
        .accessibilityLabel(
            row.isSticker
                ? StickerName.readable(row.text) ?? String(localized: "Sticker", bundle: .module)
                : String(localized: "Image", bundle: .module))
    }
}

private struct OptionalPhotoHairlineModifier: ViewModifier {
    let enabled: Bool
    let corners: HaloBubbleCorners

    func body(content: Content) -> some View {
        if enabled {
            content.haloMediaHairline(corners: corners)
        } else {
            content
        }
    }
}

private struct KlipyMediaContainer: View {
    let row: TimelineRow
    let url: URL
    let model: TimelineViewModel
    let corners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let onShowReaders: () -> Void

    var body: some View {
        KlipyMessageMedia(url: url, model: model, corners: corners)
            .haloMediaHairline(corners: corners)
            .overlay(alignment: .topLeading) {
                if let senderName {
                    MediaCornerSenderPill(name: senderName)
                        .padding(HaloSpacing.s)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showsFooter {
                    MediaCornerFooterPill {
                        MessageFooterMetadataView(row: row, model: model, onDarkMedia: true, onShowReaders: onShowReaders)
                    }
                    .padding(HaloSpacing.s)
                }
            }
            .opacity(row.status == nil ? 1 : 0.6)
    }
}

private struct InteractiveBubbleContainer: View {
    let row: TimelineRow
    let object: InteractiveTimelineState.Object
    let model: TimelineViewModel
    let bubbleFill: HaloBubbleFill
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let onShowReaders: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            if let senderName {
                BubbleEmbeddedSenderLabel(name: senderName)
            }
            InteractiveCardView(row: row, object: object, model: model)
            if showsFooter {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders)
                }
            }
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, senderName != nil ? 7 : HaloSpacing.m)
        .padding(.bottom, showsFooter ? 7 : HaloSpacing.m)
        .background(bubbleFill, in: bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
    }
}

private struct MessageMediaAndCardStack: View {
    let row: TimelineRow
    let slices: PhotoSlicesView?
    let model: TimelineViewModel
    let bubbleFill: HaloBubbleFill
    let bubbleCorners: HaloBubbleCorners
    let embeddedSenderName: String?
    let embedsFooter: Bool
    let embedsSenderInsideTextBubble: Bool
    let embedsFooterInsideTextBubble: Bool
    let quotesInTextBubble: Bool
    let onOpenThread: ((EventID) -> Void)?
    let onOpenPhoto: ((String) -> Void)?
    let onShowReaders: () -> Void

    var body: some View {
        VStack(alignment: row.style == .ownMessage ? .trailing : .leading, spacing: 2) {
            if let slices {
                slices
            } else if let image = row.image {
                MediaPhotoTileContainer(
                    row: row,
                    image: image,
                    model: model,
                    corners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsCornerFooter: embedsFooter && !row.showsText,
                    onOpenPhoto: onOpenPhoto,
                    onShowReaders: onShowReaders
                )
            }
            if let file = row.file {
                FileTileView(
                    file: file,
                    isOpening: model.mediaState.openingRow == row.id,
                    model: model,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    open: { Task { await model.mediaState.openFile(row) } },
                    cancel: { model.mediaState.cancelOpenFile() },
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
            }
            if let audio = row.audio {
                AudioBubbleView(
                    row: row,
                    audio: audio,
                    model: model,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
            }
            if let video = row.video {
                VideoPosterView(
                    row: row,
                    video: video,
                    isOpening: model.mediaState.openingVideoRow == row.id,
                    model: model,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    open: { Task { await model.mediaState.openVideo(row) } },
                    cancel: { model.mediaState.cancelOpenVideo() },
                    footer: {
                        MessageFooterMetadataView(
                            row: row,
                            model: model,
                            onDarkMedia: video.caption == nil,
                            onShowReaders: onShowReaders
                        )
                    }
                )
            }
            if let location = row.location {
                LocationCardView(
                    location: location,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
                .opacity(row.status == nil ? 1 : 0.6)
            }
            if let live = row.liveLocation {
                LiveLocationCardView(
                    live: live,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    onStop: live.isOwn && live.isActive ? { Task { await model.stopLiveLocation() } } : nil,
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
                .opacity(row.status == nil ? 1 : 0.6)
            }
            if let life = row.life, !row.isUnproven {
                LifeCardView(
                    content: life,
                    isOwn: row.style == .ownMessage,
                    isSuperseded: row.lifeSuperseded,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    footer: (embedsFooter && !row.showsText)
                        ? AnyView(MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders))
                        : nil
                )
                .opacity(row.status == nil ? 1 : 0.6)
            }
            if let object = row.interactive, row.showsInteractiveCard {
                if case .card = object {
                    // A card is its own object, not text in a bubble (ADR-0030).
                    InteractiveCardView(row: row, object: object, model: model)
                } else if case .effect = object {
                    // Effects float bare in the timeline without bubble, sender name, time, or read status.
                    InteractiveCardView(row: row, object: object, model: model)
                } else {
                    InteractiveBubbleContainer(
                        row: row,
                        object: object,
                        model: model,
                        bubbleFill: bubbleFill,
                        bubbleCorners: bubbleCorners,
                        senderName: embeddedSenderName,
                        showsFooter: embedsFooter,
                        onShowReaders: onShowReaders
                    )
                }
            }
            if let notice = row.badgeNotice {
                BadgeNoticeRow(
                    row: row,
                    notice: notice,
                    model: model,
                    bubbleCorners: bubbleCorners,
                    showsFooter: embedsFooter,
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
                .opacity(row.status == nil ? 1 : 0.6)
            }
            if let step = row.cardStep {
                CardStepRow(step: step, model: model)
                    .opacity(row.status == nil ? 1 : 0.6)
            }
            if let poll = row.poll {
                PollCardView(
                    row: row,
                    poll: poll,
                    model: model,
                    isOwn: row.style == .ownMessage,
                    bubbleCorners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    footer: { MessageFooterMetadataView(row: row, model: model, onShowReaders: onShowReaders) }
                )
            }
            if let url = row.klipyURL, model.showsKlipyMedia {
                KlipyMediaContainer(
                    row: row,
                    url: url,
                    model: model,
                    corners: bubbleCorners,
                    senderName: embeddedSenderName,
                    showsFooter: embedsFooter,
                    onShowReaders: onShowReaders
                )
            } else if row.isJumboEmoji {
                Text(row.text)
                    .font(.largeTitle)
                    .padding(.vertical, HaloSpacing.xxs)
                    .opacity(row.status == nil ? 1 : 0.6)
                    .modifier(OptionalTextDragModifier(text: TimelineDragExtractor.text(for: row)))
            } else if row.showsText {
                MessageTextBubbleView(
                    row: row,
                    model: model,
                    bubbleFill: bubbleFill,
                    bubbleCorners: bubbleCorners,
                    embedsSenderInsideBubble: embedsSenderInsideTextBubble,
                    embedsFooterInsideBubble: embedsFooterInsideTextBubble,
                    quotesInTextBubble: quotesInTextBubble,
                    onOpenThread: onOpenThread,
                    onShowReaders: onShowReaders
                )
            }
            if let link = model.linkPreviewURL(for: row) {
                LinkPreviewCardView(url: link, isOwn: row.style == .ownMessage, model: model)
            }
        }
    }
}

private struct MessageRowContent: View {
    @Environment(\.haloPaper) private var paper
    @Environment(\.haloBubbleTheme) private var theme
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    let row: TimelineRow
    let stack: [TimelineRow]
    let model: TimelineViewModel
    let hasActions: Bool
    let onOpenThread: ((EventID) -> Void)?
    let onOpenPhoto: ((String) -> Void)?
    let onTriggerActions: () -> Void
    let onReactionHaptic: () -> Void
    let onShowReaders: () -> Void
    let onShowInfo: () -> Void
    let onShowSource: () -> Void
    let onRequestDelete: () -> Void
    let onRequestReport: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?
    let onPresent: (RowPresentation, TimelineRow) -> Void

    private var isStack: Bool { stack.count > 1 }

    private var slices: PhotoSlicesView? {
        guard isStack else { return nil }
        return PhotoSlicesView(
            rows: stack,
            shown: row,
            model: model,
            corners: bubbleCorners,
            senderName: embedsSenderInsideContent ? row.sender : nil,
            showsFooter: embedsFooterInsideContent,
            onOpenThread: onOpenThread,
            onOpenPhoto: onOpenPhoto,
            onPresent: onPresent,
            onReactionHaptic: onReactionHaptic,
            onSaveAsSticker: onSaveAsSticker
        )
    }

    private var bubbleFill: HaloBubbleFill { HaloBubbleFill(isOwn: row.style == .ownMessage) }

    private var bubbleCorners: HaloBubbleCorners {
        HaloBubbleCorners.grouped(isOwn: row.style == .ownMessage, continuesRun: row.continuesRun, endsRun: row.endsRun)
    }

    private var isHaloEffect: Bool {
        if case .effect = row.interactive, row.showsInteractiveCard { return true }
        return false
    }

    private var isHaloCard: Bool {
        if case .card = row.interactive, row.showsInteractiveCard { return true }
        return false
    }

    /// Pure emoji and Halo Emoji float bare without sender name, timestamp, or read status.
    private var isBareExpressive: Bool {
        row.isJumboEmoji || isHaloEffect
    }

    /// Halo Card already prints "From … · To …" and Badge already prints "<sender> awarded …".
    private var hidesSenderName: Bool {
        isBareExpressive || isHaloCard || row.badgeNotice != nil
    }

    private var isInteractiveBubbleObject: Bool {
        guard row.showsInteractiveCard else { return false }
        switch row.interactive {
        case .dice, .list, .ledger, .wheel, .coinTransfer: return true
        default: return false
        }
    }

    private var hasTextBubble: Bool {
        row.showsText && !row.isJumboEmoji && !(row.klipyURL != nil && model.showsKlipyMedia)
    }

    private var hasNonTextContentAbove: Bool {
        row.image != nil || row.file != nil || row.audio != nil || row.video != nil
            || row.location != nil || row.liveLocation != nil || row.showsLifeCard
            || (row.interactive != nil && row.showsInteractiveCard)
            || row.badgeNotice != nil || row.cardStep != nil || row.poll != nil
    }

    private var isFailedDelivery: Bool {
        if case .failed = row.delivery { return true }
        return false
    }

    private var hasEmbeddedSurface: Bool {
        (hasTextBubble && !hasNonTextContentAbove)
            || (row.image != nil && !row.isSticker)
            || row.file != nil
            || row.audio != nil
            || row.video != nil
            || row.location != nil
            || row.liveLocation != nil
            || row.showsLifeCard
            || row.poll != nil
            || isInteractiveBubbleObject
            || (row.klipyURL != nil && model.showsKlipyMedia)
    }

    private var wantsSender: Bool {
        !hidesSenderName && row.style == .message && !row.continuesRun && row.sender != nil
    }

    private var embedsSenderInsideContent: Bool {
        wantsSender && hasEmbeddedSurface
    }

    private var hasFooterMetadata: Bool {
        if isBareExpressive { return isFailedDelivery }
        return model.isPinned(row) || row.shownDelivery != nil || row.isEdited || (row.endsRun && row.time != nil)
    }

    private var embedsFooterInsideContent: Bool {
        hasFooterMetadata && !isFailedDelivery && model.linkPreviewURL(for: row) == nil
            && (hasEmbeddedSurface || row.badgeNotice != nil || hasTextBubble)
    }

    /// How far reactions reach over the message: no more than the free edge under its last line.
    private static let reactionOverlap: CGFloat = 7

    /// Reactions sit on the edge of what they belong to, unless the message ends in bare text or emoji they would cover.
    private var reactionsOverlap: Bool {
        guard hasEmbeddedSurface, !(hasFooterMetadata && !embedsFooterInsideContent) else { return false }
        return !(hasTextBubble && row.style == .message && avatarLeadsRun)
    }

    private var quotesInTextBubble: Bool {
        row.quotesReplyInTextBubble(showsKlipyMedia: model.showsKlipyMedia)
    }

    private var allowsDoubleTapReaction: Bool {
        !isStack && row.eventID != nil && row.poll == nil && row.audio == nil && !row.showsInteractiveCard
    }

    /// Text without a bubble reads from its first line, so on paper the picture stands beside the name, not under the run.
    private var avatarLeadsRun: Bool {
        HaloTextBubbleStyle.style(isOwn: false, paper: paper, theme: theme, hasBackdrop: hasBackdrop) == .bare
    }

    private var avatarAlignment: VerticalAlignment {
        if isBareExpressive { return .bareMiddle }
        return avatarLeadsRun ? .top : .bottom
    }

    var body: some View {
        VStack(alignment: row.style == .ownMessage ? .trailing : .leading, spacing: HaloSpacing.xs) {
            // A bare emoji has no bubble to share a bottom edge with: the picture sits level with its middle.
            HStack(alignment: avatarAlignment, spacing: 6) {
                if row.style == .message {
                    if avatarLeadsRun ? !row.continuesRun : row.endsRun {
                        SenderAvatar(name: row.sender ?? "?", ref: row.avatar, model: model)
                    } else {
                        Color.clear.frame(width: SenderAvatar.messageSize, height: 1)
                    }
                }
                VStack(alignment: row.style == .ownMessage ? .trailing : .leading, spacing: 4) {
                    if wantsSender && !embedsSenderInsideContent, let sender = row.sender {
                        WhisperSenderPill(name: sender)
                    }
                    if let reply = row.reply, !quotesInTextBubble {
                        // No text bubble of its own to hold the quote (a photo, sticker, file…): the quote gets a small bubble above it.
                        ReplyQuoteCard(reply: reply) { Task { await model.navigation.jumpToReplyOriginal(from: row) } }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(HaloSpacing.xs)
                            .background(bubbleFill, in: bubbleCorners.shape)
                            .haloBackdropBase(corners: bubbleCorners)
                    }
                    MessageMediaAndCardStack(
                        row: row,
                        slices: slices,
                        model: model,
                        bubbleFill: bubbleFill,
                        bubbleCorners: bubbleCorners,
                        embeddedSenderName: embedsSenderInsideContent ? row.sender : nil,
                        embedsFooter: embedsFooterInsideContent,
                        embedsSenderInsideTextBubble: embedsSenderInsideContent && hasTextBubble && !hasNonTextContentAbove,
                        embedsFooterInsideTextBubble: embedsFooterInsideContent && hasTextBubble,
                        quotesInTextBubble: quotesInTextBubble,
                        onOpenThread: onOpenThread,
                        onOpenPhoto: onOpenPhoto,
                        onShowReaders: onShowReaders
                    )
                    .alignmentGuide(.bareMiddle) { $0[VerticalAlignment.center] }
                    .contentShape(.rect)
                    // In a stack each slice has these for its own photo.
                    .modifier(MessageDesktopActionsModifier(
                        row: row,
                        model: model,
                        hasActions: hasActions && !isStack,
                        onOpenThread: onOpenThread,
                        onTriggerActions: onTriggerActions,
                        onReactionHaptic: onReactionHaptic,
                        onShowInfo: onShowInfo,
                        onShowSource: onShowSource,
                        onRequestDelete: onRequestDelete,
                        onRequestReport: onRequestReport,
                        onSaveAsSticker: onSaveAsSticker,
                        isBareText: row.style == .message && hasTextBubble && !hasNonTextContentAbove && avatarLeadsRun
                    ))
                    .onTapGesture(count: 2) {
                        guard allowsDoubleTapReaction else { return }
                        onReactionHaptic()
                        Task { await model.toggleReaction(on: row, key: "👍") }
                    }
                    if hasFooterMetadata && !embedsFooterInsideContent {
                        MessageExternalFooterView(
                            row: row,
                            model: model,
                            onTriggerActions: onTriggerActions,
                            onShowReaders: onShowReaders
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: row.style == .ownMessage ? .trailing : .leading)
                .modifier(MessageAccessibilityActions(
                    row: row, model: model, isOffered: !isStack, onShowInfo: onShowInfo, onRequestDelete: onRequestDelete))
            }
            if !row.reactions.isEmpty {
                MessageReactionBarView(row: row, model: model, onReactionHaptic: onReactionHaptic)
                    .padding(.leading, row.style == .message ? SenderAvatar.messageSize + 6 : 0)
                    .padding(.horizontal, reactionsOverlap ? 10 : 0)
                    .padding(.top, reactionsOverlap ? -(HaloSpacing.xs + Self.reactionOverlap) : 0)
                    .allowsHitTesting(!(isStack && model.selection.isSelecting))
            }
        }
        .padding(row.style == .ownMessage ? .leading : .trailing, 48)
        .overlay(alignment: .bottomTrailing) {
            // Mid-run incoming messages have no footer; placing receipts in the existing 48 pt trailing gutter keeps row height strictly constant (0 pt jump).
            if !isBareExpressive, row.style == .message, !row.endsRun, row.showsReadStatus, row.seenBy > 0 {
                ReceiptButtonView(row: row, model: model, onShowReaders: onShowReaders)
            }
        }
    }
}

/// A message's actions for VoiceOver and Switch Control. A photo stack has them on each slice, for that slice's photo.
struct MessageAccessibilityActions: ViewModifier {
    let row: TimelineRow
    let model: TimelineViewModel
    var isOffered = true
    let onShowInfo: () -> Void
    let onRequestDelete: () -> Void

    func body(content: Content) -> some View {
        content.accessibilityActions {
            if isOffered {
                if row.eventID != nil {
                    Button(String(localized: "Reply", bundle: .module)) { model.composer.beginReply(row) }
                    if row.canForward, model.canForward {
                        Button(String(localized: "Forward", bundle: .module)) { model.beginForward(row) }
                    }
                    if row.isSelectable {
                        Button(String(localized: "Select", bundle: .module)) { Task { await model.selection.begin(with: row) } }
                    }
                    if model.reminders.canRemind(row) {
                        Button(String(localized: "Remind me", bundle: .module)) { model.reminders.beginPicking(row) }
                    }
                    Button(String(localized: "Message info", bundle: .module)) { onShowInfo() }
                    Button(String(localized: "React thumbs up", bundle: .module)) { Task { await model.toggleReaction(on: row, key: "👍") } }
                    Button(String(localized: "More reactions", bundle: .module)) { model.composer.beginReactionPicker(row) }
                    if row.isOwn {
                        if row.canEdit { Button(String(localized: "Edit", bundle: .module)) { model.composer.beginEdit(row) } }
                        Button(String(localized: "Delete", bundle: .module)) { onRequestDelete() }
                    }
                } else if row.failedLocalID != nil {
                    Button(String(localized: "Message info", bundle: .module)) { onShowInfo() }
                    if row.canSendAnyway { Button(String(localized: "Send anyway", bundle: .module)) { Task { await model.sendAnyway(row) } } }
                    Button(String(localized: "Try again", bundle: .module)) { Task { await model.retry(row) } }
                    Button(String(localized: "Delete", bundle: .module)) { Task { await model.discard(row) } }
                }
            }
        }
    }
}

private struct NoticeRowContent: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let hasActions: Bool
    let onTriggerActions: () -> Void
    let onReactionHaptic: () -> Void
    let onShowReaders: () -> Void
    let onShowInfo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let richText = row.richText {
                    RichTextMessageView(
                        document: richText,
                        isOwn: false,
                        loadEmoticon: { mxc in await model.emoticonData(for: mxc) }
                    )
                        .font(.callout)
                        .haloBackdropChip()
                        .modifier(OptionalTextDragModifier(text: TimelineDragExtractor.text(for: row)))
                } else {
                    Text(row.styled ?? AttributedString(row.text)).font(.callout).haloBackdropCaption()
                        .modifier(OptionalTextDragModifier(text: TimelineDragExtractor.text(for: row)))
                }
            }
            .contentShape(.rect)
            .modifier(ScrollSafeLongPressModifier(enabled: hasActions, onTrigger: onTriggerActions))
            if row.isEdited || (row.showsReadStatus && row.seenBy > 0) {
                HStack(spacing: HaloSpacing.xs) {
                    if row.isEdited {
                        Text("Edited", bundle: .module)
                            .font(.caption2)
                            .foregroundStyle(HaloColor.textSecondary)
                            .timelineMetadata()
                    }
                    Spacer(minLength: HaloSpacing.xs)
                    if row.showsReadStatus && row.seenBy > 0 { ReceiptButtonView(row: row, model: model, onShowReaders: onShowReaders) }
                }
                .frame(minHeight: 16)
            }
            MessageReactionBarView(row: row, model: model, onReactionHaptic: onReactionHaptic)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityActions {
            if row.eventID != nil {
                Button(String(localized: "Reply", bundle: .module)) { model.composer.beginReply(row) }
                if row.canForward, model.canForward {
                    Button(String(localized: "Forward", bundle: .module)) { model.beginForward(row) }
                }
                if model.reminders.canRemind(row) {
                    Button(String(localized: "Remind me", bundle: .module)) { model.reminders.beginPicking(row) }
                }
                Button(String(localized: "Message info", bundle: .module)) { onShowInfo() }
                Button(String(localized: "More reactions", bundle: .module)) { model.composer.beginReactionPicker(row) }
            }
        }
    }
}

private struct EmoteRowContent: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let hasActions: Bool
    let onTriggerActions: () -> Void
    let onReactionHaptic: () -> Void
    let onShowReaders: () -> Void
    let onShowInfo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let richText = row.richText {
                    HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
                        if let sender = row.sender, !sender.isEmpty {
                            Text(sender).italic()
                        }
                        RichTextMessageView(
                            document: richText,
                            isOwn: row.isOwn,
                            loadEmoticon: { mxc in await model.emoticonData(for: mxc) }
                        )
                        .italic()
                    }
                    .haloBackdropChip()
                } else {
                    Text(row.text).italic()
                        .haloBackdropChip()
                }
            }
                .modifier(OptionalTextDragModifier(text: TimelineDragExtractor.text(for: row)))
                .contentShape(.rect)
                .modifier(ScrollSafeLongPressModifier(enabled: hasActions, onTrigger: onTriggerActions))
            if row.isEdited || (row.showsReadStatus && row.seenBy > 0) {
                HStack(spacing: HaloSpacing.xs) {
                    if row.isEdited {
                        Text("Edited", bundle: .module)
                            .font(.caption2)
                            .foregroundStyle(HaloColor.textSecondary)
                            .timelineMetadata()
                    }
                    Spacer(minLength: HaloSpacing.xs)
                    if row.showsReadStatus && row.seenBy > 0 { ReceiptButtonView(row: row, model: model, onShowReaders: onShowReaders) }
                }
                .frame(minHeight: 16)
            }
            MessageReactionBarView(row: row, model: model, onReactionHaptic: onReactionHaptic)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityActions {
            if row.eventID != nil {
                Button(String(localized: "Reply", bundle: .module)) { model.composer.beginReply(row) }
                if row.canForward, model.canForward {
                    Button(String(localized: "Forward", bundle: .module)) { model.beginForward(row) }
                }
                if model.reminders.canRemind(row) {
                    Button(String(localized: "Remind me", bundle: .module)) { model.reminders.beginPicking(row) }
                }
                Button(String(localized: "Message info", bundle: .module)) { onShowInfo() }
                Button(String(localized: "More reactions", bundle: .module)) { model.composer.beginReactionPicker(row) }
            }
        }
    }
}

public extension EnvironmentValues {
    /// Opens the app's verification and recovery-key screen for an unreadable message; `nil` hides the buttons.
    @Entry var unlockMessages: (@MainActor (UnreadableMessage.Action) -> Void)?
}

struct PlaceholderRowContent: View {
    let row: TimelineRow
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.unlockMessages) private var unlockMessages
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var corners: HaloBubbleCorners {
        .grouped(isOwn: row.isOwn, continuesRun: row.continuesRun, endsRun: row.endsRun)
    }

    /// Lets a little of a chat picture through, so it reads as what is left of a message rather than as one.
    private var fill: AnyShapeStyle {
        guard hasBackdrop else { return AnyShapeStyle(HaloBubbleFill(isOwn: false)) }
        let opaque = reduceTransparency || contrast == .increased
        return AnyShapeStyle(HaloColor.bgElevated.opacity(opaque ? 1 : RoomBackdropChip.opacity))
    }

    var body: some View {
        // A deleted, unreadable or unknown message still belongs to its sender: a quiet bubble on their side, in the shape of
        // the message it stands for, aligned with the incoming avatar column when from someone else.
        HStack(alignment: .top, spacing: 6) {
            if !row.isOwn { Color.clear.frame(width: SenderAvatar.messageSize, height: 1) }
            VStack(alignment: row.isOwn ? .trailing : .leading, spacing: 2) {
                if !row.isOwn, !row.continuesRun, let sender = row.sender { SenderNameLabel(name: sender, ink: AnyShapeStyle(.foreground)).font(HaloTypography.senderName).haloBackdropCaption().timelineMetadata() }
                explanation
                    .padding(.horizontal, HaloSpacing.m)
                    .padding(.vertical, HaloSpacing.s)
                    .background(fill, in: corners.shape)
                    .haloContrastBorder(corners: corners)
            }
            .frame(maxWidth: .infinity, alignment: row.isOwn ? .trailing : .leading)
        }
        .padding(row.isOwn ? .leading : .trailing, 48)
    }

    private var explanation: some View {
        // The button stands beside the words, or under them once large text leaves no room.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s)) : AnyLayout(HStackLayout(spacing: HaloSpacing.s))
        return layout {
            // Not a `Label`: in a list it reserves a wide column for its icon.
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: RowView.placeholderSymbol(row.placeholder)).font(.footnote).accessibilityHidden(true)
                Text(row.text).font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)  // beside the button it would be cut off instead of wrapping
                if row.endsRun, row.unlockAction == nil, let time = row.time {
                    Text(time).font(.caption2).monospacedDigit().fixedSize().timelineMetadata()
                }
            }
            .foregroundStyle(HaloColor.textSecondary)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(row.unreadable == nil ? "placeholder-message" : "unreadable-message")
            if let action = row.unlockAction, let unlockMessages {
                Button { unlockMessages(action) } label: {
                    Text(Self.title(of: action))
                        .font(HaloTypography.senderName)
                        .foregroundStyle(HaloColor.accentInk)
                        .padding(.horizontal, HaloSpacing.m)
                        .frame(minHeight: 32)
                        .background(HaloColor.accent.opacity(0.14), in: .capsule)
                        .fixedSize()
                        .padding(.vertical, 6)  // 44 pt to tap
                        .contentShape(.rect)
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(Self.spokenTitle(of: action))
                .accessibilityIdentifier("unlock-messages")
                .padding(.vertical, -6)
                .padding(.trailing, -6)
            }
        }
    }

    private static func title(of action: UnreadableMessage.Action) -> String {
        switch action {
        case .verifyDevice: String(localized: "Verify", bundle: .module)
        case .enterRecoveryKey: String(localized: "Enter key", bundle: .module)
        }
    }

    /// Says what the short title leaves to the sentence above it.
    private static func spokenTitle(of action: UnreadableMessage.Action) -> String {
        switch action {
        case .verifyDevice: String(localized: "Verify this device", bundle: .module)
        case .enterRecoveryKey: String(localized: "Enter recovery key", bundle: .module)
        }
    }
}

/// Bottom sheet with grabber presented on long-press of a message bubble (no full-row lift or floating window).
private struct MessageActionsSheet: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onViewInfo: () -> Void
    let onRequestDelete: () -> Void
    let onRequestReport: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var isLoadingSticker = false
    @State private var stickerError: String?
    @State private var copyFeedback = 0

    private static let sheetReactions = ["👍", "❤️", "😂", "😮", "🎉", "😀"]

    private var reactedKeys: Set<String> {
        Set(row.reactions.filter(\.reactedByMe).map(\.key))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let stickerError {
                HaloBanner(
                    tone: .danger,
                    icon: "exclamationmark.triangle.fill",
                    message: stickerError,
                    onDismiss: { self.stickerError = nil }
                )
                .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .padding(.horizontal, HaloSpacing.m)
                .padding(.bottom, HaloSpacing.xs)
            }

            if row.eventID != nil {
                reactionStrip
                ScrollView {
                    VStack(spacing: HaloSpacing.s) {
                        conversationGroup
                        toolsGroup
                        detailsGroup
                        destructiveGroup
                    }
                    .padding(.horizontal, HaloSpacing.m)
                    .padding(.top, HaloSpacing.xs)
                    .padding(.bottom, HaloSpacing.l)
                }
            } else if row.failedLocalID != nil {
                VStack(spacing: HaloSpacing.s) {
                    actionCard {
                        actionRow(String(localized: "Message info", bundle: .module), systemImage: "info.circle") {
                            dismiss()
                            onViewInfo()
                        }
                    }
                    actionCard {
                        if row.canSendAnyway {
                            actionRow(String(localized: "Send anyway", bundle: .module), systemImage: "paperplane") {
                                dismiss()
                                Task { await model.sendAnyway(row) }
                            }
                            rowDivider
                        }
                        actionRow(String(localized: "Try again", bundle: .module), systemImage: "arrow.clockwise") {
                            dismiss()
                            Task { await model.retry(row) }
                        }
                    }
                    actionCard {
                        actionRow(String(localized: "Delete", bundle: .module), systemImage: "trash", isDestructive: true) {
                            dismiss()
                            Task { await model.discard(row) }
                        }
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.xs)
                Spacer(minLength: 0)
            }
        }
        .haloFeedback(.success, trigger: copyFeedback)
        .presentationBackground(HaloColor.bgPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: HaloSpacing.s) {
            SenderAvatar(name: row.sender ?? (row.isOwn ? String(localized: "You", bundle: .module) : "?"), ref: row.avatar, model: model, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.sender ?? (row.isOwn ? String(localized: "You", bundle: .module) : String(localized: "Message", bundle: .module)))
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(1)
                Text(row.shortPreview)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: HaloSpacing.s)
            if let time = row.time {
                Text(time)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
        .padding(.horizontal, HaloSpacing.l)
        .padding(.top, HaloSpacing.l)
        .padding(.bottom, HaloSpacing.m)
    }

    private var reactionStrip: some View {
        let active = reactedKeys
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: HaloSpacing.s) {
                ForEach(Self.sheetReactions, id: \.self) { emoji in
                    let isSelected = active.contains(emoji)
                    Button {
                        dismiss()
                        Task { await model.toggleReaction(on: row, key: emoji) }
                    } label: {
                        Text(emoji)
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(
                                isSelected ? HaloColor.accent.opacity(0.18) : HaloColor.bgSecondary,
                                in: Circle()
                            )
                            .overlay {
                                if isSelected {
                                    Circle().strokeBorder(HaloColor.accent, lineWidth: 1.5)
                                }
                            }
                            .contentShape(.circle)
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Button {
                    dismiss()
                    model.composer.beginReactionPicker(row)
                } label: {
                    Image(systemName: "face.smiling")
                        .font(.title3)
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(HaloColor.bgSecondary, in: Circle())
                        .contentShape(.circle)
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(String(localized: "More reactions", bundle: .module))
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.bottom, HaloSpacing.xs)
        }
    }

    private var conversationGroup: some View {
        actionCard {
            actionRow(String(localized: "Reply", bundle: .module), systemImage: "arrowshape.turn.up.left") {
                dismiss()
                model.composer.beginReply(row)
            }
            if let onOpenThread, let eventID = row.eventID {
                rowDivider
                actionRow(String(localized: "Reply in thread", bundle: .module), systemImage: "bubble.left.and.text.bubble.right") {
                    dismiss()
                    onOpenThread(row.threadRoot ?? eventID)
                }
            }
            if row.canForward, model.canForward {
                rowDivider
                actionRow(String(localized: "Forward", bundle: .module), systemImage: "arrowshape.turn.up.right") {
                    dismiss()
                    model.beginForward(row)
                }
            }
            if row.isSelectable {
                rowDivider
                actionRow(String(localized: "Select", bundle: .module), systemImage: "checkmark.circle") {
                    dismiss()
                    Task { await model.selection.begin(with: row) }
                }
                .accessibilityIdentifier("selectMessages")
            }
        }
    }

    private var toolsGroup: some View {
        let hasCopy = {
            #if canImport(UIKit)
            return row.copyableText != nil
            #else
            return false
            #endif
        }()
        let hasOpenFile = row.audio != nil || row.video != nil
        let hasSticker = row.image != nil && onSaveAsSticker != nil
        let pinned = model.isPinned(row)

        return actionCard {
            #if canImport(UIKit)
            if let text = row.copyableText {
                actionRow(String(localized: "Copy", bundle: .module), systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = text
                    copyFeedback += 1
                    dismiss()
                }
                rowDivider
            }
            if let transcript = model.transcripts.transcript(of: row) {
                actionRow(String(localized: "Copy transcript", bundle: .module), systemImage: "text.quote") {
                    UIPasteboard.general.string = transcript.text
                    copyFeedback += 1
                    dismiss()
                }
                rowDivider
            }
            if let translation = model.translations.translation(of: row) {
                actionRow(String(localized: "Copy translation", bundle: .module), systemImage: "translate") {
                    UIPasteboard.general.string = translation.text
                    copyFeedback += 1
                    dismiss()
                }
                rowDivider
            }
            #endif
            if model.translations.canTranslate(row) {
                actionRow(String(localized: "Translate", bundle: .module), systemImage: "translate") {
                    dismiss()
                    model.translations.translate(row)
                }
                .accessibilityIdentifier("translate-message")
                rowDivider
            } else if model.translations.state(of: row) != nil {
                actionRow(String(localized: "Hide translation", bundle: .module), systemImage: "eye.slash") {
                    dismiss()
                    model.translations.hide(row)
                }
                .accessibilityIdentifier("hide-translation")
                rowDivider
            }
            if hasOpenFile {
                actionRow(String(localized: "Open file", bundle: .module), systemImage: "square.and.arrow.up") {
                    dismiss()
                    Task { await model.mediaState.openFile(row) }
                }
                rowDivider
            } else if hasCopy && !hasSticker {
                EmptyView()
            }
            if let image = row.image, let onSaveAsSticker {
                actionRow(
                    String(localized: "Add to Stickers", bundle: .module),
                    systemImage: "face.smiling",
                    isBusy: isLoadingSticker
                ) {
                    saveAsSticker(image: image, handler: onSaveAsSticker)
                }
                .disabled(isLoadingSticker)
                rowDivider
            }
            actionRow(
                pinned ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module),
                systemImage: pinned ? "pin.slash" : "pin"
            ) {
                dismiss()
                Task { await model.togglePin(row) }
            }
            if model.reminders.canRemind(row) {
                rowDivider
                Menu {
                    ReminderMenuItems(row: row, model: model.reminders) { dismiss() }
                } label: {
                    actionLabel(ReminderMenuItems.title(for: row, model: model.reminders), systemImage: model.reminders.reminder(for: row) == nil ? "bell" : "bell.fill")
                }
                .buttonStyle(.haloPressRow)
                .accessibilityIdentifier("remind-me")
            }
        }
    }

    private var detailsGroup: some View {
        actionCard {
            actionRow(String(localized: "Message info", bundle: .module), systemImage: "info.circle") {
                dismiss()
                onViewInfo()
            }
            if row.isEdited {
                rowDivider
                actionRow(String(localized: "View edit history", bundle: .module), systemImage: "clock.arrow.circlepath") {
                    dismiss()
                    Task { await model.showEditHistory(row) }
                }
            }
            if row.isOwn, row.canEdit {
                rowDivider
                actionRow(String(localized: "Edit", bundle: .module), systemImage: "pencil") {
                    dismiss()
                    model.composer.beginEdit(row)
                }
            }
        }
    }

    @ViewBuilder
    private var destructiveGroup: some View {
        if row.isOwn {
            actionCard {
                actionRow(String(localized: "Delete", bundle: .module), systemImage: "trash", isDestructive: true) {
                    dismiss()
                    onRequestDelete()
                }
            }
        } else if model.canReport(row) {
            actionCard {
                actionRow(String(localized: "Report…", bundle: .module), systemImage: "exclamationmark.bubble", isDestructive: true) {
                    dismiss()
                    onRequestReport()
                }
                .accessibilityIdentifier("reportMessage")
                .accessibilityLabel(String(localized: "Report message", bundle: .module))
            }
        }
    }

    private func saveAsSticker(image: TimelineRow.Image, handler: @escaping (Data, String) -> Void) {
        guard !isLoadingSticker else { return }
        let isSticker = row.isSticker
        let filename = row.text.isEmpty ? "sticker.png" : row.text
        isLoadingSticker = true
        stickerError = nil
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
            isLoadingSticker = false
            if let loaded {
                dismiss()
                handler(loaded, filename)
            } else {
                stickerError = String(localized: "Couldn't load the image to add as a sticker.", bundle: .module)
            }
        }
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 52)
    }

    private func actionCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
    }

    private func actionRow(
        _ title: String,
        systemImage: String,
        isDestructive: Bool = false,
        isBusy: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { actionLabel(title, systemImage: systemImage, isDestructive: isDestructive, isBusy: isBusy) }
            .buttonStyle(.haloPressRow)
    }

    private func actionLabel(_ title: String, systemImage: String, isDestructive: Bool = false, isBusy: Bool = false) -> some View {
        HStack(spacing: HaloSpacing.m) {
            Image(systemName: systemImage)
                .font(HaloTypography.body)
                .frame(width: 24, alignment: .center)
            Text(title)
                .font(HaloTypography.body)
            Spacer()
            if isBusy {
                ProgressView().controlSize(.small)
            }
        }
        .foregroundStyle(isDestructive ? HaloColor.danger : HaloColor.textPrimary)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

struct SenderAvatar: View {
    let name: String
    let ref: MediaRef?
    let model: TimelineViewModel
    /// Beside a message; a run's other rows leave the same width empty so their bubbles line up.
    static let messageSize: CGFloat = 36
    var size: CGFloat = messageSize
    @State private var data: Data?

    var body: some View {
        AvatarCircle(name: name, imageData: data, size: size, showsOuterFrame: false)
            .accessibilityHidden(true)
            .task(id: ref) {
                data = nil
                guard let ref else { return }
                data = await model.mediaState.avatarData(ref)
            }
    }
}
/// Everyone who has read up to a message, behind a tap on the avatars.
struct ReadersView: View {
    let row: TimelineRow
    let model: TimelineViewModel
    let onOpenInfo: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    init(row: TimelineRow, model: TimelineViewModel, onOpenInfo: (() -> Void)? = nil) {
        self.row = row
        self.model = model
        self.onOpenInfo = onOpenInfo
    }

    var body: some View {
        NavigationStack {
            List(row.allReaders) { reader in
                MessageInfoReaderRow(
                    reader: reader,
                    model: model,
                    formattedReadAt: reader.readAt.map(model.formatInfoTimestamp)
                )
            }
            .navigationTitle(String(localized: "Seen by", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onOpenInfo {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Message info", bundle: .module)) { onOpenInfo() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension View {
    /// A sender's name, a time or a delivery mark: read-only text and glyphs inside a row that takes a double tap (to like) and
    /// a long press (the actions). Left as part of that row they count as small tap targets for the accessibility audit
    /// ("Hit area is too small"); the row's gestures still work everywhere else on it.
    func timelineMetadata() -> some View {
        accessibilityRespondsToUserInteraction(false)
    }
}

/// The state of an own message beside its time, the same for every kind of message: an open circle while it
/// is sending, a circle with a check once the server has it, the readers' pictures (tap for the list) once someone has read
/// it, and a warning while it isn't sent. Unconfirmed things look unconfirmed.
struct DeliveryIndicator: View {
    let delivery: TimelineRow.Delivery
    let row: TimelineRow
    let model: TimelineViewModel
    var onDarkMedia = false
    let showReaders: () -> Void

    static func symbolName(for delivery: TimelineRow.Delivery) -> String? {
        switch delivery {
        case .sending: "circle.dotted"
        case .failed: "exclamationmark.circle.fill"
        case .sent: "checkmark.circle"
        case .read: nil
        }
    }

    private var metadataForeground: AnyShapeStyle {
        onDarkMedia ? AnyShapeStyle(HaloColor.mediaOverlayForeground) : AnyShapeStyle(HaloBubbleSecondaryInk())
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch delivery {
        case .sending:
            Image(systemName: "circle.dotted")
                .font(HaloTypography.caption)
                .foregroundStyle(metadataForeground)
                .haloSymbolPulse(reduceMotion: reduceMotion)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Sending", bundle: .module))
                .accessibilityIdentifier("delivery-sending")
                .timelineMetadata()
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.danger)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.status ?? String(localized: "Not sent", bundle: .module))
                .accessibilityIdentifier("delivery-failed")
                .timelineMetadata()
        case .sent:
            Image(systemName: "checkmark.circle")
                .font(HaloTypography.caption)
                .foregroundStyle(metadataForeground)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Sent", bundle: .module))
                .accessibilityIdentifier("delivery-sent")
                .timelineMetadata()
        case .read:
            // The pictures are 17 pt; the button reaches 14 pt past them on every side (a 45 pt target) and the
            // negative padding gives that space back, so the row's layout doesn't change.
            Button(action: showReaders) {
                ReceiptAvatars(row: row, model: model, onDarkMedia: onDarkMedia).padding(Self.hitSlop).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("delivery-read")
            .padding(-Self.hitSlop)
        }
    }

    static let hitSlop: CGFloat = 14
}

/// Up to three small pictures of the people who have read up to this message, and "+N" for the rest.
struct ReceiptAvatars: View {
    let row: TimelineRow
    let model: TimelineViewModel
    var onDarkMedia = false

    var body: some View {
        HStack(spacing: HaloSpacing.xxs) {
            HStack(spacing: -4) {
                ForEach(row.readers) { reader in
                    SenderAvatar(name: reader.name, ref: reader.avatar, model: model, size: 16)
                        .overlay(Circle().stroke(onDarkMedia ? AnyShapeStyle(HaloColor.mediaBackdrop) : AnyShapeStyle(.background), lineWidth: 1))
                }
            }
            if row.seenBy > row.readers.count {
                Text("+\(row.seenBy - row.readers.count)")
                    .font(.caption2)
                    .foregroundStyle(onDarkMedia ? AnyShapeStyle(HaloColor.mediaOverlayForeground) : AnyShapeStyle(HaloBubbleSecondaryInk()))
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Seen by \(row.readers.map(\.name).joined(separator: ", "))", bundle: .module) + (row.seenBy > row.readers.count ? String(localized: " and \(row.seenBy - row.readers.count) more", bundle: .module) : ""))
    }
}

/// Wraps reaction chips onto multiple lines, aligned to the message's own side (leading for incoming, trailing for own).
struct ReactionFlowLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let lines = rows(for: subviews, maxWidth: maxWidth)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.reduce(0) { $0 + $1.height } + max(0, CGFloat(lines.count - 1)) * spacing
        return CGSize(width: min(width, maxWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = rows(for: subviews, maxWidth: bounds.width)
        var y = bounds.minY
        for line in lines {
            var x = alignment == .trailing ? bounds.maxX - line.width : bounds.minX
            for (index, size) in line.items {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + spacing
        }
    }

    private struct Line {
        var items: [(Int, CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, maxWidth: CGFloat) -> [Line] {
        var result: [Line] = []
        var current = Line()
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let nextWidth = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if !current.items.isEmpty, nextWidth > maxWidth {
                result.append(current)
                current = Line()
            }
            current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append((index, size))
        }
        if !current.items.isEmpty { result.append(current) }
        return result
    }
}

#endif
