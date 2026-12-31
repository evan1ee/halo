#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Pointer hover quick-action pill and the long-press / right-click context menu for message rows on regular-width iPad / Mac;
/// on a phone's width a long press opens the actions sheet instead.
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
    /// Text without a bubble gets some room around it when it is lifted; more would take in the edge of the avatar beside it.
    var isBareText = false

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
                #if canImport(UIKit)
                .haloContextMenu(cornerRadius: HaloRadius.bubble, outset: isBareText ? HaloSpacing.xs : 0) {
                    MessageMenu(
                        row: row,
                        model: model,
                        onOpenThread: onOpenThread,
                        onShowInfo: onShowInfo,
                        onShowSource: onShowSource,
                        onRequestDelete: onRequestDelete,
                        onRequestReport: onRequestReport,
                        onSaveAsSticker: onSaveAsSticker
                    ).sections
                }
                #endif
        } else {
            content.modifier(ScrollSafeLongPressModifier(enabled: hasActions, onTrigger: onTriggerActions))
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
#endif
