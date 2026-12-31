#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
#if canImport(PhotosUI)
import PhotosUI
#endif
import SwiftUI

/// Displays a Matrix Space's description, sub-spaces, and child rooms with join/preview navigation and management actions.
public struct SpaceHomeView: View {
    @Bindable var model: SpaceHomeViewModel
    private let onOpenRoom: (RoomID) -> Void
    private let onPreviewRoom: (String) -> Void
    private let onOpenSubSpace: (RoomID) -> Void
    private let onLeft: () -> Void
    @State private var confirmingLeave = false
    @State private var showingEditDetails = false
    @State private var editName = ""
    @State private var editTopic = ""
    @State private var showingInvite = false
    @State private var inviteUserID = ""
    @State private var showingAddRoom = false
    @State private var addAsSuggested = false
    #if canImport(PhotosUI)
    @State private var selectedPhoto: PhotosPickerItem?
    #endif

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
        HaloGroupedList {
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
        .toolbar {
            if model.canEditInfo || model.canInvite || model.canManageChildren {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if model.canEditInfo {
                            Button {
                                editName = model.summary?.name ?? ""
                                editTopic = model.summary?.topic ?? ""
                                showingEditDetails = true
                            } label: {
                                Label(String(localized: "Edit details", bundle: .module), systemImage: "pencil")
                            }
                        }
                        if model.canInvite {
                            Button {
                                inviteUserID = ""
                                showingInvite = true
                            } label: {
                                Label(String(localized: "Invite member", bundle: .module), systemImage: "person.badge.plus")
                            }
                        }
                        if model.canManageChildren {
                            Button {
                                addAsSuggested = false
                                showingAddRoom = true
                            } label: {
                                Label(String(localized: "Add room", bundle: .module), systemImage: "plus.bubble")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(String(localized: "Manage space", bundle: .module))
                    .accessibilityIdentifier("manage-space-menu")
                }
            }
        }
        .sheet(isPresented: $showingEditDetails) {
            editDetailsSheet
        }
        .sheet(isPresented: $showingInvite) {
            inviteSheet
        }
        .sheet(isPresented: $showingAddRoom) {
            addRoomSheet
        }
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
        .contextMenu {
            if model.canManageChildren {
                Button {
                    Task { await model.toggleSuggested(item) }
                } label: {
                    Label(
                        item.isSuggested
                            ? String(localized: "Remove suggested", bundle: .module)
                            : String(localized: "Mark as suggested", bundle: .module),
                        systemImage: item.isSuggested ? "star.slash" : "star"
                    )
                }
                Button(role: .destructive) {
                    Task { await model.removeChild(item) }
                } label: {
                    Label(String(localized: "Remove from space", bundle: .module), systemImage: "trash")
                }
            }
        }
    }

    private var editDetailsSheet: some View {
        NavigationStack {
            HaloGroupedForm {
                if model.canEditName {
                    TextField(String(localized: "Space name", bundle: .module), text: $editName)
                }
                if model.canEditTopic {
                    TextField(String(localized: "Description", bundle: .module), text: $editTopic, axis: .vertical)
                        .lineLimit(2...4)
                }
                #if canImport(PhotosUI)
                if model.canEditAvatar {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(String(localized: "Change space photo", bundle: .module), systemImage: "photo")
                    }
                    .onChange(of: selectedPhoto) { _, newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self) {  // best-effort: picker cancellation or unsupported format leaves avatar unchanged
                                _ = await model.uploadAvatar(data)
                            }
                            selectedPhoto = nil
                        }
                    }
                }
                #endif
            }
            .navigationTitle(String(localized: "Edit space", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { showingEditDetails = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save", bundle: .module)) {
                        Task {
                            if await model.saveDetails(name: editName, topic: editTopic) {
                                showingEditDetails = false
                            }
                        }
                    }
                    .disabled(model.isMutating)
                }
            }
        }
    }

    private var inviteSheet: some View {
        NavigationStack {
            HaloGroupedForm {
                TextField(String(localized: "@user:example.org", bundle: .module), text: $inviteUserID)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
            }
            .navigationTitle(String(localized: "Invite member", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { showingInvite = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Invite", bundle: .module)) {
                        Task {
                            if await model.inviteMember(inviteUserID) {
                                showingInvite = false
                            }
                        }
                    }
                    .disabled(inviteUserID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isMutating)
                }
            }
        }
    }

    private var addRoomSheet: some View {
        NavigationStack {
            HaloGroupedList {
                Section {
                    Toggle(String(localized: "Mark as suggested", bundle: .module), isOn: $addAsSuggested)
                }
                Section(String(localized: "Your rooms", bundle: .module)) {
                    if model.addableRooms.isEmpty {
                        Text("All joined rooms are already in this space.", bundle: .module)
                            .font(HaloTypography.subheadline)
                            .foregroundStyle(HaloColor.textSecondary)
                    } else {
                        ForEach(model.addableRooms) { room in
                            Button {
                                Task {
                                    if await model.addRoom(room.id, suggested: addAsSuggested) {
                                        showingAddRoom = false
                                    }
                                }
                            } label: {
                                Text(room.name)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textPrimary)
                            }
                            .disabled(model.isMutating)
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "Add room", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { showingAddRoom = false }
                }
            }
        }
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
