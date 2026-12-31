import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import PhotosUI
import SwiftUI

/// The room info page. Content and actions come from `RoomDetailsViewModel`; no logic here.
public struct RoomDetailsView: View {
    @State private var model: RoomDetailsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var inviteModel: RoomInviteViewModel?
    @State private var confirmingRemovePhoto = false
    @State private var confirmingBlockDirectPeer = false
    @State private var picked: PhotosPickerItem?
    @State private var showingPhotoPicker = false
    @State private var pendingModeration: PendingModeration?
    @State private var moderationReason = ""
    @State private var roleModel: RoomMemberRoleModel?

    private struct PendingModeration: Identifiable {
        let member: RoomMemberInfo
        let action: RoomModerationPolicy.Action
        var id: String { "\(member.userID)-\(action)" }
    }

    private let dashboard: RoomDashboardModel?
    private let onShowInChat: (@MainActor (EventID) -> Void)?
    @State private var tab: RoomDetailsTab
    private let onLeft: (@MainActor () -> Void)?
    private let onOpenSuccessor: (@MainActor (RoomID) -> Void)?
    private let onSearchInRoom: (@MainActor () -> Void)?
    private let onOpenBadges: (@MainActor () -> Void)?
    private let onOpenThreads: (@MainActor () -> Void)?
    private let onRenamed: @MainActor (String) -> Void
    private let profileSheet: (@MainActor (RoomMemberInfo, @escaping @MainActor () -> Void) -> AnyView?)?
    @State private var shownMember: RoomMemberInfo?
    @State private var reporting: ReportModel?

    /// `onLeft` runs after the user left the room (the caller pops the room and info pages from the stack).
    /// `onOpenSuccessor` opens or previews the replacement room when this room was upgraded.
    /// `onSearchInRoom` opens in-room message search for this room.
    /// `onOpenBadges` opens the room's Badges page, `onOpenThreads` its list of threads; nil hides the row.
    /// `dashboard` is what is still open in the chat; nil leaves the Dashboard tab out. `onShowInChat` goes to one of its messages.
    /// `onRenamed` runs when the user saves a new room name so the caller can update its navigation title at once.
    /// `profileSheet` builds the profile view for a tapped member (wired by the composition root so features don't import each other).
    public init(
        model: RoomDetailsViewModel,
        dashboard: RoomDashboardModel? = nil,
        tab: RoomDetailsTab = .info,
        profileSheet: (@MainActor (RoomMemberInfo, @escaping @MainActor () -> Void) -> AnyView?)? = nil,
        onRenamed: @escaping @MainActor (String) -> Void = { _ in },
        onOpenSuccessor: (@MainActor (RoomID) -> Void)? = nil,
        onSearchInRoom: (@MainActor () -> Void)? = nil,
        onOpenBadges: (@MainActor () -> Void)? = nil,
        onOpenThreads: (@MainActor () -> Void)? = nil,
        onShowInChat: (@MainActor (EventID) -> Void)? = nil,
        onLeft: (@MainActor () -> Void)? = nil
    ) {
        _model = State(initialValue: model)
        self.dashboard = dashboard
        _tab = State(initialValue: tab)
        self.onShowInChat = onShowInChat
        self.profileSheet = profileSheet
        self.onRenamed = onRenamed
        self.onOpenSuccessor = onOpenSuccessor
        self.onSearchInRoom = onSearchInRoom
        self.onOpenBadges = onOpenBadges
        self.onOpenThreads = onOpenThreads
        self.onLeft = onLeft
    }

    public var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 5))
            case .failed(let text):
                ErrorState(title: String(localized: "Couldn't load the chat", bundle: .module), message: text) {
                    Task { await model.load() }
                }
            case .loaded(let details, let members):
                if tab == .dashboard, let dashboard {
                    RoomDashboardView(dashboard: dashboard, details: model, names: RoomDashboardNames(members: members),
                                      showInChat: { onShowInChat?($0) }, openBadges: onOpenBadges)
                } else {
                    list(details, members)
                }
            }
        }
            .haloLoadingFade(model.content == .loading)
        .accessibilityIdentifier("roomDetailsPage")
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            if dashboard != nil {
                ToolbarItem(placement: .principal) {
                    Picker(String(localized: "Section", bundle: .module), selection: $tab) {
                        Text("Info", bundle: .module).tag(RoomDetailsTab.info)
                        Text("Dashboard", bundle: .module).tag(RoomDetailsTab.dashboard)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("roomDetailsTab")
                }
            }
        }
        // Also runs when a page pushed from here closes: what is shown then stays while it is read again.
        .task {
            await model.refresh()
            await model.loadRecentMedia()
        }
        .task { await model.joinRequests?.follow() }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }  // best-effort: an item the picker can't read is skipped
                await model.changePhoto(data)
            }
        }
        .onChange(of: model.hasLeft) { _, left in
            guard left else { return }
            try? model.backgrounds?.clear(model.room)  // best-effort: a leftover choice shows only if the person comes back
            if let onLeft {
                onLeft()
            } else {
                dismiss()
            }
        }
    }

    private func list(_ details: RoomDetails, _ members: [RoomMemberInfo]) -> some View {
        listBody(details, members)
            .refreshable { await model.refresh() }
            .haloTopFade(.grouped)
    }

    private func listBody(_ details: RoomDetails, _ members: [RoomMemberInfo]) -> some View {
        HaloGroupedList {
            // Floating Hero Header (no white card enclosure)
            Section {
                RoomDetailsHeroHeader(
                    title: details.name ?? String(localized: "Unnamed chat", bundle: .module),
                    topic: details.topic,
                    isEncrypted: details.isEncrypted,
                    memberCountText: model.memberCountText,
                    canEditDetails: details.canEditDetails,
                    hasAvatar: model.hasAvatar,
                    showingPhotoPicker: $showingPhotoPicker,
                    onRemovePhoto: { confirmingRemovePhoto = true }
                ) {
                    if let local = model.localAvatar {
                        AvatarCircle(name: details.name ?? "?", imageData: local, size: 76)
                    } else {
                        AvatarLoader(name: details.name ?? "?", ref: details.shownAvatar, size: 76) { await model.avatarData($0) }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: HaloSpacing.l, bottom: 0, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)

                RoomDetailsQuickActionStrip(
                    isMuted: details.notificationMode == .mute,
                    canInvite: details.canInvite,
                    canEditDetails: details.canEditDetails,
                    onSearch: onSearchInRoom,
                    onToggleMute: { Task { await model.toggleMute() } },
                    onInvite: { inviteModel = model.makeInviteModel() },
                    onEdit: { editing = true }
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: HaloSpacing.m, leading: HaloSpacing.l, bottom: HaloSpacing.m, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)
            }

            if let successor = details.successor {
                Section {
                    RoomUpgradedBanner(
                        reason: successor.reason,
                        onOpenSuccessor: onOpenSuccessor.map { action in { action(successor.roomID) } }
                    )
                }
            }

            if let requests = model.joinRequests, !requests.requests.isEmpty {
                Section {
                    NavigationLink {
                        RoomJoinRequestsView(model: requests)
                    } label: {
                        RoomDetailsRow(
                            systemImage: "person.crop.circle.badge.questionmark.fill", tone: .amber,
                            title: String(localized: "Requests to join", bundle: .module), value: requests.requests.count.formatted())
                    }
                    .accessibilityIdentifier("roomJoinRequests")
                }
            }

            // The Dashboard tab shows them when there is one.
            if dashboard == nil {
                Section {
                    NavigationLink {
                        RoomMediaGalleryView(model: model)
                    } label: {
                        RoomPhotosCard(photos: model.recentPhotos) { await model.galleryThumbnailData(for: $0, pixels: 400) }
                    }
                    .accessibilityIdentifier("roomMediaGallery")
                }
            }

            Section {
                // A menu around the row the others use: a picker lays its own value out beside the label and, in the narrow
                // panel, broke "Notifications" over two lines.
                Menu {
                    Picker(
                        String(localized: "Notifications", bundle: .module),
                        selection: Binding(
                            get: { details.notificationMode },
                            set: { mode in Task { await model.setNotificationMode(mode) } }
                        )
                    ) {
                        ForEach(RoomNotificationChoice.allCases, id: \.self) { Text($0.rowTitle).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack {
                        RoomDetailsRow(
                            systemImage: details.notificationMode == .mute ? "bell.slash.fill" : "bell.badge.fill",
                            tone: .rose,
                            title: String(localized: "Notifications", bundle: .module),
                            value: details.notificationMode.rowTitle
                        )
                        Image(systemName: "chevron.up.chevron.down").font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("roomNotificationMode")

                if let backgrounds = model.backgrounds {
                    NavigationLink {
                        RoomBackgroundPicker(store: backgrounds, room: model.room)
                    } label: {
                        RoomDetailsRow(
                            systemImage: "photo.artframe", tone: .teal,
                            title: String(localized: "Background", bundle: .module),
                            value: RoomBackgroundPicker.name(of: backgrounds.background(for: model.room))
                        )
                    }
                    .accessibilityIdentifier("roomBackground")

                    NavigationLink {
                        RoomMessageColorsPicker(store: backgrounds, room: model.room)
                    } label: {
                        RoomDetailsRow(
                            systemImage: "paintpalette.fill", tone: .blue,
                            title: String(localized: "Message colors", bundle: .module),
                            value: RoomMessageColorsPicker.name(of: backgrounds.bubbleTheme(for: model.room))
                        )
                    }
                    .accessibilityIdentifier("roomMessageColors")
                }

                if let onOpenThreads {
                    Button { onOpenThreads() } label: {
                        HStack {
                            RoomDetailsRow(systemImage: "bubble.left.and.text.bubble.right.fill", tone: .blue, title: String(localized: "Threads", bundle: .module))
                            Image(systemName: "chevron.forward").font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("roomThreads")
                }

                if let onOpenBadges {
                    Button { onOpenBadges() } label: {
                        HStack {
                            RoomDetailsRow(systemImage: "rosette", tone: .amber, title: String(localized: "Badges", bundle: .module))
                            Image(systemName: "chevron.forward").font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityIdentifier("roomBadges")
                }

                if let inviteURL = model.inviteLinkURL {
                    ShareLink(item: inviteURL) {
                        RoomDetailsRow(
                            systemImage: "link",
                            tone: .indigo,
                            title: String(localized: "Share invite link", bundle: .module)
                        )
                    }
                    .accessibilityIdentifier("roomInviteLink")
                }

                if model.canExportEncryptedRoom {
                    NavigationLink {
                        RoomEncryptedExportView(model: model)
                    } label: {
                        RoomDetailsRow(
                            systemImage: "lock.doc.fill",
                            tone: .indigo,
                            title: String(localized: "Export encrypted history", bundle: .module)
                        )
                    }
                    .accessibilityIdentifier("roomEncryptedExport")
                }

                if details.membership == .joined {
                    NavigationLink {
                        RoomOwnProfileView(model: model.makeOwnProfileModel())
                    } label: {
                        RoomDetailsRow(
                            systemImage: "person.crop.circle",
                            tone: .teal,
                            title: String(localized: "My profile in this chat", bundle: .module),
                            value: members.first(where: \.isMe)?.displayName
                        )
                    }
                    .accessibilityIdentifier("roomOwnProfile")
                }
            }

            RoomManageSection(model: model, onOpenSuccessor: onOpenSuccessor)

            Section(String(localized: "Members", bundle: .module)) {
                ForEach(members) { member in
                    memberRow(member)
                }
                if model.hasMoreMembers {
                    Button {
                        Task { await model.loadMoreMembers() }
                    } label: {
                        HStack {
                            Text(model.isLoadingMoreMembers ? String(localized: "Loading members…", bundle: .module) : String(localized: "Show more members", bundle: .module))
                            if model.isLoadingMoreMembers {
                                Spacer()
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(model.isLoadingMoreMembers)
                    .accessibilityIdentifier("roomMoreMembers")
                }
            }

            if !model.bannedMembers.isEmpty {
                Section(String(localized: "Banned", bundle: .module)) {
                    ForEach(model.bannedMembers) { banned in
                        bannedRow(banned)
                    }
                }
            }

            Section {
                if let peer = model.directPeer, model.canToggleDirectBlock {
                    Button(role: model.isDirectPeerBlocked ? nil : .destructive) {
                        if model.isDirectPeerBlocked {
                            Task { await model.toggleDirectPeerBlock() }
                        } else {
                            confirmingBlockDirectPeer = true
                        }
                    } label: {
                        HStack(spacing: HaloSpacing.m) {
                            FeatureIconBadge(
                                systemName: model.isDirectPeerBlocked ? "hand.raised.slash.fill" : "hand.raised.fill",
                                tone: .rose,
                                size: 28
                            )
                            Text(model.isDirectPeerBlocked ? String(localized: "Unblock \(peer.title)", bundle: .module) : String(localized: "Block \(peer.title)", bundle: .module))
                                .font(HaloTypography.body)
                                .foregroundStyle(model.isDirectPeerBlocked ? HaloColor.textPrimary : HaloColor.danger)
                            Spacer()
                            if model.isTogglingDirectBlock {
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(model.isTogglingDirectBlock)
                    .accessibilityIdentifier("roomDetailsBlockPeer")
                }
                if model.reportContext != nil {
                    Button(String(localized: "Report chat…", bundle: .module), role: .destructive) { reporting = model.makeReport() }
                        .accessibilityIdentifier("reportRoom")
                        .accessibilityLabel(String(localized: "Report chat", bundle: .module))
                }
                Button(role: .destructive) {
                    model.confirmsLeave = true
                } label: {
                    HStack {
                        Text(model.isLeaving ? String(localized: "Leaving chat…", bundle: .module) : String(localized: "Leave chat", bundle: .module))
                        if model.isLeaving {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(model.isLeaving)
                .accessibilityIdentifier("leaveRoom")
            } footer: {
                if let version = details.roomVersion {
                    Text("Room version \(version)", bundle: .module)
                        .accessibilityIdentifier("roomVersionFooter")
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.actionError {
                HaloBanner(
                    tone: .danger,
                    icon: "exclamationmark.triangle.fill",
                    message: error,
                    onDismiss: { model.dismissActionError() }
                )
                .accessibilityIdentifier("roomActionError")
            }
        }
        .haloFeedback(.failure, trigger: model.actionError)
        .contentMargins(.top, 0, for: .scrollContent)
        .photosPicker(isPresented: $showingPhotoPicker, selection: $picked, matching: .images)
        .sheet(item: $roleModel) { role in RoomMemberRoleSheet(model: role) }
        .sheet(item: $reporting) { report in RoomReportSheet(model: report) }
        .sheet(item: $shownMember) { member in
            if let view = profileSheet?(member, { shownMember = nil }) { view }
        }
        .alert(
            moderationAlertTitle,
            isPresented: Binding(get: { pendingModeration != nil }, set: { if !$0 { pendingModeration = nil; moderationReason = "" } }),
            presenting: pendingModeration
        ) { pending in
            TextField(String(localized: "Reason (optional)", bundle: .module), text: $moderationReason)
            Button(moderationConfirmLabel(pending), role: pending.action == .unban ? nil : .destructive) {
                let reason = moderationReason
                pendingModeration = nil
                moderationReason = ""
                Task {
                    switch pending.action {
                    case .remove: _ = await model.removeMember(pending.member, reason: reason)
                    case .ban: _ = await model.banMember(pending.member, reason: reason)
                    case .unban: _ = await model.unbanMember(pending.member, reason: reason)
                    }
                }
            }
            .accessibilityIdentifier("confirmModeration")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {
                pendingModeration = nil
                moderationReason = ""
            }
        } message: { pending in
            Text(moderationAlertMessage(pending))
        }
        .sheet(isPresented: $editing) {
            EditRoomSheet(
                initialName: details.name ?? "",
                initialTopic: details.topic ?? ""
            ) { name, topic in
                let saved = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if await model.saveDetails(name: name, topic: topic) {
                    onRenamed(saved)
                    return nil
                }
                return model.actionError
            }
        }
        .sheet(item: $inviteModel) { invite in
            RoomInviteSheet(model: invite)
        }
        .alert(String(localized: "Remove chat photo?", bundle: .module), isPresented: $confirmingRemovePhoto) {
            Button(String(localized: "Remove photo", bundle: .module), role: .destructive) {
                Task { await model.removePhoto() }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("This removes the photo for everyone in this chat.", bundle: .module)
        }
        .alert(
            String(localized: "Block \(model.directPeer?.title ?? "")?", bundle: .module),
            isPresented: $confirmingBlockDirectPeer
        ) {
            Button(String(localized: "Block", bundle: .module), role: .destructive) {
                Task { await model.toggleDirectPeerBlock() }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Their messages and invitations will be hidden everywhere until you unblock them.", bundle: .module)
        }
        .alert(String(localized: "Leave this chat?", bundle: .module), isPresented: $model.confirmsLeave) {
            Button(String(localized: "Leave", bundle: .module), role: .destructive) { Task { await model.leave() } }
            Button(String(localized: "Leave and forget", bundle: .module), role: .destructive) { Task { await model.leaveAndForget() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text(model.leavingStrandsRoom ? String(localized: "You are the only administrator. Nobody will be able to manage the chat after you leave.", bundle: .module) : String(localized: "You will stop receiving its messages.", bundle: .module))
        }
    }

    @ViewBuilder
    func memberRow(_ member: RoomMemberInfo) -> some View {
        let actions = model.moderationActions(for: member), roles = model.roleChoices(for: member)
        let roleLabel = RoomModerationPolicy.roleLabel(for: member)
        let isBusy = model.moderatingUserID == member.userID

        HStack(spacing: HaloSpacing.s) {
            if profileSheet != nil {
                Button { shownMember = member } label: {
                    memberIdentity(member, roleLabel: roleLabel)
                }
                .buttonStyle(.haloPressRow)
                .foregroundStyle(HaloColor.textPrimary)
            } else {
                memberIdentity(member, roleLabel: roleLabel)
                    .foregroundStyle(HaloColor.textPrimary)
            }

            if isBusy {
                ProgressView().controlSize(.small)
                    .accessibilityLabel(String(localized: "Updating membership", bundle: .module))
            } else if !actions.isEmpty || !roles.isEmpty {
                Menu {
                    if !roles.isEmpty {
                        Button { roleModel = model.makeRoleModel(for: member) } label: {
                            Label(String(localized: "Change role…", bundle: .module), systemImage: "person.badge.key")
                        }
                    }
                    if actions.canRemove {
                        Button(role: .destructive) {
                            moderationReason = ""
                            pendingModeration = PendingModeration(member: member, action: .remove)
                        } label: {
                            Label(member.isInvited ? String(localized: "Cancel invitation", bundle: .module) : String(localized: "Remove from chat", bundle: .module), systemImage: "person.badge.minus")
                        }
                    }
                    if actions.canBan {
                        Button(role: .destructive) {
                            moderationReason = ""
                            pendingModeration = PendingModeration(member: member, action: .ban)
                        } label: {
                            Label(String(localized: "Ban from chat", bundle: .module), systemImage: "hand.raised.slash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(model.moderatingUserID != nil)
                .accessibilityLabel(String(localized: "Moderate \(member.title)", bundle: .module))
                .accessibilityIdentifier("moderate-\(member.userID)")
            }
        }
        .contextMenu {
            if !roles.isEmpty {
                Button { roleModel = model.makeRoleModel(for: member) } label: {
                    Label(String(localized: "Change role…", bundle: .module), systemImage: "person.badge.key")
                }
            }
            if actions.canRemove {
                Button(role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .remove)
                } label: {
                    Label(member.isInvited ? String(localized: "Cancel invitation", bundle: .module) : String(localized: "Remove from chat", bundle: .module), systemImage: "person.badge.minus")
                }
            }
            if actions.canBan {
                Button(role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .ban)
                } label: {
                    Label(String(localized: "Ban from chat", bundle: .module), systemImage: "hand.raised.slash")
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if actions.canBan {
                Button(String(localized: "Ban", bundle: .module), role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .ban)
                }
            }
            if actions.canRemove {
                Button(member.isInvited ? String(localized: "Cancel", bundle: .module) : String(localized: "Remove", bundle: .module), role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .remove)
                }
                .tint(HaloColor.warning)
            }
        }
    }

    @ViewBuilder
    private func memberIdentity(_ member: RoomMemberInfo, roleLabel: String?) -> some View {
        MemberIdentityRow(member: member, roleLabel: roleLabel) { await model.avatarData($0) }
    }

    @ViewBuilder
    func bannedRow(_ member: RoomMemberInfo) -> some View {
        let actions = model.moderationActions(for: member)
        let isBusy = model.moderatingUserID == member.userID
        BannedMemberRow(
            member: member,
            canUnban: actions.canUnban,
            isBusy: isBusy,
            isDisabled: model.moderatingUserID != nil,
            loadAvatar: { await model.avatarData($0) },
            onUnban: {
                moderationReason = ""
                pendingModeration = PendingModeration(member: member, action: .unban)
            }
        )
    }

    private var moderationAlertTitle: String {
        guard let pending = pendingModeration else { return "" }
        switch pending.action {
        case .remove:
            return pending.member.isInvited ? String(localized: "Cancel invitation?", bundle: .module) : String(localized: "Remove \(pending.member.title)?", bundle: .module)
        case .ban:
            return String(localized: "Ban \(pending.member.title)?", bundle: .module)
        case .unban:
            return String(localized: "Unban \(pending.member.title)?", bundle: .module)
        }
    }

    private func moderationConfirmLabel(_ pending: PendingModeration) -> String {
        switch pending.action {
        case .remove: pending.member.isInvited ? String(localized: "Cancel invitation", bundle: .module) : String(localized: "Remove", bundle: .module)
        case .ban: String(localized: "Ban", bundle: .module)
        case .unban: String(localized: "Unban", bundle: .module)
        }
    }

    private func moderationAlertMessage(_ pending: PendingModeration) -> String {
        switch pending.action {
        case .remove:
            return pending.member.isInvited
                ? String(localized: "\(pending.member.title) will no longer be invited to this chat.", bundle: .module)
                : String(localized: "\(pending.member.title) will be removed from the chat and can rejoin only if invited or permitted.", bundle: .module)
        case .ban:
            return String(localized: "\(pending.member.title) will be removed and prevented from rejoining until unbanned.", bundle: .module)
        case .unban:
            return String(localized: "\(pending.member.title) will be allowed to rejoin this chat if invited or permitted.", bundle: .module)
        }
    }
}

/// Member identity row with AX5-adaptive role badge placement.
private struct MemberIdentityRow: View {
    let member: RoomMemberInfo
    let roleLabel: String?
    let loadAvatar: @MainActor (MediaRef) async -> Data?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: HaloSpacing.s) {
            AvatarLoader(name: member.title, ref: member.avatar, size: 34, load: loadAvatar)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(member.title)
                        .font(HaloTypography.body)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: HaloSpacing.xs) {
                        if member.isInvited {
                            Text("Invited", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                        }
                        if let roleLabel {
                            RoomMemberRoleBadge(label: roleLabel, powerLevel: member.powerLevel)
                        }
                    }
                }
                Spacer(minLength: 0)
            } else {
                Text(member.title)
                    .font(HaloTypography.body)
                    .lineLimit(1)
                if member.isInvited {
                    Text("Invited", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                }
                Spacer(minLength: HaloSpacing.xs)
                if let roleLabel {
                    RoomMemberRoleBadge(label: roleLabel, powerLevel: member.powerLevel)
                }
            }
        }
        .contentShape(.rect)
    }
}

/// Banned member row with AX5-adaptive Unban button placement.
private struct BannedMemberRow: View {
    let member: RoomMemberInfo
    let canUnban: Bool
    let isBusy: Bool
    let isDisabled: Bool
    let loadAvatar: @MainActor (MediaRef) async -> Data?
    let onUnban: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                identity
                trailingControl
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                identity
                Spacer(minLength: HaloSpacing.xs)
                trailingControl
            }
        }
    }

    private var identity: some View {
        HStack(spacing: HaloSpacing.s) {
            AvatarLoader(name: member.title, ref: member.avatar, size: 32, load: loadAvatar)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(member.title)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let reason = member.banReason, !reason.isEmpty {
                    Text(reason)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var trailingControl: some View {
        if isBusy {
            ProgressView().controlSize(.small)
                .accessibilityLabel(String(localized: "Unbanning", bundle: .module))
        } else if canUnban {
            Button(String(localized: "Unban", bundle: .module), action: onUnban)
                .buttonStyle(.haloSecondary(.small))
                .disabled(isDisabled)
                .accessibilityLabel(String(localized: "Unban \(member.title)", bundle: .module))
                .accessibilityIdentifier("unban-\(member.userID)")
        }
    }
}

struct AvatarLoader: View {
    let name: String
    let ref: MediaRef?
    let size: CGFloat
    let load: @MainActor (MediaRef) async -> Data?
    @State private var data: Data?

    var body: some View {
        AvatarCircle(name: name, imageData: data, size: size)
            .task(id: ref) {
                data = nil
                guard let ref else { return }
                data = await load(ref)
            }
    }
}
