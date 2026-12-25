#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// The Badge Collection: the person's badges from every chat, grouped by chat. A badge or a waiting award opens that chat's
/// Badges page, where it can be looked at and answered.
public struct HaloBadgeCollectionView: View {
    let model: HaloBadgeCollectionViewModel
    let openRoom: @MainActor (RoomID) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(model: HaloBadgeCollectionViewModel, openRoom: @escaping @MainActor (RoomID) -> Void) {
        self.model = model
        self.openRoom = openRoom
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 160 : 104), spacing: HaloSpacing.m)]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.xl) {
                ForEach(model.sections) { section($0) }
                if model.isLoading {
                    LoadingState(.grid(columns: 3, count: 6))
                } else if model.sections.isEmpty && model.unreadableRooms == 0 {
                    EmptyState(icon: "rosette", title: String(localized: "No badges yet", bundle: .module),
                               message: String(localized: "Badges you're awarded in any chat show up here.", bundle: .module))
                }
                if model.unreadableRooms > 0 {
                    ErrorState(
                        layout: .inline,
                        title: String(localized: "Some badges couldn't be loaded", bundle: .module),
                        message: String(localized: "Check your connection and try again.", bundle: .module)
                    ) {
                        Task { await model.load() }
                    }
                }
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgPrimary)
        .refreshable { await model.load() }
        .haloGlassHeader(Text("Badges", bundle: .module), surface: .bgPrimary)
        .task { await model.load() }
        .accessibilityIdentifier("badge-collection")
    }

    private func section(_ section: HaloBadgeCollectionViewModel.Section) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Button { openRoom(section.id) } label: {
                HStack(spacing: HaloSpacing.xs) {
                    Text(section.room.name).font(HaloTypography.headline).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right").font(HaloTypography.captionEmphasis).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .foregroundStyle(HaloColor.textPrimary)
                .frame(minHeight: 44)
            }
            .accessibilityAddTraits(.isHeader)
            ForEach(section.pending) { grant in
                Button { openRoom(section.id) } label: { HaloBadgePendingRow(grant: grant, issuerName: model.issuerName(grant)) }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("badge-collection-pending-\(grant.awardID)")
            }
            if !section.collected.isEmpty {
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    ForEach(section.collected) { grant in
                        Button { openRoom(section.id) } label: { HaloBadgeTile(grant: grant) }
                            .buttonStyle(.haloPress)
                            .accessibilityIdentifier("badge-collection-tile-\(grant.badgeID)")
                    }
                }
            }
        }
    }
}
#endif
