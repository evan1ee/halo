#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Which chats stand as large faces above the sidebar's list, and which stay rows.
enum SidebarFaces {
    static let columns = 3
    /// Two rows of faces; more would push the chats with something new off a small window.
    static let limit = 6
    static let avatarSize: CGFloat = 60

    /// The first favourites become faces and leave the list, so no chat shows twice. A filter or a search lists rows only:
    /// there the person is looking for a chat by what it says.
    static func split(
        _ rows: [RoomListViewModel.Row], isSidebar: Bool, isSearching: Bool, filter: RoomListFilter
    ) -> (faces: [RoomListViewModel.Row], rows: [RoomListViewModel.Row]) {
        guard isSidebar, !isSearching, filter == .all else { return ([], rows) }
        let faces = Array(rows.filter { $0.isFavourite && !$0.isInvite }.prefix(limit))
        let ids = Set(faces.map(\.id))
        return (faces, rows.filter { !ids.contains($0.id) })
    }
}

/// One favourite: its picture, what is new in it, and its name.
struct SidebarFace<Avatar: View>: View {
    let row: RoomListViewModel.Row
    let isOpen: Bool
    let indicator: UnreadIndicator.Style
    let hasFailed: Bool
    @ViewBuilder let avatar: Avatar
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: HaloSpacing.s - 2) {
            avatar
                .overlay(alignment: .topTrailing) {
                    if hasFailed {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(HaloColor.onAccent, HaloColor.danger)
                    } else {
                        UnreadIndicator(indicator)
                    }
                }
            Text(row.name)
                .font(isOpen || row.hasUnread ? HaloTypography.captionEmphasis : HaloTypography.caption)
                .foregroundStyle(HaloColor.textPrimary)
                .lineLimit(1)
        }
        .padding(.vertical, HaloSpacing.s)
        .padding(.horizontal, HaloSpacing.xs)
        .frame(maxWidth: .infinity)
        .background(isOpen ? HaloColor.paperOwnCard : (isHovered ? HaloColor.paperCard : .clear), in: .rect(cornerRadius: 18, style: .continuous))
        .contentShape(.rect(cornerRadius: 18, style: .continuous))
        .onHover { isHovered = $0 }
    }
}
#endif
