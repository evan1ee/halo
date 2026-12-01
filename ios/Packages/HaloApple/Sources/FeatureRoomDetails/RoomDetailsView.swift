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
    @State private var inviting = false
    @State private var draftName = ""
    @State private var draftTopic = ""
    @State private var inviteText = ""
    @State private var picked: PhotosPickerItem?
    @State private var pendingModeration: PendingModeration?
    @State private var moderationReason = ""

    private struct PendingModeration: Identifiable {
        let member: RoomMemberInfo
        let action: RoomModerationPolicy.Action
        var id: String { "\(member.userID)-\(action)" }
    }

    private let onLeft: (@MainActor () -> Void)?
    private let onOpenSuccessor: (@MainActor (RoomID) -> Void)?
    private let onSearchInRoom: (@MainActor () -> Void)?
    private let onRenamed: @MainActor (String) -> Void
    private let profileSheet: (@MainActor (RoomMemberInfo, @escaping @MainActor () -> Void) -> AnyView?)?
    @State private var shownMember: RoomMemberInfo?
    @State private var reporting: ReportModel?

    /// `onLeft` runs after the user left the room (the caller pops the room and info pages from the stack).
    /// `onOpenSuccessor` opens or previews the replacement room when this room was upgraded (GA-23, M20-8).
    /// `onSearchInRoom` opens in-room message search for this room (M20-11).
    /// `onRenamed` runs when the user saves a new room name so the caller can update its navigation title at once.
    /// `profileSheet` builds the profile view for a tapped member (wired by the composition root so features don't import each other).
    public init(
        model: RoomDetailsViewModel,
        profileSheet: (@MainActor (RoomMemberInfo, @escaping @MainActor () -> Void) -> AnyView?)? = nil,
        onRenamed: @escaping @MainActor (String) -> Void = { _ in },
        onOpenSuccessor: (@MainActor (RoomID) -> Void)? = nil,
        onSearchInRoom: (@MainActor () -> Void)? = nil,
        onLeft: (@MainActor () -> Void)? = nil
    ) {
        _model = State(initialValue: model)
        self.profileSheet = profileSheet
        self.onRenamed = onRenamed
        self.onOpenSuccessor = onOpenSuccessor
        self.onSearchInRoom = onSearchInRoom
        self.onLeft = onLeft
    }

    public var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 5))
            case .failed(let text):
                ErrorState(title: String(localized: "Couldn't load the room", bundle: .module), message: text) {
                    Task { await model.load() }
                }
            case .loaded(let details, let members): list(details, members)
            }
        }
        .accessibilityIdentifier("roomDetailsPage")
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.load() }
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
            .scrollEdgeEffectHidden(true, for: .top)
    }

    private func listBody(_ details: RoomDetails, _ members: [RoomMemberInfo]) -> some View {
        List {
            Section {
                VStack(spacing: 8) {
                    if let local = model.localAvatar {
                        AvatarCircle(name: details.name ?? "?", imageData: local, size: 80)
                    } else {
                        AvatarLoader(name: details.name ?? "?", ref: details.avatar, size: 80) { await model.avatarData($0) }
                    }
                    Text(details.name ?? String(localized: "Unnamed room", bundle: .module)).font(.title3.bold()).multilineTextAlignment(.center)
                    if let topic = details.topic, !topic.isEmpty {
                        Text(topic).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                Label(details.isEncrypted ? String(localized: "Encrypted", bundle: .module) : String(localized: "Not encrypted", bundle: .module), systemImage: details.isEncrypted ? "lock.fill" : "lock.open")
                Label(model.memberCountText, systemImage: "person.2")
            }
            if let successor = details.successor {
                Section(String(localized: "Upgraded room", bundle: .module)) {
                    Text(successor.reason ?? String(localized: "This room has been replaced by a newer version.", bundle: .module))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let onOpenSuccessor {
                        Button {
                            onOpenSuccessor(successor.roomID)
                        } label: {
                            Label(String(localized: "Go to new room", bundle: .module), systemImage: "arrow.up.circle.fill")
                        }
                        .accessibilityIdentifier("roomDetailsOpenSuccessor")
                    }
                }
            }
            if details.canEditDetails || details.canInvite {
                Section {
                    if details.canEditDetails {
                        let photoLabel = model.hasAvatar ? String(localized: "Change photo", bundle: .module) : String(localized: "Choose photo", bundle: .module)
                        Button { draftName = details.name ?? ""; draftTopic = details.topic ?? ""; editing = true } label: {
                            Label(String(localized: "Edit name and topic", bundle: .module), systemImage: "pencil")
                        }
                        .accessibilityIdentifier("editRoom")
                        PhotosPicker(selection: $picked, matching: .images) {
                            Label(photoLabel, systemImage: "photo")
                        }
                        .accessibilityIdentifier("changeRoomPhoto")
                        if model.hasAvatar {
                            Button(role: .destructive) { Task { await model.removePhoto() } } label: {
                                Label(String(localized: "Remove photo", bundle: .module), systemImage: "trash")
                            }
                            .accessibilityIdentifier("removeRoomPhoto")
                        }
                    }
                    if details.canInvite {
                        Button { inviteText = ""; inviting = true } label: {
                            Label(String(localized: "Invite someone", bundle: .module), systemImage: "person.badge.plus")
                        }
                        .accessibilityIdentifier("inviteToRoom")
                    }
                }
            }
            Section(String(localized: "Notifications", bundle: .module)) {
                Picker(String(localized: "Notify me for", bundle: .module), selection: Binding(get: { details.notificationMode }, set: { mode in Task { await model.setNotificationMode(mode) } })) {
                    Text("All messages", bundle: .module).tag(RoomNotificationChoice.allMessages)
                    Text("Mentions and keywords", bundle: .module).tag(RoomNotificationChoice.mentionsAndKeywords)
                    Text("Mute", bundle: .module).tag(RoomNotificationChoice.mute)
                }
                .accessibilityIdentifier("roomNotificationMode")
            }
            Section(String(localized: "Media & Files", bundle: .module)) {
                if let onSearchInRoom {
                    Button(action: onSearchInRoom) {
                        Label(String(localized: "Search in chat", bundle: .module), systemImage: "magnifyingglass")
                    }
                    .accessibilityIdentifier("roomDetailsSearch")
                }
                NavigationLink {
                    RoomMediaGalleryView(model: model)
                } label: {
                    Label(String(localized: "Photos, videos & files", bundle: .module), systemImage: "photo.on.rectangle.angled")
                }
                .accessibilityIdentifier("roomMediaGallery")
                if model.canExportEncryptedRoom {
                    NavigationLink {
                        RoomEncryptedExportView(model: model)
                    } label: {
                        Label(String(localized: "Export encrypted history", bundle: .module), systemImage: "lock.doc")
                    }
                    .accessibilityIdentifier("roomEncryptedExport")
                }
            }
            Section(String(localized: "Members", bundle: .module)) {
                ForEach(members) { member in
                    memberRow(member)
                }
                if model.hasMoreMembers {
                    Button(String(localized: "Show more members", bundle: .module)) { Task { await model.loadMoreMembers() } }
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
            if let error = model.actionError {
                Section {
                    HStack(spacing: HaloSpacing.s) {
                        Text(error).foregroundStyle(HaloColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("roomActionError")
                        Spacer()
                        Button { model.dismissActionError() } label: { Image(systemName: "xmark").font(HaloTypography.caption.weight(.semibold)) }
                            .buttonStyle(.plain)
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityLabel(String(localized: "Dismiss", bundle: .module))
                    }
                }
            }
            Section {
                if model.reportContext != nil {
                    Button(String(localized: "Report room…", bundle: .module), role: .destructive) { reporting = model.makeReport() }
                        .accessibilityIdentifier("reportRoom")
                        .accessibilityLabel(String(localized: "Report room", bundle: .module))
                }
                Button(String(localized: "Leave room", bundle: .module), role: .destructive) { model.confirmsLeave = true }.accessibilityIdentifier("leaveRoom")
            }
        }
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
        .alert(String(localized: "Edit room", bundle: .module), isPresented: $editing) {
            TextField(String(localized: "Name", bundle: .module), text: $draftName)
            TextField(String(localized: "Topic", bundle: .module), text: $draftTopic)
            Button(String(localized: "Save", bundle: .module)) {
                let saved = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { if await model.saveDetails(name: draftName, topic: draftTopic) { onRenamed(saved) } }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
        .alert(String(localized: "Invite someone", bundle: .module), isPresented: $inviting) {
            TextField(String(localized: "@name:server", bundle: .module), text: $inviteText)
            Button(String(localized: "Invite", bundle: .module)) { Task { _ = await model.invite(inviteText) } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
        .alert(String(localized: "Leave this room?", bundle: .module), isPresented: $model.confirmsLeave) {
            Button(String(localized: "Leave", bundle: .module), role: .destructive) { Task { await model.leave() } }
            Button(String(localized: "Leave and forget", bundle: .module), role: .destructive) { Task { await model.leaveAndForget() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text(model.leavingStrandsRoom ? String(localized: "You are the only administrator. Nobody will be able to manage the room after you leave.", bundle: .module) : String(localized: "You will stop receiving its messages.", bundle: .module))
        }
    }

    @ViewBuilder
    func memberRow(_ member: RoomMemberInfo) -> some View {
        let actions = model.moderationActions(for: member)
        let roleLabel = RoomModerationPolicy.roleLabel(for: member)
        let isBusy = model.moderatingUserID == member.userID

        HStack(spacing: HaloSpacing.s) {
            if profileSheet != nil {
                Button { shownMember = member } label: {
                    memberIdentity(member, roleLabel: roleLabel)
                }
                .buttonStyle(.plain)
                .foregroundStyle(HaloColor.textPrimary)
            } else {
                memberIdentity(member, roleLabel: roleLabel)
                    .foregroundStyle(HaloColor.textPrimary)
            }

            if isBusy {
                ProgressView().controlSize(.small)
                    .accessibilityLabel(String(localized: "Updating membership", bundle: .module))
            } else if !actions.isEmpty {
                Menu {
                    if actions.canRemove {
                        Button(role: .destructive) {
                            moderationReason = ""
                            pendingModeration = PendingModeration(member: member, action: .remove)
                        } label: {
                            Label(member.isInvited ? String(localized: "Cancel invitation", bundle: .module) : String(localized: "Remove from room", bundle: .module), systemImage: "person.badge.minus")
                        }
                    }
                    if actions.canBan {
                        Button(role: .destructive) {
                            moderationReason = ""
                            pendingModeration = PendingModeration(member: member, action: .ban)
                        } label: {
                            Label(String(localized: "Ban from room", bundle: .module), systemImage: "hand.raised.slash")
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
            if actions.canRemove {
                Button(role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .remove)
                } label: {
                    Label(member.isInvited ? String(localized: "Cancel invitation", bundle: .module) : String(localized: "Remove from room", bundle: .module), systemImage: "person.badge.minus")
                }
            }
            if actions.canBan {
                Button(role: .destructive) {
                    moderationReason = ""
                    pendingModeration = PendingModeration(member: member, action: .ban)
                } label: {
                    Label(String(localized: "Ban from room", bundle: .module), systemImage: "hand.raised.slash")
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
                ? String(localized: "\(pending.member.title) will no longer be invited to this room.", bundle: .module)
                : String(localized: "\(pending.member.title) will be removed from the room and can rejoin only if invited or permitted.", bundle: .module)
        case .ban:
            return String(localized: "\(pending.member.title) will be removed and prevented from rejoining until unbanned.", bundle: .module)
        case .unban:
            return String(localized: "\(pending.member.title) will be allowed to rejoin this room if invited or permitted.", bundle: .module)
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
            AvatarLoader(name: member.title, ref: member.avatar, size: 32, load: loadAvatar)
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
                            roleBadge(roleLabel)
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
                    roleBadge(roleLabel)
                }
            }
        }
        .contentShape(.rect)
    }

    private func roleBadge(_ label: String) -> some View {
        Text(label)
            .font(HaloTypography.caption.weight(.medium))
            .foregroundStyle(HaloColor.textSecondary)
            .padding(.horizontal, HaloSpacing.xs)
            .padding(.vertical, 2)
            .background(HaloColor.bgSecondary, in: .capsule)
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
                .font(HaloTypography.meta.weight(.medium))
                .foregroundStyle(HaloColor.accent)
                .frame(minHeight: 44)
                .disabled(isDisabled)
                .accessibilityLabel(String(localized: "Unban \(member.title)", bundle: .module))
                .accessibilityIdentifier("unban-\(member.userID)")
        }
    }
}

/// Loads the avatar bytes for `ref`, then shows `AvatarCircle`.
private struct AvatarLoader: View {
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
