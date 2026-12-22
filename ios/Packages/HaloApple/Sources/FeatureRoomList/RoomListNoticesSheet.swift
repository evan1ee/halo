#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Pending room invitation row with preview details and Accept/Decline actions.
/// Shared by `RoomListNoticesSheet` and `RoomListView` when the Invites filter is active.
struct RoomListInviteRow: View {
    let row: RoomListViewModel.Row
    @Bindable var model: RoomListViewModel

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
                .foregroundStyle(.secondary)
                if let preview = model.invitePreviews[row.id] {
                    if let topic = preview.topic, !topic.isEmpty {
                        Text(topic).font(.caption)
                    }
                    if let members = preview.memberCount {
                        Text(String(localized: "\(members) members", bundle: .module))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button(String(localized: "Show details", bundle: .module)) {
                        Task { await model.previewInvite(row.id) }
                    }
                    .font(.caption)
                    .accessibilityIdentifier("previewInvite-\(row.name)")
                }
                HStack {
                    Button(String(localized: "Accept", bundle: .module)) {
                        Task { await model.acceptInvite(row.id) }
                    }
                    .buttonStyle(.haloPrimary(.small))
                    Button(String(localized: "Decline", bundle: .module), role: .destructive) {
                        Task { await model.declineInvite(row.id) }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                dimensions[.leading]
            }
        }
        .padding(.vertical, HaloSpacing.xs)
        .accessibilityIdentifier("invite-\(row.name)")
    }
}

/// Bottom sheet listing all active chat-list warnings, status notices, and pending invitations.
struct RoomListNoticesSheet: View {
    @Bindable var model: RoomListViewModel

    private var showsOnlyInvites: Bool {
        model.actionError == nil
            && model.syncNotice == nil
            && !model.isFocusFiltering
            && !model.inviteRows.isEmpty
    }

    var body: some View {
        let notices = model.headerNotices
        VStack(spacing: 0) {
            HStack {
                if showsOnlyInvites {
                    Label(
                        String(localized: "\(model.inviteRows.count) Invitations", bundle: .module),
                        systemImage: "envelope.open.fill"
                    )
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                } else {
                    Label(
                        String(localized: "Notices", bundle: .module),
                        systemImage: "bell.badge"
                    )
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                }
                Spacer()
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.top, HaloSpacing.l)
            .padding(.bottom, HaloSpacing.m)

            Divider()

            if notices.isEmpty {
                EmptyState(
                    icon: "checkmark.circle",
                    title: String(localized: "All clear", bundle: .module)
                )
            } else {
                List {
                    if let error = model.actionError {
                        HStack(alignment: .top, spacing: HaloSpacing.s) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(HaloColor.danger)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                                Text("Warning", bundle: .module)
                                    .font(HaloTypography.headline)
                                    .foregroundStyle(HaloColor.textPrimary)
                                Text(error)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: HaloSpacing.s)
                            Button(String(localized: "Dismiss", bundle: .module)) {
                                model.dismissActionError()
                            }
                            .buttonStyle(.haloSecondary(.small))
                        }
                        .padding(.vertical, HaloSpacing.xxs)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                model.dismissActionError()
                            } label: {
                                Label(String(localized: "Dismiss", bundle: .module), systemImage: "xmark")
                            }
                        }
                    }

                    if let syncNotice = model.syncNotice {
                        let isWarning = syncNotice.icon != "arrow.triangle.2.circlepath"
                        HStack(alignment: .top, spacing: HaloSpacing.s) {
                            Image(systemName: syncNotice.icon)
                                .foregroundStyle(isWarning ? HaloColor.warning : HaloColor.textSecondary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                                Text("Connection", bundle: .module)
                                    .font(HaloTypography.headline)
                                    .foregroundStyle(HaloColor.textPrimary)
                                Text(syncNotice.text)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, HaloSpacing.xxs)
                        .accessibilityIdentifier("sync-notice-detail")
                    }

                    if model.isFocusFiltering, let chats = model.focusChats {
                        HStack(alignment: .top, spacing: HaloSpacing.s) {
                            Image(systemName: "moon.fill")
                                .foregroundStyle(HaloColor.accent)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                                Text("Focus", bundle: .module)
                                    .font(HaloTypography.headline)
                                    .foregroundStyle(HaloColor.textPrimary)
                                Text("Focus: showing \(chats.title.lowercased()) only", bundle: .module)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Button(String(localized: "Show all chats", bundle: .module)) {
                                    model.suspendFocusFilter()
                                }
                                .buttonStyle(.haloSecondary(.small))
                                .accessibilityIdentifier("focus-show-all")
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, HaloSpacing.xxs)
                    }

                    ForEach(model.inviteRows) { row in
                        RoomListInviteRow(row: row, model: model)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .presentationBackground(HaloColor.bgPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
#endif
