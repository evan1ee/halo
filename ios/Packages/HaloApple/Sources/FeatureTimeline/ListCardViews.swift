#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A checklist or to-do list in its bubble (ADR-0028): the title, how many are done, the first items with their ticks, and
/// "Open list" for the rest. A tick shows as pending until its update is in the timeline; a failed one offers Retry and Discard.
/// Items assigned to the reader are highlighted.
struct ListCardView: View {
    let root: EventID
    let state: ListModule.State
    let model: TimelineViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let shownItems = 6
    private var allDone: Bool { !state.items.isEmpty && state.checkedCount == state.items.count }

    private var listAccentColor: Color {
        let tone: FeatureIconTone = .teal
        let highContrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast) == .increased
        return tone.foregroundColor(dark: colorScheme == .dark, highContrast: highContrast)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .center, spacing: HaloSpacing.s) {
                FeatureIconBadge(
                    systemName: state.mode == .checklist ? "checklist" : "list.bullet.rectangle",
                    tone: .teal,
                    size: 30
                )
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(state.title)
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(ListText.progress(state))
                        .font(HaloTypography.caption)
                        .foregroundStyle(allDone ? HaloColor.success : HaloColor.textSecondary)
                        .accessibilityIdentifier("list-progress")
                }
                Spacer(minLength: HaloSpacing.xs)
                if state.isClosed {
                    Text("Closed", bundle: .module)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textSecondary)
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, HaloSpacing.xxs)
                        .background(HaloColor.bgPrimary.opacity(0.65), in: .capsule)
                }
            }

            if !state.items.isEmpty {
                ProgressView(value: Double(state.checkedCount), total: Double(state.items.count))
                    .tint(allDone ? HaloColor.success : listAccentColor)
                    .accessibilityHidden(true)
            }

            VStack(spacing: HaloSpacing.xs) {
                ForEach(state.items.prefix(Self.shownItems)) { item in
                    ListItemRow(item: item, root: root, state: state, model: model, compact: true)
                }
            }

            ListFailures(root: root, model: model)

            HStack(spacing: HaloSpacing.s) {
                if state.items.count > Self.shownItems {
                    Text("\(state.items.count - Self.shownItems) more", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Spacer(minLength: 0)
                Button { model.interactive.activeSheet = .list(root) } label: {
                    HStack(spacing: HaloSpacing.xxs) {
                        Text("Open list", bundle: .module)
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.captionEmphasis)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.haloSecondary(.small))
                .accessibilityIdentifier("list-open")
            }
        }
        .frame(minWidth: 230, maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 280, alignment: .leading)
        .accessibilityElement(children: .contain)  // so the items keep their own identifiers
        .accessibilityIdentifier("list-card")
    }
}

/// One item: its tick, text and assignee. On the card (`compact` true) the whole row toggles the tick like a poll option;
/// in the sheet (`compact` false) it also offers assigning and removing.
struct ListItemRow: View {
    let item: ListModule.Item
    let root: EventID
    let state: ListModule.State
    let model: any InteractiveListHost
    let compact: Bool
    @State private var toggleCount = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var listAccentForeground: Color {
        let tone: FeatureIconTone = .teal
        let highContrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast) == .increased
        return tone.foregroundColor(dark: colorScheme == .dark, highContrast: highContrast)
    }

    private var listAccentBackground: Color {
        let tone: FeatureIconTone = .teal
        return tone.backgroundColor(dark: colorScheme == .dark)
    }

    private var interactive: TimelineInteractiveModel { model.interactive }
    /// The tick the reader asked for and that isn't in the timeline yet, if any.
    private var pendingCheck: InteractiveMessageCoordinatorPending? {
        interactive.pending[root]?.last { $0.itemID == item.id && $0.listOp == .check && $0.failure == nil }
    }
    private var shownChecked: Bool { pendingCheck?.checked ?? item.isChecked }
    private var isMine: Bool { item.assignee != nil && item.assignee == interactive.ownUserID }
    private var due: (day: DueDay?, isPending: Bool) { interactive.shownDue(item, in: root) }

    var body: some View {
        Group {
            if compact {
                Button(action: toggle) {
                    itemContent
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, HaloSpacing.xs)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .background(
                            HaloColor.bgPrimary.opacity(0.65),
                            in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                        )
                        .contentShape(.rect)
                }
                .buttonStyle(ScrollFriendlyTapButtonStyle())
                .disabled(state.isClosed)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(itemAccessibilityLabel)
                .accessibilityValue(shownChecked ? String(localized: "Done", bundle: .module) : String(localized: "Not done", bundle: .module))
                .accessibilityHint(pendingCheck == nil ? "" : String(localized: "Saving", bundle: .module))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("list-item-\(item.id)")
            } else {
                HStack(alignment: .center, spacing: HaloSpacing.s) {
                    Button(action: toggle) {
                        itemContent
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isClosed)
                    .accessibilityLabel(itemAccessibilityLabel)
                    .accessibilityValue(shownChecked ? String(localized: "Done", bundle: .module) : String(localized: "Not done", bundle: .module))
                    .accessibilityHint(pendingCheck == nil ? "" : String(localized: "Saving", bundle: .module))
                    .accessibilityIdentifier("list-item-\(item.id)")
                    if state.mode == .todo, state.canSetDue(item, as: interactive.ownUserID) {
                        DueDateMenu(due: due.day, today: interactive.today, text: item.text) { day in
                            Task { await interactive.setDue(day, of: item, in: root) }
                        }
                        .accessibilityIdentifier("list-due-\(item.id)")
                    }
                    assignMenu
                }
            }
        }
        .haloFeedback(.reaction, trigger: toggleCount)
    }

    private func toggle() {
        toggleCount += 1
        Task { await interactive.check(item, checked: !shownChecked, in: root) }
    }

    private var itemAccessibilityLabel: String {
        var parts = [item.text]
        if let day = due.day { parts.append(DueText.spoken(day, today: interactive.today, isDone: shownChecked)) }
        if let assignee = item.assignee {
            parts.append(isMine ? String(localized: "Assigned to you", bundle: .module)
                                : String(localized: "Assigned to \(ListText.name(assignee, in: model))", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    private var itemContent: some View {
        HStack(alignment: .center, spacing: HaloSpacing.s) {
            Group {
                if pendingCheck != nil {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: shownChecked ? "checkmark.circle.fill" : "circle")
                        .font(HaloTypography.body)
                        .foregroundStyle(shownChecked ? listAccentForeground : HaloColor.textSecondary)
                }
            }
            .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(item.text)
                    .font(HaloTypography.body)
                    .strikethrough(shownChecked)
                    .foregroundStyle(shownChecked ? HaloColor.textSecondary : HaloColor.textPrimary)
                    .lineLimit(compact ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                if let day = due.day {
                    DueDateLabel(day: day, today: interactive.today, isDone: shownChecked, isPending: due.isPending)
                }
                if let assignee = item.assignee {
                    Text(isMine ? String(localized: "You", bundle: .module) : ListText.name(assignee, in: model))
                        .font(HaloTypography.caption.weight(isMine ? .semibold : .regular))
                        .foregroundStyle(isMine ? listAccentForeground : HaloColor.textSecondary)
                        .padding(.horizontal, isMine ? HaloSpacing.s : 0)
                        .padding(.vertical, isMine ? 1 : 0)
                        .background(isMine ? listAccentBackground : .clear, in: .capsule)
                        .accessibilityLabel(isMine ? String(localized: "Assigned to you", bundle: .module)
                                                   : String(localized: "Assigned to \(ListText.name(assignee, in: model))", bundle: .module))
                        .accessibilityIdentifier(isMine ? "list-assigned-to-me" : "list-assignee")
                }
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
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(HaloTypography.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(HaloColor.accent)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .accessibilityLabel(String(localized: "Assign", bundle: .module))
            .accessibilityIdentifier("list-assign-\(item.id)")
        }
    }
}

typealias InteractiveMessageCoordinatorPending = InteractiveMessageCoordinator.PendingOperation

/// Failed own operations on a list, with Retry and Discard.
struct ListFailures: View {
    let root: EventID
    let model: any InteractiveListHost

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

/// The whole list: every item, adding, removing (swipe), assigning (to-do lists), closing and reopening.
struct ListDetailSheet: View {
    let root: EventID
    let model: any InteractiveListHost
    var onOpenInChat: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var newItem = ""
    @State private var newDue: DueDay?
    @FocusState private var adding: Bool

    private var state: ListModule.State? {
        guard case .list(let state) = model.interactiveObject(root) else { return nil }
        return state
    }

    var body: some View {
        NavigationStack {
            Group {
                if let state {
                    List {
                        Section {
                            ForEach(state.items.filter { !$0.isChecked }) { item in row(item, in: state) }
                            if !state.isClosed {
                                HStack {
                                    TextField(String(localized: "Add an item", bundle: .module), text: $newItem)
                                        .focused($adding)
                                        .submitLabel(.done)
                                        .onSubmit(add)
                                        .accessibilityIdentifier("list-new-item")
                                    if state.mode == .todo {
                                        DueDateMenu(due: newDue, today: model.interactive.today, text: newItem) { newDue = $0 }
                                            .accessibilityIdentifier("list-new-due")
                                    }
                                    Button(String(localized: "Add", bundle: .module), action: add)
                                        .disabled(!ListModule.isValidText(newItem))
                                        .accessibilityIdentifier("list-add")
                                }
                                .buttonStyle(.borderless)  // each button of the row on its own
                                if let newDue {
                                    DueDateLabel(day: newDue, today: model.interactive.today, isDone: false, isPending: false)
                                }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                                Text(ListText.progress(state))
                                if !state.items.isEmpty {
                                    ProgressView(value: Double(state.checkedCount), total: Double(state.items.count))
                                        .tint(state.checkedCount == state.items.count ? HaloColor.success : HaloColor.accent)
                                        .accessibilityHidden(true)
                                }
                            }
                        } footer: {
                            ListFailures(root: root, model: model)
                        }
                        if state.checkedCount > 0 {
                            Section(String(localized: "Done", bundle: .module)) {
                                ForEach(state.items.filter(\.isChecked)) { item in row(item, in: state) }
                            }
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
                if let onOpenInChat {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(localized: "Show in chat", bundle: .module)) {
                            dismiss()
                            onOpenInChat()
                        }
                        .accessibilityIdentifier("sheet-open-in-chat")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { dismiss() } }
            }
            .onAppear { model.loadMembersIfNeeded() }
        }
    }

    private func row(_ item: ListModule.Item, in state: ListModule.State) -> some View {
        ListItemRow(item: item, root: root, state: state, model: model, compact: false)
            .swipeActions {
                if !state.isClosed {
                    Button(String(localized: "Remove", bundle: .module), role: .destructive) {
                        Task { await model.interactive.removeItem(item, from: root) }
                    }
                }
            }
    }

    private func add() {
        guard ListModule.isValidText(newItem) else { return }
        let text = newItem, due = newDue
        newItem = ""
        newDue = nil
        Task { await model.interactive.addItem(text, due: due, to: root) }
    }
}

/// A new checklist or to-do list, from More → Create.
struct ListComposer: View {
    private enum Field: Hashable { case title, item(Int) }

    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var mode = ListModule.Mode.checklist
    @State private var items = [InteractiveMessageCoordinator.NewItem(text: ""), .init(text: "")]
    @State private var sending = false
    @FocusState private var focused: Field?

    /// What will be sent; a checklist has no due dates.
    private var filled: [InteractiveMessageCoordinator.NewItem] {
        items.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { mode == .todo ? $0 : .init(text: $0.text) }
    }
    private var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !filled.isEmpty && filled.allSatisfy { ListModule.isValidText($0.text) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Title", bundle: .module), text: $title)
                        .focused($focused, equals: .title)
                        .submitLabel(.next)
                        .onSubmit { focused = .item(0) }
                        .accessibilityIdentifier("list-title")
                    Picker(String(localized: "Kind", bundle: .module), selection: $mode) {
                        Text("Checklist", bundle: .module).tag(ListModule.Mode.checklist)
                        Text("To-do", bundle: .module).tag(ListModule.Mode.todo)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("list-mode")
                } footer: {
                    if mode == .todo {
                        Text("To-do lists let you assign items, notify people in the chat and set due dates.", bundle: .module)
                    }
                }
                Section(String(localized: "Items", bundle: .module)) {
                    ForEach(items.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                            HStack {
                                TextField(String(localized: "Item \(index + 1)", bundle: .module), text: $items[index].text)
                                    .focused($focused, equals: .item(index))
                                    .submitLabel(index == items.count - 1 ? .done : .next)
                                    .onSubmit {
                                        if index + 1 < items.count {
                                            focused = .item(index + 1)
                                        } else {
                                            focused = nil
                                        }
                                    }
                                    .accessibilityIdentifier("list-item-field-\(index)")
                                if mode == .todo {
                                    DueDateMenu(due: items[index].due, today: model.interactive.today, text: items[index].text) { items[index].due = $0 }
                                        .accessibilityIdentifier("list-item-due-\(index)")
                                }
                            }
                            if mode == .todo, let due = items[index].due {
                                DueDateLabel(day: due, today: model.interactive.today, isDone: false, isPending: false)
                            }
                        }
                    }
                    .onDelete { offsets in items.remove(atOffsets: offsets); if items.isEmpty { items = [.init(text: "")] } }
                    if items.count < ListModule.maximumItems {
                        Button {
                            items.append(.init(text: ""))
                            focused = .item(items.count - 1)
                        } label: {
                            Label(String(localized: "Add an item", bundle: .module), systemImage: "plus.circle.fill")
                        }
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
            .onAppear { focused = .title }
        }
    }
}

enum ListText {
    static func progress(_ state: ListModule.State) -> String {
        String(localized: "\(state.checkedCount) of \(state.items.count) done", bundle: .module)
    }

    /// A member's display name when the room's members are loaded, else the user ID's local part.
    @MainActor static func name(_ user: UserID, in model: any InteractiveListHost) -> String {
        if let member = model.members.first(where: { $0.user == user }), let name = member.displayName { return name }
        if let name = model.senderNames[user] { return name }
        let raw = user.rawValue.dropFirst()
        return String(raw.prefix { $0 != ":" })
    }
}
#endif
