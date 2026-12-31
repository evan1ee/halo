#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Horizontal Space switcher strip ("All Chats" + joined top-level Spaces + pending Space invites).
struct SpaceSwitcherStrip: View {
    @Bindable var model: RoomListViewModel
    let onOpenSpace: ((RoomID) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            if !model.invitedSpaces.isEmpty {
                ForEach(model.invitedSpaces) { space in
                    inviteCard(space)
                }
            }
            if !model.topLevelJoinedSpaces.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HaloSpacing.xs) {
                        spacePill(
                            title: String(localized: "All Chats", bundle: .module),
                            isSelected: model.selectedSpaceID == nil,
                            unread: nil
                        ) {
                            model.selectSpace(nil)
                        }
                        ForEach(model.topLevelJoinedSpaces) { space in
                            spacePill(
                                title: space.name,
                                isSelected: model.selectedSpaceID == space.id,
                                unread: model.spaceUnread[space.id]
                            ) {
                                model.selectSpace(space.id)
                            }
                        }
                        if let selectedID = model.selectedSpaceID, let onOpenSpace {
                            Button {
                                onOpenSpace(selectedID)
                            } label: {
                                Label(String(localized: "Explore", bundle: .module), systemImage: "safari")
                                    .font(HaloTypography.captionEmphasis)
                                    .padding(.horizontal, HaloSpacing.m)
                                    .padding(.vertical, HaloSpacing.xs)
                                    .background(HaloSurfaceFill(), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("space-explore")
                        }
                    }
                    .padding(.vertical, HaloSpacing.xxs)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: HaloSpacing.xs, leading: HaloSpacing.l, bottom: HaloSpacing.xs, trailing: HaloSpacing.l))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func spacePill(
        title: String,
        isSelected: Bool,
        unread: SpaceUnreadIndicator?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: HaloSpacing.xxs) {
                Text(title)
                    .font(HaloTypography.captionEmphasis)
                    .lineLimit(1)
                if let unread {
                    if unread.attentionCount > 0 {
                        Text(unread.attentionCount.formatted())
                            .font(HaloTypography.captionEmphasis)
                            .padding(.horizontal, HaloSpacing.xs)
                            .background(isSelected ? HaloColor.bgPrimary.opacity(0.25) : HaloColor.accent.opacity(0.18), in: Capsule())
                    } else if unread.hasQuietUnread {
                        Circle()
                            .fill(isSelected ? HaloColor.bgPrimary : HaloColor.textSecondary)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                }
            }
            .foregroundStyle(isSelected ? HaloColor.bgPrimary : HaloColor.textPrimary)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.xs)
            .background(isSelected ? AnyShapeStyle(HaloColor.accent) : AnyShapeStyle(HaloSurfaceFill()), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func inviteCard(_ space: SpaceSummary) -> some View {
        let busy = model.answeringSpaceInvites.contains(space.id)
        return HStack(spacing: HaloSpacing.s) {
            FeatureIconBadge(systemName: "square.grid.2x2.fill", tone: .indigo, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(space.name)
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(1)
                Text("Space invitation", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            Spacer(minLength: HaloSpacing.xs)
            Button(String(localized: "Join", bundle: .module)) {
                Task { await model.acceptSpaceInvite(space.id) }
            }
            .buttonStyle(.haloPrimary)
            .controlSize(.small)
            .disabled(busy)
            Button(String(localized: "Decline", bundle: .module)) {
                Task { await model.declineSpaceInvite(space.id) }
            }
            .buttonStyle(.haloSecondary)
            .controlSize(.small)
            .disabled(busy)
        }
        .padding(HaloSpacing.s)
        .background(HaloSurfaceFill(), in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
    }
}
#endif
