#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Photos one person sent in a row, as folding slices: one is open, the others are thin. A tap opens a slice, a tap on the open one
/// shows it full screen. Taps only, never a sideways drag: that belongs to swipe to reply.
struct PhotoSlicesView: View {
    let rows: [TimelineRow]
    /// The open photo as the stack shows it (`TimelineRow.shown(in:)`).
    let shown: TimelineRow
    let model: TimelineViewModel
    let corners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let onOpenThread: ((EventID) -> Void)?
    let onOpenPhoto: ((String) -> Void)?
    let onPresent: (RowPresentation, TimelineRow) -> Void
    let onReactionHaptic: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var openIndex: Int { rows.firstIndex { $0.id == shown.id } ?? 0 }

    private var position: String { String(localized: "\(openIndex + 1) of \(rows.count)", bundle: .module) }

    private func open(_ row: TimelineRow) {
        HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) { model.photoStacks.open(row.id, in: rows) }
    }

    /// A menu, sheet or question is about the photo it was asked for on, so that photo opens first.
    private func present(_ presentation: RowPresentation, _ row: TimelineRow) {
        open(row)
        onPresent(presentation, row)
    }

    var body: some View {
        let window = PhotoSliceLayout.window(count: rows.count, open: openIndex)
        // One shape whatever is open or loaded, so the row never changes height under the reader.
        Color.clear
            .aspectRatio(5 / 4, contentMode: .fit)
            .frame(maxWidth: horizontalSizeClass == .regular ? 340 : .infinity)
            .overlay {
                GeometryReader { geometry in
                    let widths = PhotoSliceLayout.widths(total: geometry.size.width, slices: window.count)
                    HStack(spacing: PhotoSliceLayout.gap) {
                        ForEach(Array(zip(window, rows[window])), id: \.1.id) { index, row in
                            PhotoSlice(
                                row: row,
                                number: index + 1,
                                count: rows.count,
                                hiddenCount: PhotoSliceLayout.hiddenCount(at: index, in: window, count: rows.count),
                                isOpen: index == openIndex,
                                model: model,
                                onOpenThread: onOpenThread,
                                onTap: { tap(row, isOpen: index == openIndex) },
                                onPresent: { present($0, row) },
                                onReactionHaptic: onReactionHaptic,
                                onSaveAsSticker: onSaveAsSticker
                            )
                            .frame(width: index == openIndex ? widths.open : widths.closed)
                            .transition(HaloMotion.fade)
                        }
                    }
                }
            }
            .clipShape(corners.shape)
            .overlay(alignment: .topLeading) {
                if let senderName {
                    MediaCornerSenderPill(name: senderName)
                        .padding(HaloSpacing.s)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                MediaCornerFooterPill {
                    HStack(spacing: HaloSpacing.xs) {
                        Text(verbatim: showsFooter ? "\(position) ·" : position)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(HaloColor.mediaOverlayForeground)
                            .timelineMetadata()
                            .accessibilityLabel(position)
                        if showsFooter {
                            MessageFooterMetadataView(row: shown, model: model, onDarkMedia: true, onShowReaders: { onPresent(.readers, shown) })
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)  // larger, it would cover the photos it counts
                .padding(HaloSpacing.s)
                .allowsHitTesting(!model.selection.isSelecting)
            }
    }

    private func tap(_ row: TimelineRow, isOpen: Bool) {
        if model.selection.isSelecting {
            model.selection.toggle(row)
        } else if isOpen {
            onOpenPhoto?(row.id)
        } else {
            open(row)
        }
    }
}

private struct PhotoSlice: View {
    let row: TimelineRow
    let number: Int
    let count: Int
    let hiddenCount: Int?
    let isOpen: Bool
    let model: TimelineViewModel
    let onOpenThread: ((EventID) -> Void)?
    let onTap: () -> Void
    let onPresent: (RowPresentation) -> Void
    let onReactionHaptic: () -> Void
    let onSaveAsSticker: ((Data, String) -> Void)?

    private static let corners = HaloBubbleCorners(uniform: HaloRadius.small)

    private var selecting: Bool { model.selection.isSelecting }
    private var hasActions: Bool { (row.eventID != nil || row.failedLocalID != nil) && !selecting }
    /// The open photo handles its own taps: it may ask to be shown or loaded again first.
    private var takesTapsItself: Bool { isOpen && !selecting }

    private var label: String { String(localized: "Photo \(number) of \(count)", bundle: .module) }

    private var value: String {
        var parts: [String] = []
        if let status = row.status { parts.append(status) }
        parts += row.reactions.map { "\($0.key) \($0.count)" }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        if let image = row.image {
            ThumbnailView(
                image: image,
                model: model,
                corners: Self.corners,
                slice: isOpen ? .open : .closed,
                // Without its own button when the slice has one: hidden, that button still counted as a second element.
                onOpen: takesTapsItself && model.mediaState.showsPreview(of: image) ? onTap : nil
            )
            .haloMediaHairline(corners: Self.corners)
            .allowsHitTesting(takesTapsItself)
            .modifier(OpenSliceAccessibility(isOffered: takesTapsItself, label: label, value: value))
            .overlay {
                if !takesTapsItself {
                    Button(action: onTap) { SliceMarks(row: row, hiddenCount: hiddenCount, isOpen: isOpen, model: model) }
                        .buttonStyle(ScrollFriendlyTapButtonStyle())
                        .accessibilityLabel(label)
                        .accessibilityValue(value)
                        .accessibilityIdentifier("photo-slice")
                        .accessibilityHint(selecting ? "" : String(localized: "Opens this photo in the stack", bundle: .module))
                        .accessibilityAddTraits(selecting && model.selection.isSelected(row) ? .isSelected : [])
                }
            }
            .contentShape(.rect)
            .modifier(ScrollSafeLongPressModifier(enabled: hasActions, onTrigger: { onPresent(.actions) }))
            .modifier(MessageDesktopActionsModifier(
                row: row,
                model: model,
                hasActions: hasActions,
                onOpenThread: onOpenThread,
                onTriggerActions: { onPresent(.actions) },
                onReactionHaptic: onReactionHaptic,
                onShowInfo: { onPresent(.info) },
                onShowSource: { onPresent(.source) },
                onRequestDelete: { onPresent(.delete) },
                onRequestReport: { onPresent(.report) },
                onSaveAsSticker: onSaveAsSticker
            ))
            .onTapGesture(count: 2) {
                guard takesTapsItself, row.eventID != nil else { return }
                onReactionHaptic()
                Task { await model.toggleReaction(on: row, key: "👍") }
            }
            .modifier(MessageAccessibilityActions(
                row: row, model: model, onShowInfo: { onPresent(.info) }, onRequestDelete: { onPresent(.delete) }))
        }
    }
}

private struct OpenSliceAccessibility: ViewModifier {
    let isOffered: Bool
    let label: String
    let value: String

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(isOffered ? label : "")
            .accessibilityValue(isOffered ? value : "")
            .accessibilityIdentifier(isOffered ? "photo-slice-open" : "")
            .accessibilityHidden(!isOffered)
    }
}

/// What a slice that isn't in full view must still tell: more photos behind it, not sent, reactions, and whether it is selected.
private struct SliceMarks: View {
    let row: TimelineRow
    let hiddenCount: Int?
    let isOpen: Bool
    let model: TimelineViewModel

    var body: some View {
        ZStack {
            Color.clear
            if !isOpen {
                if hiddenCount != nil { RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous).fill(HaloColor.mediaOverlayBackground) }
                // In the middle: the sender's name and the time cover the stack's corners.
                VStack(spacing: HaloSpacing.xs) {
                    if let hiddenCount {
                        Text(verbatim: "+\(hiddenCount)")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.mediaOverlayForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    if row.hasFailed {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(HaloColor.mediaOverlayForeground, HaloColor.danger)
                    } else if let reaction = row.reactions.first {
                        Text(reaction.key)
                    }
                }
                .font(HaloTypography.caption)
            }
        }
        .overlay(alignment: .top) {
            if model.selection.isSelecting, row.isSelectable {
                Image(systemName: model.selection.isSelected(row) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                    .background(HaloColor.mediaOverlayBackground, in: .circle)
                    .padding(.top, HaloSpacing.s)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)  // the slices keep their width; VoiceOver reads the same facts
        .contentShape(.rect)
    }
}

/// Reports a list item's messages as seen. A photo joining a stack that is already on screen gets no visibility change of its own.
struct EntryVisibility: ViewModifier {
    let entry: TimelineEntry
    let model: TimelineViewModel
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            // A row counts as seen when at least half of it is on screen; the 0.5 s dwell is in the view model.
            .onScrollVisibilityChange(threshold: 0.5) {
                visible = $0
                model.entryVisibility(entry, isVisible: $0)
            }
            .onChange(of: entry.rows.map(\.eventID)) {
                if visible, entry.isStack { model.entryVisibility(entry, isVisible: true) }
            }
            .onDisappear {
                visible = false
                model.entryVisibility(entry, isVisible: false)
            }
    }
}
#endif
