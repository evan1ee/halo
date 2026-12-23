#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// In-room search in the composer's place: while searching, the composer's field
/// becomes the search field ("Search"), with previous (older) / next (newer) stepping and a close button beside it on the
/// right where the mic / send button goes. "No matches", the thread link, errors and the indexing state sit above it where
/// the composer's own accessory rows go; the match count isn't shown. There is no search bar at the top. Full AX5 Dynamic
/// Type and VoiceOver support.
///
/// It reports its field's focus to the composer's `ComposerInputController`, so the area under the composer holds the
/// keyboard's height exactly as for the message field.
public struct RoomSearchInput: View {
    @Bindable private var model: RoomSearchViewModel
    private let input: ComposerInputController?
    private let onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)?
    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        model: RoomSearchViewModel,
        input: ComposerInputController? = nil,
        onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)? = nil
    ) {
        self.model = model
        self.input = input
        self.onOpenThreadMessage = onOpenThreadMessage
    }

    public var body: some View {
        VStack(spacing: HaloSpacing.s) {
            if model.showsStatusRows {
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    if model.showsEmptyState {
                        Text(model.emptyStateText)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("room-search-empty")
                    }
                    if let thread = model.selectedThreadMatch, let onOpenThreadMessage {
                        threadMatchButton(thread, action: onOpenThreadMessage)
                    }
                    if let error = model.errorMessage {
                        errorRow(error)
                    }
                    if let notice = model.indexNotice {
                        indexingRow(notice)
                    }
                }
                .padding(HaloSpacing.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .haloGlass(in: .rect(cornerRadius: HaloRadius.bubble, style: .continuous))
                .transition(HaloMotion.slide(from: .bottom, reduceMotion: reduceMotion))
            }
            searchInputRow
        }
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.showsStatusRows)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("room-search-bar")
        .onChange(of: fieldFocused) { _, focused in input?.fieldFocusChanged(focused) }
        .onChange(of: input?.state.wantsFieldFocus ?? false) { _, wants in if fieldFocused != wants { fieldFocused = wants } }
        .onAppear { if !model.holdsFocus { fieldFocused = true } }
        .onChange(of: model.holdsFocus) { _, holds in if !holds { fieldFocused = true } }
    }

    /// The composer's input row in search mode: the field with "Search" in it · ↑ ↓ · close, on the right where the mic / send
    /// button sits. One × only: no separate clear button in the field.
    private var searchInputRow: some View {
        HStack(alignment: .bottom, spacing: HaloSpacing.s) {
            TextField(String(localized: "Search", bundle: .module), text: $model.query)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($fieldFocused)
                .onSubmit { model.submit() }
                .padding(.vertical, 11)
                .padding(.horizontal, HaloSpacing.l)
                .accessibilityLabel(String(localized: "Search in chat", bundle: .module))
                .accessibilityIdentifier("room-search-field")
                .frame(minHeight: 44)
                .haloGlass(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))

            stepButtons

            ComposerCircleButton(systemImage: "xmark", label: String(localized: "Close search", bundle: .module)) {
                fieldFocused = false
                model.close()
            }
            .accessibilityIdentifier("room-search-close")
        }
    }

    /// ↑ (older) and ↓ (newer) in one glass capsule beside the close button. No match count is shown;
    /// VoiceOver reads it as the buttons' value.
    private var stepButtons: some View {
        HStack(spacing: 0) {
            stepButton(
                "chevron.up", enabled: model.canStepPrevious,
                label: String(localized: "Previous match", bundle: .module),
                hint: String(localized: "Jumps to an older matching message", bundle: .module),
                identifier: "room-search-prev"
            ) { model.stepPrevious() }
            stepButton(
                "chevron.down", enabled: model.canStepNext,
                label: String(localized: "Next match", bundle: .module),
                hint: String(localized: "Jumps to a newer matching message", bundle: .module),
                identifier: "room-search-next"
            ) { model.stepNext() }
        }
        .haloGlass(.regular.interactive(), in: .capsule)
    }

    private func stepButton(
        _ systemImage: String, enabled: Bool, label: String, hint: String, identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            fieldFocused = false
            action()
        } label: {
            ComposerGlyph(systemImage)
                .foregroundStyle(enabled ? HaloColor.accent : HaloColor.textSecondary.opacity(0.4))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityValue(model.positionText ?? "")
        .accessibilityHint(hint)
        .accessibilityIdentifier(identifier)
        .accessibilityShowsLargeContentViewer { Label(label, systemImage: systemImage) }
    }

    private func threadMatchButton(
        _ match: RoomSearchViewModel.ThreadMatch,
        action: @escaping @MainActor (EventID, EventID) -> Void
    ) -> some View {
        Button {
            fieldFocused = false
            action(match.rootEvent, match.eventID)
        } label: {
            Label(String(localized: "Open thread", bundle: .module), systemImage: "bubble.left.and.text.bubble.right")
                .font(HaloTypography.caption.weight(.medium))
                .foregroundStyle(HaloColor.accent)
                .padding(.horizontal, HaloSpacing.s)
                .padding(.vertical, HaloSpacing.xs)
                .background(HaloColor.accent.opacity(0.14), in: .rect(cornerRadius: HaloRadius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(minHeight: 32)
        .accessibilityIdentifier("room-search-open-thread")
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.danger)
                .accessibilityHidden(true)
            Text(message)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.danger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: HaloSpacing.xs)
            Button(String(localized: "Try again", bundle: .module)) { model.retry() }
                .font(HaloTypography.caption.weight(.semibold))
                .foregroundStyle(HaloColor.accent)
                .accessibilityIdentifier("room-search-retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("room-search-error")
    }

    private func indexingRow(_ notice: RoomSearchIndexNotice) -> some View {
        HStack(alignment: .center, spacing: HaloSpacing.xs) {
            if notice.isIndexing {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: notice.isOffline ? "wifi.slash" : "clock.arrow.circlepath")
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityHidden(true)
            }
            Text(notice.text)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("room-search-status")
    }
}
#endif
