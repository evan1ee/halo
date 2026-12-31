#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Sheet for editing a chat's name and multi-line topic (replaces the cramped two-field `.alert`).
struct EditRoomSheet: View {
    @State private var name: String
    @State private var topic: String
    @State private var isSaving = false
    @State private var error: String?
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field { case name, topic }

    private let onSave: @MainActor (String, String) async -> String?

    init(
        initialName: String,
        initialTopic: String,
        onSave: @escaping @MainActor (String, String) async -> String?
    ) {
        _name = State(initialValue: initialName)
        _topic = State(initialValue: initialTopic)
        self.onSave = onSave
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedName.isEmpty && !isSaving }

    var body: some View {
        NavigationStack {
            HaloGroupedForm {
                if let error {
                    Section {
                        HaloBanner(
                            tone: .danger,
                            icon: "exclamationmark.triangle.fill",
                            message: error,
                            onDismiss: { self.error = nil }
                        )
                        .listRowInsets(EdgeInsets())
                    }
                }
                Section {
                    TextField(String(localized: "Chat name", bundle: .module), text: $name)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .topic }
                        .disabled(isSaving)
                        .accessibilityIdentifier("editRoomName")
                } header: {
                    Text("Name", bundle: .module)
                } footer: {
                    if trimmedName.isEmpty {
                        Text("The chat needs a name.", bundle: .module)
                            .foregroundStyle(HaloColor.danger)
                    }
                }
                Section {
                    TextField(
                        String(localized: "What is this chat about?", bundle: .module),
                        text: $topic,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                    .focused($focusedField, equals: .topic)
                    .disabled(isSaving)
                    .accessibilityIdentifier("editRoomTopic")
                } header: {
                    Text("Topic", bundle: .module)
                } footer: {
                    Text("Shown under the chat name in Room info.", bundle: .module)
                }
            }
            .navigationTitle(String(localized: "Edit chat", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        if isSaving {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Save", bundle: .module).fontWeight(.semibold)
                        }
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("saveRoomDetails")
                }
            }
            .onAppear { focusedField = .name }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        error = nil
        Task {
            if let message = await onSave(name, topic) {
                error = message
                isSaving = false
            } else {
                isSaving = false
                dismiss()
            }
        }
    }
}

/// View model driving `RoomInviteSheet`: recent contacts, directory search, `@name:server` fallback, and multi-select.
@MainActor @Observable
public final class RoomInviteViewModel: Identifiable {
    public let id = UUID()
    public private(set) var people: [UserSummary] = []
    public private(set) var results: [UserSummary] = []
    public private(set) var selected: [UserSummary] = []
    public private(set) var isInviting = false
    public private(set) var errorText: String?

    public var query = "" {
        didSet {
            guard query != oldValue else { return }
            searchTask?.cancel()
            searchFailed = false
            if trimmedQuery.isEmpty {
                results = []
                answeredTerm = nil
                errorText = nil
                return
            }
            searchTask = Task { await search() }
        }
    }

    private let chats: (any ChatCreationPort)?
    private let existingMemberIDs: Set<String>
    private let ownUserID: UserID?
    private let loadAvatar: (@MainActor (MediaRef) async -> Data?)?
    private let onInvite: @MainActor ([UserID]) async -> String?
    private var searchTask: Task<Void, Never>?
    private var answeredTerm: String?
    private var searchFailed = false

    public init(
        chats: (any ChatCreationPort)?,
        existingMemberIDs: Set<String>,
        ownUserID: UserID? = nil,
        loadAvatar: (@MainActor (MediaRef) async -> Data?)? = nil,
        onInvite: @escaping @MainActor ([UserID]) async -> String?
    ) {
        self.chats = chats
        self.existingMemberIDs = existingMemberIDs
        self.ownUserID = ownUserID
        self.loadAvatar = loadAvatar
        self.onInvite = onInvite
    }

    isolated deinit { searchTask?.cancel() }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var isQueryEmpty: Bool { trimmedQuery.isEmpty }

    public var typedUser: UserSummary? {
        guard let id = try? UserID(trimmedQuery), isEligible(id) else { return nil }
        return UserSummary(id: id, displayName: nil)
    }

    public var candidates: [UserSummary] {
        let term = trimmedQuery
        let known = term.isEmpty ? [] : people.filter {
            $0.title.localizedStandardContains(term) || $0.id.rawValue.localizedStandardContains(term)
        }
        let matches = known + results.filter { result in !known.contains { $0.id == result.id } }
        let all = typedUser.map { typed in matches.contains { $0.id == typed.id } ? matches : [typed] + matches } ?? matches
        return all.filter { isEligible($0.id) }
    }

    public var listed: [UserSummary] {
        trimmedQuery.isEmpty ? people.filter { isEligible($0.id) } : candidates
    }

    public var isSearching: Bool {
        chats != nil && !trimmedQuery.isEmpty && answeredTerm != query && !searchFailed
    }

    public var foundNobody: Bool {
        !trimmedQuery.isEmpty && (chats == nil || answeredTerm == query) && !searchFailed && candidates.isEmpty
    }

    public var canInvite: Bool {
        !isInviting && (!selected.isEmpty || typedUser != nil)
    }

    public var inviteButtonTitle: String {
        if selected.isEmpty { return String(localized: "Invite", bundle: .module) }
        return String(localized: "Invite (\(selected.count))", bundle: .module)
    }

    public func isSelected(_ user: UserSummary) -> Bool {
        selected.contains { $0.id == user.id }
    }

    public func toggle(_ user: UserSummary) {
        if let index = selected.firstIndex(where: { $0.id == user.id }) {
            selected.remove(at: index)
        } else {
            selected.append(user)
        }
    }

    public func loadPeople() async {
        guard let chats, people.isEmpty else { return }
        let recent = (try? await chats.recentPeople(limit: 50)) ?? []  // best-effort: manual @name:server entry still works
        people = recent.filter { isEligible($0.id) }
    }

    public func avatarData(_ ref: MediaRef) async -> Data? {
        await loadAvatar?(ref)
    }

    public func sendInvites() async -> Bool {
        let targets: [UserID]
        if !selected.isEmpty {
            targets = selected.map(\.id)
        } else if let typedUser {
            targets = [typedUser.id]
        } else {
            errorText = String(localized: "Enter a full Matrix ID, like @name:server.", bundle: .module)
            return false
        }
        isInviting = true
        errorText = nil
        defer { isInviting = false }
        if let message = await onInvite(targets) {
            errorText = message
            return false
        }
        return true
    }

    private func isEligible(_ id: UserID) -> Bool {
        if id == ownUserID { return false }
        return !existingMemberIDs.contains(id.rawValue)
    }

    private func search() async {
        guard let chats else { return }
        let term = query
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            results = []
            answeredTerm = nil
            searchFailed = false
            return
        }
        do throws(HaloError) {
            let found = try await chats.searchUsers(term, limit: 20)
            guard !Task.isCancelled, term == query else { return }
            results = found.filter { isEligible($0.id) }
            answeredTerm = term
            searchFailed = false
            errorText = nil
        } catch {
            guard !Task.isCancelled, term == query else { return }
            results = []
            searchFailed = true
            errorText = HaloErrorCopy.message(for: error, during: .changeRoom)
        }
    }
}

/// Sheet for inviting people to a chat by searching contacts/directory or typing a full `@name:server` ID.
struct RoomInviteSheet: View {
    @Bindable var model: RoomInviteViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            HaloGroupedList {
                Section {
                    HStack(spacing: HaloSpacing.s) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityHidden(true)
                        TextField(String(localized: "Search name or @name:server", bundle: .module), text: $model.query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("inviteSearchField")
                        if !model.query.isEmpty {
                            Button {
                                model.query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(HaloColor.textSecondary)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(String(localized: "Clear search", bundle: .module))
                        }
                    }
                    if !model.selected.isEmpty {
                        selectedChips
                    }
                }

                if let error = model.errorText {
                    Section {
                        HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error)
                            .listRowInsets(EdgeInsets())
                    }
                }

                peopleSection
            }
            .navigationTitle(String(localized: "Invite people", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                        .disabled(model.isInviting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            if await model.sendInvites() { dismiss() }
                        }
                    } label: {
                        if model.isInviting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(model.inviteButtonTitle).fontWeight(.semibold)
                        }
                    }
                    .disabled(!model.canInvite)
                    .accessibilityIdentifier("confirmInvite")
                }
            }
            .task { await model.loadPeople() }
            .haloFeedback(.reaction, trigger: model.selected.count)
            .disabled(model.isInviting)
        }
        .interactiveDismissDisabled(model.isInviting)
    }

    private var selectedChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: HaloSpacing.s) {
                ForEach(model.selected) { user in
                    Button { model.toggle(user) } label: {
                        HStack(spacing: HaloSpacing.xs) {
                            Text(user.title).lineLimit(1)
                            Image(systemName: "xmark").font(HaloTypography.captionEmphasis)
                        }
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textPrimary)
                        .padding(.horizontal, HaloSpacing.m)
                        .frame(minHeight: 44)
                        .background(HaloColor.accent.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityLabel(String(localized: "Remove \(user.title)", bundle: .module))
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var peopleSection: some View {
        let rows = model.listed
        if model.isSearching {
            Section {
                HStack(spacing: HaloSpacing.s) {
                    ProgressView().controlSize(.small)
                    Text("Searching…", bundle: .module)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
        } else if !rows.isEmpty {
            Section(model.isQueryEmpty ? String(localized: "Recent people", bundle: .module) : String(localized: "Matches", bundle: .module)) {
                ForEach(rows) { user in
                    let picked = model.isSelected(user)
                    Button { model.toggle(user) } label: {
                        HStack(spacing: HaloSpacing.s) {
                            InviteAvatar(name: user.title, ref: user.avatar) { await model.avatarData($0) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.title)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textPrimary)
                                    .lineLimit(1)
                                Text(user.id.rawValue)
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(HaloColor.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: HaloSpacing.xs)
                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                .font(HaloTypography.title3)
                                .foregroundStyle(picked ? HaloColor.accent : HaloColor.textSecondary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                    .accessibilityIdentifier("invitePerson-\(user.id.rawValue)")
                }
            }
        } else if model.foundNobody {
            Section {
                Text("No one matched that search.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        } else if model.isQueryEmpty {
            Section {
                Text("Type a name or a full Matrix ID like @name:server.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
    }
}

private struct InviteAvatar: View {
    let name: String
    let ref: MediaRef?
    let load: @MainActor (MediaRef) async -> Data?
    @State private var data: Data?

    var body: some View {
        AvatarCircle(name: name, imageData: data, size: 34)
            .task(id: ref) {
                data = nil
                guard let ref else { return }
                data = await load(ref)
            }
    }
}
#endif
