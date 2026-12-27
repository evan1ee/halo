#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Displays a Matrix Space's description, sub-spaces, and child rooms with join/preview navigation.
public struct SpaceHomeView: View {
    @Bindable var model: SpaceHomeViewModel
    private let onOpenRoom: (RoomID) -> Void
    private let onPreviewRoom: (String) -> Void
    private let onOpenSubSpace: (RoomID) -> Void
    private let onLeft: () -> Void
    @State private var confirmingLeave = false

    public init(
        model: SpaceHomeViewModel,
        onOpenRoom: @escaping (RoomID) -> Void,
        onPreviewRoom: @escaping (String) -> Void,
        onOpenSubSpace: @escaping (RoomID) -> Void,
        onLeft: @escaping () -> Void = {}
    ) {
        self.model = model
        self.onOpenRoom = onOpenRoom
        self.onPreviewRoom = onPreviewRoom
        self.onOpenSubSpace = onOpenSubSpace
        self.onLeft = onLeft
    }

    public var body: some View {
        List {
            if let topic = model.summary?.topic, !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section {
                    Text(topic)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }

            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.danger)
                }
            }

            if model.isLoading && model.items.isEmpty {
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding(.vertical, HaloSpacing.l)
                }
            } else {
                if !model.subSpaces.isEmpty {
                    Section(String(localized: "Sub-spaces", bundle: .module)) {
                        ForEach(model.subSpaces) { item in
                            hierarchyRow(item)
                        }
                    }
                }
                if !model.childRooms.isEmpty {
                    Section(String(localized: "Rooms", bundle: .module)) {
                        ForEach(model.childRooms) { item in
                            hierarchyRow(item)
                        }
                    }
                }
                if model.items.isEmpty && model.errorMessage == nil {
                    Section {
                        Text("This space doesn't list any rooms yet.", bundle: .module)
                            .font(HaloTypography.subheadline)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                }
                if model.canLoadMore {
                    Section {
                        Button {
                            Task { await model.loadMore() }
                        } label: {
                            HStack {
                                Spacer()
                                if model.isLoadingMore {
                                    ProgressView()
                                } else {
                                    Text("Load more", bundle: .module)
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmingLeave = true
                } label: {
                    Text("Leave space", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .disabled(model.isLeaving)
                .accessibilityIdentifier("leave-space")
            }
        }
        .navigationTitle(model.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .refreshable { await model.refresh() }
        .task { await model.load() }
        .alert(String(localized: "Leave this space?", bundle: .module), isPresented: $confirmingLeave) {
            Button(String(localized: "Leave", bundle: .module), role: .destructive) {
                Task {
                    if await model.leaveSpace() { onLeft() }
                }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("You stay in the rooms inside this space unless you leave them separately.", bundle: .module)
        }
    }

    @ViewBuilder
    private func hierarchyRow(_ item: SpaceHierarchyItem) -> some View {
        Button {
            if item.isSpace {
                onOpenSubSpace(item.id)
            } else if item.membership == .joined {
                onOpenRoom(item.id)
            } else {
                onPreviewRoom(item.canonicalAlias ?? item.id.rawValue)
            }
        } label: {
            HStack(alignment: .top, spacing: HaloSpacing.m) {
                FeatureIconBadge(
                    systemName: item.isSpace ? "square.grid.2x2.fill" : "bubble.left.and.bubble.right.fill",
                    tone: item.isSpace ? .indigo : .blue,
                    size: 36
                )
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    HStack(spacing: HaloSpacing.xs) {
                        Text(item.name)
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                        if item.isSuggested {
                            HaloStatusPill(String(localized: "Suggested", bundle: .module), tone: .teal)
                        }
                    }
                    if let topic = item.topic, !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(topic)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                            .lineLimit(2)
                    }
                    HStack(spacing: HaloSpacing.s) {
                        Text("\(item.memberCount) members", bundle: .module)
                        Text(joinRuleLabel(item.joinRule))
                    }
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                }
                Spacer(minLength: HaloSpacing.s)
                Text(actionLabel(item))
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(item.membership == .joined ? HaloColor.textSecondary : HaloColor.accent)
            }
            .padding(.vertical, HaloSpacing.xxs)
        }
        .buttonStyle(.plain)
    }

    private func actionLabel(_ item: SpaceHierarchyItem) -> String {
        if item.isSpace { return String(localized: "Browse", bundle: .module) }
        switch item.membership {
        case .joined: return String(localized: "Open", bundle: .module)
        case .knocked: return String(localized: "Pending", bundle: .module)
        default: return String(localized: "Preview", bundle: .module)
        }
    }

    private func joinRuleLabel(_ rule: SpaceJoinRule) -> String {
        switch rule {
        case .public: String(localized: "Public", bundle: .module)
        case .knock: String(localized: "Ask to join", bundle: .module)
        case .invite: String(localized: "Invite only", bundle: .module)
        case .restricted: String(localized: "Space members", bundle: .module)
        case .knockRestricted: String(localized: "Space members or ask", bundle: .module)
        case .private: String(localized: "Private", bundle: .module)
        case .unknown: String(localized: "Unknown access", bundle: .module)
        }
    }
}
#endif
