#if canImport(SwiftUI)
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A member's accepted badges in this room, for their profile in the room. Shows nothing when they have none.
public struct HaloBadgeMemberStrip: View {
    let model: HaloBadgeRoomViewModel
    let user: UserID

    public init(model: HaloBadgeRoomViewModel, user: UserID) {
        self.model = model
        self.user = user
    }

    public var body: some View {
        let shelf = model.shelf(of: user)
        Group {
            if !shelf.current.isEmpty {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text("Badges in this chat", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: HaloSpacing.m) {
                            ForEach(shelf.current) { grant in
                                NavigationLink { HaloBadgeDetailView(model: model, grantID: grant.id) } label: {
                                    VStack(spacing: HaloSpacing.xs) {
                                        HaloBadgeArt(definition: grant.definition.definition, size: 52)
                                        Text(grant.name).font(HaloTypography.caption).foregroundStyle(HaloColor.textPrimary).lineLimit(1)
                                    }
                                    .frame(width: 72)
                                }
                                .buttonStyle(.haloPress)
                                .accessibilityLabel(HaloBadgeAccessibility.label(name: grant.name, template: grant.definition.definition.artwork.frame,
                                                                                 awardedBy: model.name(of: grant.issuer), on: grant.issuedDate))
                            }
                        }
                    }
                }
            }
        }
        .task { if model.content == .loading { await model.load() } }
    }
}
#endif
