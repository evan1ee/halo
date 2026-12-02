#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A checklist or to-do list in its bubble (M23-7, ADR-0028): the title, how many are done, the first items with their ticks, and
/// "Open list" for the rest. A tick shows as pending until its update is in the timeline; a failed one offers Retry and Discard
/// (ARCHITECTURE §6.4). Items assigned to the reader are highlighted (IMV-7).
struct ListCardView: View {
    let root: EventID
    let state: ListModule.State
    let model: TimelineViewModel
    @State private var showingAll = false

    private static let shownItems = 6
    private var interactive: TimelineInteractiveModel { model.interactive }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: state.mode == .checklist ? "checklist" : "list.bullet.rectangle")
                    .foregroundStyle(HaloColor.accent)
                    .accessibilityHidden(true)
                Text(state.title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if state.isClosed {
                    Text("Closed", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
            Text(ListText.progress(state))
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
                .accessibilityIdentifier("list-progress")
            ForEach(state.items.prefix(Self.shownItems)) { item in
                ListItemRow(item: item, root: root, state: state, model: model, compact: true)
            }
            if state.items.count > Self.shownItems {
                Text("\(state.items.count - Self.shownItems) more", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            ListFailures(root: root, model: model)
            Button { showingAll = true } label: {
                Text("Open list", bundle: .module).font(HaloTypography.meta.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("list-open")
        }
        .padding(.vertical, HaloSpacing.xxs)
        .frame(minWidth: 200, alignment: .leading)
        .accessibilityElement(children: .contain)  // so the items keep their own identifiers
        .accessibilityIdentifier("list-card")
        .sheet(isPresented: $showingAll) {
            ListDetailSheet(root: root, model: model)
                .presentationDetents([.medium, .large])
        }
    }
}

/// One item: its tick, text and assignee. In the sheet (`compact` false) it also offers assigning and removing.
struct ListItemRow: View {
    let item: ListModule.Item
    let root: EventID
    let state: ListModule.State
    let model: TimelineViewModel
    let compact: Bool

    private var interactive: TimelineInteractiveModel { model.interactive }
    /// The tick the reader asked for and that isn't in the timeline yet, if any.
    private var pendingCheck: InteractiveMessageCoordinatorPending? {
        interactive.pending[root]?.last { $0.itemID == item.id && $0.listOp == .check && $0.failure == nil }
    }
    private var shownChecked: Bool { pendingCheck?.checked ?? item.isChecked }
    private var isMine: Bool { item.assignee != nil && item.assignee == interactive.ownUserID }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.s) {
            Button {
                Task { await interactive.check(item, checked: !shownChecked, in: root) }
            } label: {
                Image(systemName: shownChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(shownChecked ? HaloColor.accent : HaloColor.textSecondary)
                    .opacity(pendingCheck == nil ? 1 : 0.5)
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .disabled(state.isClosed)
            .accessibilityLabel(item.text)
            .accessibilityValue(shownChecked ? String(localized: "Done", bundle: .module) : String(localized: "Not done", bundle: .module))
            .accessibilityHint(pendingCheck == nil ? "" : String(localized: "Saving", bundle: .module))
            .accessibilityIdentifier("list-item-\(item.id)")
            VStack(alignment: .leading, spacing: 2) {
                Text(item.text)
                    .font(HaloTypography.body)
                    .strikethrough(shownChecked)
                    .foregroundStyle(shownChecked ? HaloColor.textSecondary : HaloColor.textPrimary)
                    .lineLimit(compact ? 2 : nil)
                    .accessibilityHidden(true)
                if let assignee = item.assignee {
                    Text(isMine ? String(localized: "You", bundle: .module) : ListText.name(assignee, in: model))
                        .font(HaloTypography.meta.weight(isMine ? .semibold : .regular))
                        .foregroundStyle(isMine ? HaloColor.onAccent : HaloColor.textSecondary)
                        .padding(.horizontal, isMine ? 6 : 0)
                        .background(isMine ? HaloColor.accent : .clear, in: .capsule)
                        .accessibilityLabel(isMine ? String(localized: "Assigned to you", bundle: .module)
                                                   : String(localized: "Assigned to \(ListText.name(assignee, in: model))", bundle: .module))
                        .accessibilityIdentifier(isMine ? "list-assigned-to-me" : "list-assignee")
                }
            }
            if !compact {
                Spacer(minLength: 0)
                assignMenu
            }
        }
    }

    @ViewBuilder private var assignMenu: some View {
        if state.mode == .todo, !state.isClosed {
            Menu {
                if let me = interactive.ownUserID, item.assignee != me {
                    Button(String(localized: "Take it", bundle: .module)) {
                        Task { await interactive.assign(item, to: me, name: "", in: root) }
                    }
                }
                if item.assignee != nil {
                    Button(String(localized: "Unassign", bundle: .module)) {
                        Task { await interactive.assign(item, to: nil, name: "", in: root) }
                    }
                }
                Section(String(localized: "Assign to", bundle: .module)) {
                    ForEach(model.members.filter { $0.user != interactive.ownUserID && $0.user != item.assignee }) { member in
                        Button(member.mentionName) {
                            Task { await interactive.assign(item, to: member.user, name: member.mentionName, in: root) }
                        }
                    }
                }
            } label: {
                Image(systemName: "person.crop.circle.badge.plus").imageScale(.large)
            }
            .accessibilityLabel(String(localized: "Assign", bundle: .module))
            .accessibilityIdentifier("list-assign-\(item.id)")
        }
    }
}

typealias InteractiveMessageCoordinatorPending = InteractiveMessageCoordinator.PendingOperation

/// Failed own operations on a list, with Retry and Discard (ARCHITECTURE §6.4).
struct ListFailures: View {
    let root: EventID
    let model: TimelineViewModel

    var body: some View {
        let failed = model.interactive.pending[root]?.filter { $0.failure != nil } ?? []
        if !failed.isEmpty {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(model.interactive.listError[root] ?? String(localized: "A change wasn't saved.", bundle: .module))
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                    .accessibilityIdentifier("list-error")
                HStack(spacing: HaloSpacing.m) {
                    Button(String(localized: "Retry", bundle: .module)) {
                        Task { for operation in failed { await model.interactive.retry(operation) } }
                    }
                    .accessibilityIdentifier("list-retry")
                    Button(String(localized: "Discard", bundle: .module), role: .destructive) {
                        for operation in failed { model.interactive.discard(operation) }
                    }
                    .accessibilityIdentifier("list-discard")
                }
                .font(HaloTypography.meta)
                .buttonStyle(.borderless)
            }
        }
    }
}

/// The whole list (M23-7): every item, adding, removing (swipe), assigning (to-do lists), closing and reopening.
struct ListDetailSheet: View {
    let root: EventID
    let model: TimelineViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newItem = ""
    @FocusState private var adding: Bool

    private var state: ListModule.State? {
        guard case .live(let rows, _, _, _) = model.content,
              case .list(let state) = rows.last(where: { $0.eventID == root })?.interactive else { return nil }
        return state
    }

    var body: some View {
        NavigationStack {
            Group {
                if let state {
                    List {
                        Section {
                            ForEach(state.items) { item in
                                ListItemRow(item: item, root: root, state: state, model: model, compact: false)
                                    .swipeActions {
                                        if !state.isClosed {
                                            Button(String(localized: "Remove", bundle: .module), role: .destructive) {
                                                Task { await model.interactive.removeItem(item, from: root) }
                                            }
                                        }
                                    }
                            }
                            if !state.isClosed {
                                HStack {
                                    TextField(String(localized: "Add an item", bundle: .module), text: $newItem)
                                        .focused($adding)
                                        .submitLabel(.done)
                                        .onSubmit(add)
                                        .accessibilityIdentifier("list-new-item")
                                    Button(String(localized: "Add", bundle: .module), action: add)
                                        .disabled(!ListModule.isValidText(newItem))
                                        .accessibilityIdentifier("list-add")
                                }
                            }
                        } header: {
                            Text(ListText.progress(state))
                        } footer: {
                            ListFailures(root: root, model: model)
                        }
                    }
                    .navigationTitle(state.title)
                    .toolbar {
                        ToolbarItem(placement: .secondaryAction) {
                            Button(state.isClosed ? String(localized: "Reopen list", bundle: .module) : String(localized: "Close list", bundle: .module)) {
                                Task { await model.interactive.setClosed(!state.isClosed, list: root) }
                            }
                            .accessibilityIdentifier("list-close")
                        }
                    }
                } else {
                    ContentUnavailableView(String(localized: "This list is no longer loaded", bundle: .module), systemImage: "checklist")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { dismiss() } }
            }
            .onAppear { model.loadMembersIfNeeded() }
        }
    }

    private func add() {
        guard ListModule.isValidText(newItem) else { return }
        let text = newItem
        newItem = ""
        Task { await model.interactive.addItem(text, to: root) }
    }
}

/// A new checklist or to-do list (M23-7), from More → Organize.
struct ListComposer: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var mode = ListModule.Mode.checklist
    @State private var items = ["", ""]
    @State private var sending = false

    private var filled: [String] { items.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    private var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !filled.isEmpty && filled.allSatisfy(ListModule.isValidText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Title", bundle: .module), text: $title)
                        .accessibilityIdentifier("list-title")
                    Picker(String(localized: "Kind", bundle: .module), selection: $mode) {
                        Text("Checklist", bundle: .module).tag(ListModule.Mode.checklist)
                        Text("To-do", bundle: .module).tag(ListModule.Mode.todo)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("list-mode")
                }
                Section(String(localized: "Items", bundle: .module)) {
                    ForEach(items.indices, id: \.self) { index in
                        TextField(String(localized: "Item \(index + 1)", bundle: .module), text: $items[index])
                            .accessibilityIdentifier("list-item-field-\(index)")
                    }
                    .onDelete { offsets in items.remove(atOffsets: offsets); if items.isEmpty { items = [""] } }
                    if items.count < ListModule.maximumItems {
                        Button { items.append("") } label: { Label(String(localized: "Add an item", bundle: .module), systemImage: "plus.circle.fill") }
                            .accessibilityIdentifier("list-add-field")
                    }
                }
                if let error = model.interactive.sendError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                }
            }
            .navigationTitle(String(localized: "New list", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) {
                        sending = true
                        Task {
                            if await model.interactive.createList(title: title, mode: mode, items: filled) {
                                dismiss()
                                onSent()
                            }
                            sending = false
                        }
                    }
                    .disabled(!isValid || sending)
                    .accessibilityIdentifier("list-send")
                }
            }
        }
    }
}

enum ListText {
    static func progress(_ state: ListModule.State) -> String {
        String(localized: "\(state.checkedCount) of \(state.items.count) done", bundle: .module)
    }

    /// A member's display name when the room's members are loaded, else the user ID's local part.
    @MainActor static func name(_ user: UserID, in model: TimelineViewModel) -> String {
        if let member = model.members.first(where: { $0.user == user }), let name = member.displayName { return name }
        if let name = model.senderNames[user] { return name }
        let raw = user.rawValue.dropFirst()
        return String(raw.prefix { $0 != ":" })
    }
}
#endif
