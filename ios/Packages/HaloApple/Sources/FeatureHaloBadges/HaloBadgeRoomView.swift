#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A room's Badges page, opened from Room info: awards waiting for the person's answer, their collection in this room, and for
/// admins the way into management.
public struct HaloBadgeRoomView: View {
    @Bindable var model: HaloBadgeRoomViewModel

    public init(model: HaloBadgeRoomViewModel) { self.model = model }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Fewer, wider columns at accessibility text sizes, so medals and names never crowd.
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 160 : 104), spacing: HaloSpacing.m)]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.xl) {
                switch model.content {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity).padding(.top, HaloSpacing.xxl)
                case .failed(let message):
                    EmptyState(icon: "rosette", title: String(localized: "Badges aren't available", bundle: .module), message: message)
                case .loaded:
                    loaded
                }
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgPrimary)
        .navigationTitle(Text("Badges", bundle: .module))
        .toolbar {
            if model.isAdmin {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { HaloBadgeManageView(model: model) } label: {
                        Label { Text("Manage", bundle: .module) } icon: { Image(systemName: "slider.horizontal.3") }
                    }
                    .accessibilityIdentifier("badge-manage")
                }
            }
        }
        .task { await model.run() }
    }

    @ViewBuilder private var loaded: some View {
        if !model.pending.isEmpty {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                sectionTitle(Text("Waiting for you", bundle: .module))
                ForEach(model.pending) { grant in
                    NavigationLink { HaloBadgePendingView(model: model, grantID: grant.id) } label: { HaloBadgePendingRow(grant: grant, issuerName: model.name(of: grant.issuer)) }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("badge-pending-\(grant.awardID)")
                }
            }
        }

        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle(Text("Your badges in \(model.roomName ?? String(localized: "this room", bundle: .module))", bundle: .module))
                if model.shelf.count > 0 {
                    Text(verbatim: "\(model.shelf.count)").font(HaloTypography.meta.monospacedDigit()).foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                }
                Spacer()
                if model.heldBadges.count > 1 || model.badgeFilter != nil { HaloBadgeShelfMenu(model: model) }
            }
            if model.shelf.current.isEmpty {
                Group {
                    if model.isAdmin {
                        Text("No badges yet. Create one and recognize someone in this room.", bundle: .module)
                    } else {
                        Text("No badges yet. Room admins award them for what matters here.", bundle: .module)
                    }
                }
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(HaloSpacing.l)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
            } else {
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    ForEach(model.shelf.current) { grant in
                        NavigationLink { HaloBadgeDetailView(model: model, grantID: grant.id) } label: {
                            HaloBadgeTile(grant: grant, welcome: grant.id == model.recentlyCollected) { model.recentlyCollected = nil }
                        }
                            .buttonStyle(.haloPress)
                            .accessibilityIdentifier("badge-tile-\(grant.badgeID)")
                    }
                }
            }
        }

        if !model.shelf.pastMembership.isEmpty {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                sectionTitle(Text("From before you left", bundle: .module))
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    ForEach(model.shelf.pastMembership) { grant in
                        HaloBadgeTile(grant: grant, treatment: .muted, isInteractive: false)
                    }
                }
            }
        }

        if model.canOfferSetUp {
            HaloBadgeSetUpCard(model: model)
        }
    }

    private func sectionTitle(_ text: Text) -> some View {
        text.font(HaloTypography.headline).foregroundStyle(HaloColor.textPrimary)
    }
}

/// Sort and filter for the collection.
struct HaloBadgeShelfMenu: View {
    @Bindable var model: HaloBadgeRoomViewModel

    var body: some View {
        Menu {
            Picker(selection: $model.sort) {
                Text("Newest first", bundle: .module).tag(HaloBadgeSort.newest)
                Text("Oldest first", bundle: .module).tag(HaloBadgeSort.oldest)
            } label: { Text("Sort", bundle: .module) }
            Picker(selection: $model.badgeFilter) {
                Text("All badges", bundle: .module).tag(String?.none)
                ForEach(model.heldBadges) { record in Text(record.name).tag(String?.some(record.badgeID)) }
            } label: { Text("Show", bundle: .module) }
        } label: {
            Image(systemName: model.badgeFilter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .font(HaloTypography.headline)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text("Sort and filter", bundle: .module))
        .accessibilityIdentifier("badge-shelf-menu")
    }
}

/// An award waiting for the person's answer, as a row on the Badges page.
struct HaloBadgePendingRow: View {
    let grant: HaloBadgeGrant
    let issuerName: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Large text: medal and button over the words, so the badge's name keeps the full width.
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    HStack { HaloBadgeArt(definition: grant.definition.definition, size: 48); Spacer(minLength: 0); openLabel }
                    words
                }
            } else {
                HStack(spacing: HaloSpacing.m) {
                    HaloBadgeArt(definition: grant.definition.definition, size: 48)
                    words
                    Spacer(minLength: 0)
                    openLabel
                }
            }
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
        .accessibilityElement(children: .combine)
    }
}

extension HaloBadgePendingRow {
    private var words: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            Text(grant.name).font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.textPrimary)
            Text("From \(issuerName)", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private var openLabel: some View {
        Text("Open", bundle: .module)
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.onAccent)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.xs)
            .background(HaloColor.accent, in: Capsule())
    }
}

/// "Set up Badges": offered to the room's creator while moderators could still award; after it only admins can.
struct HaloBadgeSetUpCard: View {
    let model: HaloBadgeRoomViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Label { Text("Only admins should award badges", bundle: .module) } icon: { Image(systemName: "lock.shield") }
                .font(HaloTypography.bodyEmphasis)
            Text("Right now moderators can create and award badges too. Set up badges so only room admins can.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
            Button {
                Task { await model.setUp() }
            } label: {
                Text("Set Up Badges", bundle: .module)
            }
            .buttonStyle(.haloPrimary)
            .disabled(model.isWorking)
            .accessibilityIdentifier("badge-set-up")
            HaloBadgeErrorLine(message: model.actionError)
        }
        .padding(HaloSpacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
    }
}
#endif
