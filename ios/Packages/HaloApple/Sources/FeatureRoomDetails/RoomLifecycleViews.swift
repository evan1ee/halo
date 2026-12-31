#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Drives `RoomPreviewSheet` for any room address (public, knock, knocked, invite-only, banned, left, invited, joined).
@MainActor @Observable
public final class RoomPreviewViewModel: Identifiable {
    public enum Phase: Equatable {
        case loading
        case loaded(RoomLifecyclePreview)
        case failed(String)
    }

    public let id = UUID()
    public let address: String
    public let focusEvent: EventID?
    public private(set) var phase: Phase = .loading
    public var knockReason = ""
    public private(set) var isActing = false
    public private(set) var actionError: String?
    public private(set) var openedRoom: RoomID?
    public private(set) var completedDismiss = false

    @ObservationIgnored private let rooms: any RoomPort
    @ObservationIgnored private let chats: any ChatCreationPort
    @ObservationIgnored private let actions = ActionGuard()

    public init(
        address: String,
        focusEvent: EventID? = nil,
        rooms: any RoomPort,
        chats: any ChatCreationPort
    ) {
        self.address = address
        self.focusEvent = focusEvent
        self.rooms = rooms
        self.chats = chats
    }

    public func load() async {
        phase = .loading
        actionError = nil
        do throws(HaloError) {
            let preview = try await rooms.previewRoom(address: address)
            phase = .loaded(preview)
        } catch {
            phase = .failed(HaloErrorCopy.message(for: error, during: .previewRoom))
        }
    }

    public func join() async {
        await runAction(.joinRoom) {
            let target = self.currentPreview?.roomID?.rawValue ?? self.address
            let id = try await self.chats.joinRoom(target)
            self.openedRoom = id
        }
    }

    public func acceptInvite(_ roomID: RoomID) async {
        await runAction(.acceptInvitation) {
            try await self.rooms.acceptInvite(roomID)
            self.openedRoom = roomID
        }
    }

    public func declineInvite(_ roomID: RoomID) async {
        await runAction(.declineInvitation) {
            try await self.rooms.declineInvite(roomID)
            self.completedDismiss = true
        }
    }

    public func knock() async {
        await runAction(.requestToJoin) {
            let target = self.currentPreview?.roomID?.rawValue ?? self.address
            let id = try await self.rooms.knock(address: target, reason: self.knockReason)
            if let current = self.currentPreview {
                self.phase = .loaded(RoomLifecyclePreview(
                    roomID: id, address: current.address, name: current.name, topic: current.topic,
                    avatar: current.avatar, memberCount: current.memberCount, membership: .knocked, joinAccess: current.joinAccess
                ))
            } else {
                await self.load()
            }
        }
    }

    public func cancelKnock(_ roomID: RoomID?) async {
        guard let roomID else { completedDismiss = true; return }
        await runAction(.cancelJoinRequest) {
            try await self.rooms.leave(roomID)
            try? await self.rooms.forget(roomID)  // best-effort: some servers auto-forget cancelled knocks
            self.completedDismiss = true
        }
    }

    public func forget(_ roomID: RoomID?) async {
        guard let roomID else { completedDismiss = true; return }
        await runAction(.forgetRoom) {
            try await self.rooms.forget(roomID)
            self.completedDismiss = true
        }
    }

    public func openExisting(_ roomID: RoomID) {
        openedRoom = roomID
    }

    private var currentPreview: RoomLifecyclePreview? {
        if case .loaded(let preview) = phase { return preview }
        return nil
    }

    private func runAction(_ activity: HaloErrorCopy.Activity, _ work: @escaping @MainActor () async throws -> Void) async {
        await actions.run("room-preview-action") {
            isActing = true
            actionError = nil
            defer { isActing = false }
            do {
                try await work()
            } catch {
                actionError = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "ROOM_ACTION"), during: activity)
            }
        }
    }
}

/// Sheet showing the honest preview and allowed action for any room lifecycle state.
public struct RoomPreviewSheet: View {
    @State private var model: RoomPreviewViewModel
    @State private var pendingForgetRoom: RoomID?
    private let onOpenRoom: @MainActor (RoomID, EventID?) -> Void
    private let onDismiss: @MainActor () -> Void

    public init(
        model: RoomPreviewViewModel,
        onOpenRoom: @escaping @MainActor (RoomID, EventID?) -> Void,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        _model = State(initialValue: model)
        self.onOpenRoom = onOpenRoom
        self.onDismiss = onDismiss
    }

    public var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .loading:
                    LoadingState(.detail(rows: 2))
                case .failed(let message):
                    ErrorState(title: String(localized: "Couldn't load room", bundle: .module), message: message) {
                        Task { await model.load() }
                    }
                case .loaded(let preview):
                    ScrollView {
                        RoomPreviewCardContent(
                            preview: preview,
                            knockReason: $model.knockReason,
                            isActing: model.isActing,
                            actionError: model.actionError,
                            onOpen: { model.openExisting($0) },
                            onJoin: { Task { await model.join() } },
                            onAccept: { id in Task { await model.acceptInvite(id) } },
                            onDecline: { id in Task { await model.declineInvite(id) } },
                            onKnock: { Task { await model.knock() } },
                            onCancelKnock: { id in Task { await model.cancelKnock(id) } },
                            onForget: { id in
                                if let id {
                                    pendingForgetRoom = id
                                } else {
                                    Task { await model.forget(nil) }
                                }
                            },
                            onClose: onDismiss
                        )
                        .padding(HaloSpacing.l)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
                .haloLoadingFade(model.phase == .loading)
            .navigationTitle(String(localized: "Room", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Close", bundle: .module)) { onDismiss() }
                        .disabled(model.isActing)
                        .accessibilityIdentifier("room-preview-close")
                }
            }
            .alert(
                String(localized: "Forget this chat?", bundle: .module),
                isPresented: Binding(get: { pendingForgetRoom != nil }, set: { if !$0 { pendingForgetRoom = nil } }),
                presenting: pendingForgetRoom
            ) { roomID in
                Button(String(localized: "Forget", bundle: .module), role: .destructive) {
                    pendingForgetRoom = nil
                    Task { await model.forget(roomID) }
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {
                    pendingForgetRoom = nil
                }
            } message: { _ in
                Text("This removes the chat from your account. You can rejoin later only if invited or if the chat is public.", bundle: .module)
            }
            .task { await model.load() }
            .onChange(of: model.openedRoom) { _, room in
                if let room { onOpenRoom(room, model.focusEvent) }
            }
            .onChange(of: model.completedDismiss) { _, done in
                if done { onDismiss() }
            }
        }
        .accessibilityIdentifier("room-preview-sheet")
    }
}

/// Pure SwiftUI content card for `RoomPreviewSheet`, also used by Light/Dark/AX5 visual snapshot tests.
struct RoomPreviewCardContent: View {
    let preview: RoomLifecyclePreview
    @Binding var knockReason: String
    let isActing: Bool
    let actionError: String?
    let onOpen: (RoomID) -> Void
    let onJoin: () -> Void
    let onAccept: (RoomID) -> Void
    let onDecline: (RoomID) -> Void
    let onKnock: () -> Void
    let onCancelKnock: (RoomID?) -> Void
    let onForget: (RoomID?) -> Void
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var presentation: RoomPreviewPresentation {
        RoomLifecyclePolicy.presentation(for: preview)
    }

    private var badge: (icon: String, text: String, tint: Color) {
        switch presentation {
        case .alreadyJoined: ("checkmark.circle.fill", String(localized: "Joined", bundle: .module), HaloColor.accent)
        case .invited: ("envelope.fill", String(localized: "Invited", bundle: .module), HaloColor.accent)
        case .canJoin: ("globe", String(localized: "Public room", bundle: .module), HaloColor.accent)
        case .canKnock: ("door.left.hand.closed", String(localized: "Request to join", bundle: .module), HaloColor.accent)
        case .knocked: ("clock.fill", String(localized: "Request pending", bundle: .module), HaloColor.warning)
        case .inviteOnly: ("lock.fill", String(localized: "Invite only", bundle: .module), HaloColor.textSecondary)
        case .banned: ("hand.raised.fill", String(localized: "Banned", bundle: .module), HaloColor.danger)
        case .left: ("rectangle.portrait.and.arrow.right", String(localized: "Left room", bundle: .module), HaloColor.textSecondary)
        }
    }

    private var explanation: String? {
        switch presentation {
        case .alreadyJoined: String(localized: "You're already a member of this room.", bundle: .module)
        case .invited: String(localized: "You have an invitation to join this room.", bundle: .module)
        case .canJoin: nil
        case .canKnock: String(localized: "This room requires approval from a room admin before you can join.", bundle: .module)
        case .knocked: String(localized: "Your request to join has been sent. You'll be added once a room admin accepts.", bundle: .module)
        case .inviteOnly: String(localized: "This room is invite-only. Ask a member to invite you before you can join.", bundle: .module)
        case .banned: String(localized: "You were banned from this room and can't rejoin.", bundle: .module)
        case .left(_, let canRejoin):
            canRejoin ? String(localized: "You left this room. You can rejoin or forget it.", bundle: .module) : String(localized: "You left this room. Ask for an invite to rejoin, or forget it.", bundle: .module)
        }
    }

    var body: some View {
        VStack(spacing: HaloSpacing.l) {
            VStack(spacing: HaloSpacing.s) {
                Image(systemName: badge.icon)
                    .font(HaloTypography.title)
                    .imageScale(.large)
                    .foregroundStyle(badge.tint)
                    .accessibilityHidden(true)

                Text(preview.displayTitle)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let topic = preview.topic, !topic.isEmpty {
                    Text(topic)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 2) {
                        Text(badge.text)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(badge.tint)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let members = preview.memberCount {
                            Text("\(members) members", bundle: .module)
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    HStack(spacing: HaloSpacing.s) {
                        Text(badge.text)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(badge.tint)
                        if let members = preview.memberCount {
                            Text("·")
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                            Text("\(members) members", bundle: .module)
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                }
            }

            if let explanation {
                Text(explanation)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("room-preview-explanation")
            }

            if case .canKnock = presentation {
                TextField(String(localized: "Optional message to room admins", bundle: .module), text: $knockReason)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isActing)
                    .accessibilityIdentifier("room-knock-reason")
            }

            if let actionError {
                Text(actionError)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("room-preview-error")
            }

            actionButtons
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var actionButtons: some View {
        if isActing {
            ProgressView(String(localized: "Working…", bundle: .module))
                .font(HaloTypography.caption)
        } else {
            VStack(spacing: HaloSpacing.s) {
                switch presentation {
                case .alreadyJoined(let id):
                    primaryButton(String(localized: "Open room", bundle: .module), id: "room-preview-open") { onOpen(id) }
                case .invited(let id):
                    primaryButton(String(localized: "Accept invitation", bundle: .module), id: "room-preview-accept") { onAccept(id) }
                    destructiveButton(String(localized: "Decline", bundle: .module), id: "room-preview-decline") { onDecline(id) }
                case .canJoin:
                    primaryButton(String(localized: "Join room", bundle: .module), id: "room-preview-join") { onJoin() }
                case .canKnock:
                    primaryButton(String(localized: "Request to join", bundle: .module), id: "room-preview-knock") { onKnock() }
                case .knocked(let id):
                    destructiveButton(String(localized: "Cancel request", bundle: .module), id: "room-preview-cancel-knock") { onCancelKnock(id) }
                case .inviteOnly:
                    secondaryButton(String(localized: "Close", bundle: .module), id: "room-preview-dismiss") { onClose() }
                case .banned(let id):
                    if id != nil {
                        destructiveButton(String(localized: "Forget room", bundle: .module), id: "room-preview-forget") { onForget(id) }
                    }
                    secondaryButton(String(localized: "Close", bundle: .module), id: "room-preview-dismiss") { onClose() }
                case .left(let id, let canRejoin):
                    if canRejoin {
                        primaryButton(String(localized: "Rejoin room", bundle: .module), id: "room-preview-rejoin") { onJoin() }
                    }
                    destructiveButton(String(localized: "Forget room", bundle: .module), id: "room-preview-forget") { onForget(id) }
                }
            }
        }
    }

    private func primaryButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloPrimary)
        .accessibilityIdentifier(id)
    }

    private func secondaryButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary)
        .accessibilityIdentifier(id)
    }

    private func destructiveButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloDestructive(.regular))
        .accessibilityIdentifier(id)
    }
}

/// Manages `.knocked`, `.left`, and `.banned` rooms so no room can ever remain stuck.
@MainActor @Observable
public final class InactiveRoomsViewModel {
    public private(set) var rooms: [RoomSummary] = []
    public private(set) var isLoading = false
    public private(set) var workingRoom: RoomID?
    public private(set) var errorMessage: String?

    @ObservationIgnored private let roomPort: any RoomPort
    @ObservationIgnored private let chats: any ChatCreationPort
    @ObservationIgnored private let actions = ActionGuard()

    public init(roomPort: any RoomPort, chats: any ChatCreationPort) {
        self.roomPort = roomPort
        self.chats = chats
    }

    public func load() async {
        isLoading = true
        errorMessage = nil
        rooms = await roomPort.inactiveRooms()
        isLoading = false
    }

    public func forget(_ room: RoomID) async {
        await run(for: room, .forgetRoom) {
            try await self.roomPort.forget(room)
            self.rooms.removeAll { $0.id == room }
        }
    }

    public func cancelKnock(_ room: RoomID) async {
        await run(for: room, .cancelJoinRequest) {
            try await self.roomPort.leave(room)
            try? await self.roomPort.forget(room)  // best-effort: some servers auto-forget cancelled knocks
            self.rooms.removeAll { $0.id == room }
        }
    }

    public func rejoin(_ room: RoomID) async -> RoomID? {
        var joined: RoomID?
        await run(for: room, .rejoinRoom) {
            let id = try await self.chats.joinRoom(room.rawValue)
            self.rooms.removeAll { $0.id == room }
            joined = id
        }
        return joined
    }

    private func run(for room: RoomID, _ activity: HaloErrorCopy.Activity, _ work: @escaping @MainActor () async throws -> Void) async {
        await actions.run("inactive:\(room.rawValue)") {
            workingRoom = room
            errorMessage = nil
            defer { workingRoom = nil }
            do {
                try await work()
            } catch {
                errorMessage = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "ROOM_ACTION"), during: activity)
            }
        }
    }
}

/// Lists pending join requests (knocks), left rooms, and banned rooms with clear actions (zero stuck rows).
public struct InactiveRoomsView: View {
    @State private var model: InactiveRoomsViewModel
    @State private var roomToForget: RoomSummary?
    private let onOpenRoom: @MainActor (RoomID) -> Void

    public init(model: InactiveRoomsViewModel, onOpenRoom: @escaping @MainActor (RoomID) -> Void) {
        _model = State(initialValue: model)
        self.onOpenRoom = onOpenRoom
    }

    public var body: some View {
        Group {
            if model.isLoading && model.rooms.isEmpty {
                LoadingState(.rows(count: 4))
                    .padding(.horizontal, HaloSpacing.l)
            } else if model.rooms.isEmpty {
                EmptyState(
                    icon: "tray",
                    title: String(localized: "No left or pending rooms", bundle: .module),
                    message: String(localized: "Pending join requests, left rooms and banned rooms appear here so you can manage or forget them.", bundle: .module)
                )
            } else {
                HaloGroupedList {
                    if let error = model.errorMessage {
                        Section {
                            Text(error)
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ForEach(model.rooms) { room in
                        InactiveRoomRow(
                            room: room,
                            isWorking: model.workingRoom == room.id,
                            onOpenSuccessor: { id in onOpenRoom(id) },
                            onRejoin: {
                                Task {
                                    if let id = await model.rejoin(room.id) { onOpenRoom(id) }
                                }
                            },
                            onCancelKnock: { Task { await model.cancelKnock(room.id) } },
                            onForget: { roomToForget = room }
                        )
                    }
                }
            }
        }
            .haloLoadingFade(model.isLoading && model.rooms.isEmpty)
        .navigationTitle(String(localized: "Left & Pending Rooms", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            String(localized: "Remove \(roomToForget?.name ?? roomToForget?.id.rawValue ?? "")?", bundle: .module),
            isPresented: Binding(get: { roomToForget != nil }, set: { if !$0 { roomToForget = nil } }),
            presenting: roomToForget
        ) { target in
            Button(String(localized: "Remove", bundle: .module), role: .destructive) {
                roomToForget = nil
                Task { await model.forget(target.id) }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {
                roomToForget = nil
            }
        } message: { _ in
            Text("This removes the chat from your account. You can rejoin later only if invited or if the chat is public.", bundle: .module)
        }
        .task { await model.load() }
        .refreshable { await model.load() }
        .accessibilityIdentifier("inactive-rooms-view")
    }
}

struct InactiveRoomRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let room: RoomSummary
    let isWorking: Bool
    let onOpenSuccessor: (RoomID) -> Void
    let onRejoin: () -> Void
    let onCancelKnock: () -> Void
    let onForget: () -> Void

    private var statusText: String {
        switch room.membership {
        case .knocked: String(localized: "Join request pending", bundle: .module)
        case .banned: String(localized: "Banned", bundle: .module)
        case .left: room.successor != nil ? String(localized: "Upgraded · Left", bundle: .module) : String(localized: "Left", bundle: .module)
        case .joined, .invited: ""
        }
    }

    private var statusColor: Color {
        switch room.membership {
        case .knocked: HaloColor.warning
        case .banned: HaloColor.danger
        default: HaloColor.textSecondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name ?? room.id.rawValue)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(statusText)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(statusColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isWorking {
                ProgressView()
                    .controlSize(.small)
            } else if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: HaloSpacing.xs) { buttons(fullWidth: true) }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HaloSpacing.s) { buttons(fullWidth: false) }
                    VStack(alignment: .leading, spacing: HaloSpacing.xs) { buttons(fullWidth: true) }
                }
            }
        }
        .padding(.vertical, HaloSpacing.xs)
        .accessibilityIdentifier("inactive-room-\(room.id.rawValue)")
    }

    @ViewBuilder
    private func buttonLabel(_ title: String, fullWidth: Bool) -> some View {
        Text(title)
            .lineLimit(nil)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: fullWidth ? .infinity : nil)
    }

    @ViewBuilder
    private func buttons(fullWidth: Bool) -> some View {
        if let successor = room.successor {
            Button {
                onOpenSuccessor(successor.roomID)
            } label: {
                buttonLabel(String(localized: "Go to new chat", bundle: .module), fullWidth: fullWidth)
            }
            .buttonStyle(.haloPrimary(.compact))
        }
        switch room.membership {
        case .knocked:
            Button(role: .destructive) {
                onCancelKnock()
            } label: {
                buttonLabel(String(localized: "Cancel request", bundle: .module), fullWidth: fullWidth)
            }
            .buttonStyle(.haloSecondary(.small))
        case .left:
            if room.successor == nil {
                Button {
                    onRejoin()
                } label: {
                    buttonLabel(String(localized: "Rejoin", bundle: .module), fullWidth: fullWidth)
                }
                .buttonStyle(.haloSecondary(.small))
            }
            Button(role: .destructive) {
                onForget()
            } label: {
                buttonLabel(String(localized: "Remove", bundle: .module), fullWidth: fullWidth)
            }
            .buttonStyle(.haloDestructive(.small))
        case .banned:
            Button(role: .destructive) {
                onForget()
            } label: {
                buttonLabel(String(localized: "Remove", bundle: .module), fullWidth: fullWidth)
            }
            .buttonStyle(.haloDestructive(.small))
        case .joined, .invited:
            EmptyView()
        }
    }
}
#endif
