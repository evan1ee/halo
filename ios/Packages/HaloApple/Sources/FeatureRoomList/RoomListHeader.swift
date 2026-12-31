#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Pending room invitation row with preview details and Accept/Decline actions.
/// Shared by the header capsule's card and `RoomListView` when the Invites filter is active.
struct RoomListInviteRow: View {
    let row: RoomListViewModel.Row
    @Bindable var model: RoomListViewModel
    @State private var confirmingDecline = false
    @State private var loadingPreview = false

    var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.m) {
            AvatarView(
                name: row.name,
                ref: model.invitePreviews[row.id]?.avatar ?? row.avatar,
                size: RoomListViewModel.rowAvatarSize,
                showsOuterFrame: false,
                cached: { [model] in model.cachedAvatar($0) }
            ) { [model] in
                await model.avatarData($0)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(row.name).fontWeight(.bold).lineLimit(1)
                Text(
                    row.inviter.map { String(localized: "Invitation from \($0)", bundle: .module) }
                        ?? String(localized: "Invitation", bundle: .module)
                )
                .font(.caption)
                .foregroundStyle(HaloColor.textSecondary)
                if let preview = model.invitePreviews[row.id] {
                    if let topic = preview.topic, !topic.isEmpty {
                        Text(topic).font(.caption)
                    }
                    if let members = preview.memberCount {
                        Text(String(localized: "\(members) members", bundle: .module))
                            .font(.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                } else {
                    Button {
                        loadingPreview = true
                        Task {
                            await model.previewInvite(row.id)
                            loadingPreview = false
                        }
                    } label: {
                        HStack(spacing: HaloSpacing.xs) {
                            Text("Show details", bundle: .module)
                            if loadingPreview { ProgressView().controlSize(.small) }
                        }
                    }
                    .font(HaloTypography.meta)
                    .buttonStyle(.borderless)
                    .disabled(loadingPreview)
                    .frame(minHeight: 34)
                    .contentShape(.rect)
                    .accessibilityIdentifier("previewInvite-\(row.name)")
                }
                let isAnswering = model.answeringInvites.contains(row.id)
                // Side by side, or stacked where large text would cut the titles short.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HaloSpacing.s) { answers(isAnswering: isAnswering) }
                    VStack(alignment: .leading, spacing: HaloSpacing.s) { answers(isAnswering: isAnswering) }
                }
                .disabled(isAnswering)
            }
            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                dimensions[.leading]
            }
        }
        .padding(.vertical, HaloSpacing.xs)
        .accessibilityIdentifier("invite-\(row.name)")
        .confirmationDialog(
            String(localized: "Decline invitation to \(row.name)?", bundle: .module),
            isPresented: $confirmingDecline,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Decline", bundle: .module), role: .destructive) {
                Task { await model.declineInvite(row.id) }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
    }

    @ViewBuilder
    private func answers(isAnswering: Bool) -> some View {
        Button(String(localized: "Accept", bundle: .module)) {
            Task { await model.acceptInvite(row.id) }
        }
        .buttonStyle(.haloPrimary(.small))
        .accessibilityLabel(String(localized: "Accept invitation to \(row.name)", bundle: .module))
        Button(String(localized: "Decline", bundle: .module), role: .destructive) {
            confirmingDecline = true
        }
        .buttonStyle(.haloDestructive(.small))
        .accessibilityLabel(String(localized: "Decline invitation to \(row.name)", bundle: .module))
        if isAnswering {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel(String(localized: "Waiting for the server", bundle: .module))
        }
    }
}

/// The chat list's status capsule: a short line, and a card below it when there is something to act on.
struct RoomListHeaderCapsule: View {
    @Bindable var model: RoomListViewModel
    /// The filter chips stand in the list below (iPad and Mac sidebar), so the capsule leaves the filter to them.
    var filterShownInList = false
    @State private var showingDetails = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var status: RoomListViewModel.HeaderStatus? { model.headerStatus(filterShownInList: filterShownInList) }

    var body: some View {
        Group {
            if let status {
                if status.kind == .filter {
                    Button { model.showAllChats() } label: { label(status) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(spoken(status))
                        .accessibilityHint(String(localized: "Shows all chats", bundle: .module))
                } else if model.headerHasDetails {
                    Button { showingDetails = true } label: { label(status) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(spoken(status))
                        .popover(isPresented: $showingDetails, arrowEdge: .top) {
                            RoomListHeaderDetails(model: model)
                        }
                } else {
                    label(status)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken(status))
                }
            }
        }
        .accessibilityIdentifier(Self.identifier(status?.kind))
        .onChange(of: model.headerHasDetails) { _, hasDetails in if !hasDetails { showingDetails = false } }
        // The failure shows above the search field, which the card would keep dimmed and out of VoiceOver's reach.
        .onChange(of: model.actionFailure?.id) { _, id in if id != nil { showingDetails = false } }
        .onChange(of: status?.spoken) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private func spoken(_ status: RoomListViewModel.HeaderStatus) -> String {
        guard status.otherInvitations > 0 else { return status.spoken }
        let invitations = String(localized: "\(status.otherInvitations) invitations", bundle: .module)
        return "\(status.spoken), \(invitations)"  // l10n:exempt: two localised phrases joined for VoiceOver
    }

    private func label(_ status: RoomListViewModel.HeaderStatus) -> some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: status.icon)
                .foregroundStyle(Self.tint(status.kind))
            Text(status.title)
                .foregroundStyle(HaloColor.textPrimary)
                .lineLimit(1)
                .haloNumericTextTransition(reduceMotion: reduceMotion)
            if status.otherInvitations > 0 {
                HStack(spacing: HaloSpacing.xxs) {
                    Image(systemName: "envelope.open.fill")
                    Text(verbatim: "\(status.otherInvitations)")
                }
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.accent)
            }
            if status.kind == .filter {
                Image(systemName: "xmark")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, HaloSpacing.m)
        .frame(minHeight: HaloToolbarTitle.minimumHeight)
        .contentShape(.capsule)
        .haloGlass(model.headerHasDetails || status.kind == .filter ? .regular.interactive() : .regular, in: .capsule)
        .accessibilityShowsLargeContentViewer()
    }

    private static func identifier(_ kind: RoomListViewModel.HeaderStatus.Kind?) -> String {
        switch kind {
        case .connection: "sync-indicator"
        case .filter: "active-filter"
        case .focus, .invitations, nil: "room-list-header-banner"
        }
    }

    private static func tint(_ kind: RoomListViewModel.HeaderStatus.Kind) -> Color {
        switch kind {
        case .connection(let isWarning): isWarning ? HaloColor.warning : HaloColor.textSecondary
        case .focus, .filter, .invitations: HaloColor.accent
        }
    }
}

/// The card under the capsule, as tall as what it holds: the Focus narrowing the list, and pending invitations.
private struct RoomListHeaderDetails: View {
    @Bindable var model: RoomListViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                if model.isFocusFiltering, let chats = model.focusChats {
                    VStack(alignment: .leading, spacing: HaloSpacing.s) {
                        Label(String(localized: "Focus: showing \(chats.title.lowercased()) only", bundle: .module), systemImage: "moon.fill")
                            .font(HaloTypography.bodyEmphasis)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(String(localized: "Show all chats", bundle: .module)) { model.suspendFocusFilter() }
                            .buttonStyle(.haloSecondary(.small))
                            .accessibilityIdentifier("focus-show-all")
                    }
                    if !model.inviteRows.isEmpty { Divider() }
                }
                ForEach(model.inviteRows) { row in
                    RoomListInviteRow(row: row, model: model)
                    if row.id != model.inviteRows.last?.id { Divider() }
                }
            }
            .padding(HaloSpacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(idealWidth: 340, maxHeight: 480)
        .fixedSize(horizontal: false, vertical: true)
        .presentationCompactAdaptation(.popover)
    }
}

/// A failed change, above the search field: what failed, "Try again", and a way to dismiss it.
struct RoomListFailureBar: View {
    let model: RoomListViewModel
    let failure: RoomListViewModel.ActionFailure

    var body: some View {
        HaloToastBanner(
            tone: .danger,
            icon: "exclamationmark.triangle.fill",
            message: failure.message,
            actionTitle: String(localized: "Try again", bundle: .module),
            onAction: { Task { await model.retryFailedAction() } },
            onDismiss: { model.dismissActionError() }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("room-list-failure")
    }
}
#endif
