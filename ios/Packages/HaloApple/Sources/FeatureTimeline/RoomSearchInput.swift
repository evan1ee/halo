#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// In-room search in the composer's place (MESSAGE_SEARCH FR-8, ROADMAP M20-11): while searching, the composer's field
/// becomes the search field ("Search"), a close button sits on the right where the mic / send button goes, and the match count with
/// previous (older) / next (newer) stepping, the thread link, errors and the indexing state sit above it where the
/// composer's own accessory rows go. There is no search bar at the top. Full AX5 Dynamic Type and VoiceOver support.
///
/// It reports its field's focus to the composer's `ComposerInputController`, so the area under the composer holds the
/// keyboard's height exactly as for the message field (D97, D102).
public struct RoomSearchInput: View {
    @Bindable private var model: RoomSearchViewModel
    private let input: ComposerInputController?
    private let onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)?
    @FocusState private var fieldFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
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
                    if model.showsMatchNavigation {
                        navigationRow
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
        .onAppear { fieldFocused = true }
    }

    /// The composer's input row in search mode: the field with "Search" in it · close, on the right where the mic / send
    /// button sits. One × only: no separate clear button in the field (founder, 2026-11-29).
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

            ComposerCircleButton(systemImage: "xmark", label: String(localized: "Close search", bundle: .module)) {
                fieldFocused = false
                model.close()
            }
            .accessibilityIdentifier("room-search-close")
        }
    }

    @ViewBuilder
    private var navigationRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                HStack(spacing: HaloSpacing.s) {
                    matchStatusLabel
                    Spacer(minLength: HaloSpacing.xs)
                    stepButtons
                }
                if let thread = model.selectedThreadMatch, let onOpenThreadMessage {
                    threadMatchButton(thread, action: onOpenThreadMessage)
                }
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                matchStatusLabel
                if let thread = model.selectedThreadMatch, let onOpenThreadMessage {
                    threadMatchButton(thread, action: onOpenThreadMessage)
                }
                Spacer(minLength: HaloSpacing.xs)
                stepButtons
            }
        }
    }

    @ViewBuilder
    private var matchStatusLabel: some View {
        if model.isLoading && model.navigator.hits.isEmpty {
            HStack(spacing: HaloSpacing.xs) {
                ProgressView().controlSize(.small)
                Text("Searching…", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("room-search-loading")
        } else if model.showsEmptyState {
            Text(model.emptyStateText)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("room-search-empty")
        } else if let position = model.positionText {
            HStack(spacing: HaloSpacing.xs) {
                Text(position)
                    .font(HaloTypography.meta.monospacedDigit())
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityLabel(String(localized: "Match \(position)", bundle: .module))
                    .accessibilityIdentifier("room-search-count")
                if model.isLoadingMore || model.isJumping {
                    ProgressView().controlSize(.mini)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var stepButtons: some View {
        HStack(spacing: HaloSpacing.xxs) {
            Button {
                fieldFocused = false
                model.stepPrevious()
            } label: {
                Image(systemName: "chevron.up")
                    .font(HaloTypography.bodyEmphasis)
                    .frame(width: 44, height: 36)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.canStepPrevious ? HaloColor.accent : HaloColor.textSecondary.opacity(0.4))
            .disabled(!model.canStepPrevious)
            .accessibilityLabel(String(localized: "Previous match", bundle: .module))
            .accessibilityHint(String(localized: "Jumps to an older matching message", bundle: .module))
            .accessibilityIdentifier("room-search-prev")

            Button {
                fieldFocused = false
                model.stepNext()
            } label: {
                Image(systemName: "chevron.down")
                    .font(HaloTypography.bodyEmphasis)
                    .frame(width: 44, height: 36)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.canStepNext ? HaloColor.accent : HaloColor.textSecondary.opacity(0.4))
            .disabled(!model.canStepNext)
            .accessibilityLabel(String(localized: "Next match", bundle: .module))
            .accessibilityHint(String(localized: "Jumps to a newer matching message", bundle: .module))
            .accessibilityIdentifier("room-search-next")
        }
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
