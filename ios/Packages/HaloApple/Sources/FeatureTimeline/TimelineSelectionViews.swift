#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The width kept free at the left of a message for its check mark.
private let selectionCheckColumn: CGFloat = 36

/// Puts a check mark beside a message while several are being selected, and turns a tap anywhere on it into a tick.
///
/// The row inside stays the same view in the same place, so entering selection mode doesn't rebuild the list; only a column for the
/// check mark appears.
struct SelectableRow<Content: View>: View {
    let row: TimelineRow
    let selection: TimelineSelectionModel
    /// The slices of a photo stack are ticked one by one, so the row as a whole isn't.
    var isStack = false
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var picking: Bool { selection.isSelecting && row.isSelectable && !isStack }

    var body: some View {
        // Modifiers, not a stack around the row: the row keeps its place in the list (its swipe actions, its identity).
        content()
            #if canImport(UIKit)
            // Inside the content shape below, which would otherwise widen the message's element to the whole row too.
            .background { if row.style == .message || row.style == .ownMessage { RowElementFrameKeeper() } }
            #endif
            .allowsHitTesting(!picking)
            .padding(.leading, picking ? selectionCheckColumn : 0)
            .overlay(alignment: .leading) {
                if picking {
                    Image(systemName: selection.isSelected(row) ? "checkmark.circle.fill" : "circle")
                        .font(HaloTypography.title)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(selection.isSelected(row) ? HaloColor.accent : HaloColor.textSecondary)
                        .accessibilityHidden(true)
                        .transition(HaloMotion.fade)
                }
            }
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: picking)
            .contentShape(.rect)
            .gesture(TapGesture().onEnded { selection.toggle(row) }, including: picking ? .all : .none)
            .accessibilityAddTraits(picking && selection.isSelected(row) ? [.isSelected] : [])
            .accessibilityActions {
                if picking {
                    Button(selection.isSelected(row) ? String(localized: "Deselect", bundle: .module) : String(localized: "Select", bundle: .module)) {
                        selection.toggle(row)
                    }
                }
            }
    }

}

#if canImport(UIKit)
/// Keeps a message's accessibility element as large as its bubble.
///
/// `List` gives a row whose only accessibility element is a SwiftUI one the frame of the whole cell, so a short message was as wide as
/// the list to VoiceOver and the accessibility audit. It doesn't do that to a row that also holds a UIKit view. This one is empty and is
/// no accessibility element itself, so VoiceOver gets no extra stop. Don't add `accessibilityHidden`: hidden, it no longer counts.
private struct RowElementFrameKeeper: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
#endif

/// The bar that replaces the composer while messages are selected: Cancel, the count, and Copy, Forward and Delete.
struct SelectionBar: View {
    @Bindable var selection: TimelineSelectionModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var copyFeedback = 0

    private var countLabel: String {
        if selection.isDeleting {
            return String(localized: "Deleting…", bundle: .module)
        }
        return selection.count == 0
            ? String(localized: "Select messages", bundle: .module)
            : String(localized: "\(selection.count) selected", bundle: .module)
    }

    var body: some View {
        VStack(spacing: HaloSpacing.xs) {
            HStack {
                Button(String(localized: "Cancel", bundle: .module)) { selection.cancel() }
                    .disabled(selection.isDeleting)
                    .accessibilityIdentifier("selection-cancel")
                Spacer(minLength: HaloSpacing.s)
                Text(countLabel)
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .accessibilityIdentifier("selection-count")
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if let message = selection.report ?? selection.deleteBlockedReason {
                Text(message)
                    .font(HaloTypography.meta)
                    .foregroundStyle(selection.report == nil ? HaloColor.textSecondary : HaloColor.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("selection-report")
            }
            HStack(spacing: HaloSpacing.s) {
                actionButton(String(localized: "Copy", bundle: .module), "doc.on.doc", "selection-copy", enabled: selection.canCopy && !selection.isDeleting) {
                    #if canImport(UIKit)
                    copyFeedback += 1
                    selection.copy { UIPasteboard.general.string = $0 }
                    #endif
                }
                actionButton(String(localized: "Forward", bundle: .module), "arrowshape.turn.up.right", "selection-forward", enabled: selection.canForward) {
                    selection.beginForward()
                }
                actionButton(
                    selection.isDeleting ? String(localized: "Deleting…", bundle: .module) : String(localized: "Delete", bundle: .module),
                    "trash",
                    "selection-delete",
                    enabled: selection.canDelete,
                    destructive: true,
                    isBusy: selection.isDeleting
                ) {
                    Task { await selection.requestDelete() }
                }
            }
        }
        .padding(.horizontal, HaloSpacing.l)
        .padding(.vertical, HaloSpacing.s)
        .haloBarBackground()
        .haloFeedback(.success, trigger: copyFeedback)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selection-bar")
        .alert(
            selection.count == 1
                ? String(localized: "Delete this message for everyone?", bundle: .module)
                : String(localized: "Delete \(selection.count) messages for everyone?", bundle: .module),
            isPresented: $selection.confirmingDelete
        ) {
            Button(String(localized: "Delete", bundle: .module), role: .destructive) { Task { await selection.deleteSelected() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { Text("It can't be undone.", bundle: .module) }
    }

    private func actionButton(
        _ title: String, _ systemImage: String, _ identifier: String,
        enabled: Bool, destructive: Bool = false, isBusy: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: HaloSpacing.xxs) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: systemImage)
                        .font(HaloTypography.body)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                Text(title)
                    .font(HaloTypography.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle((enabled || isBusy) ? (destructive ? HaloColor.danger : HaloColor.accent) : HaloColor.textSecondary.opacity(0.5))
        .disabled(!enabled)
        .accessibilityIdentifier(identifier)
    }
}
#endif
