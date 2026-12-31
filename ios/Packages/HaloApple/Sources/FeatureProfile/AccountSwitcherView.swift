#if canImport(SwiftUI)
import HaloDesignSystem
import HaloFoundation
import SwiftUI

/// One account in the switcher (ADR-0031): what the person recognises it by and whether it needs them.
public struct AccountSwitcherRow: Identifiable, Equatable, Sendable {
    public let id: AccountID
    public var displayName: String?
    public var homeserver: String
    public var avatar: Data?
    /// Chats that need attention in this account; `nil` when not known yet.
    public var unread: Int?
    public var isActive: Bool
    /// The server ended this account's session; choosing it shows sign-in.
    public var needsSignIn: Bool

    public init(
        id: AccountID, displayName: String?, homeserver: String, avatar: Data?, unread: Int?, isActive: Bool, needsSignIn: Bool
    ) {
        self.id = id
        self.displayName = displayName
        self.homeserver = homeserver
        self.avatar = avatar
        self.unread = unread
        self.isActive = isActive
        self.needsSignIn = needsSignIn
    }

    public var title: String { displayName.flatMap { $0.isEmpty ? nil : $0 } ?? id.rawValue }
}

/// What the switcher does; the app carries it out on the account scopes.
public struct AccountSwitcherActions {
    public var rows: @MainActor () -> [AccountSwitcherRow]
    public var select: @MainActor (AccountID) async -> Void
    public var add: @MainActor () -> Void
    public var remove: @MainActor (AccountID) async -> Void
    /// How many messages the server is still to send for an account, which removing it cancels; `nil` when it isn't open.
    public var scheduledMessages: @MainActor (AccountID) -> Int?

    public init(
        rows: @escaping @MainActor () -> [AccountSwitcherRow], select: @escaping @MainActor (AccountID) async -> Void,
        add: @escaping @MainActor () -> Void, remove: @escaping @MainActor (AccountID) async -> Void,
        scheduledMessages: @escaping @MainActor (AccountID) -> Int? = { _ in 0 }
    ) {
        self.rows = rows
        self.select = select
        self.add = add
        self.remove = remove
        self.scheduledMessages = scheduledMessages
    }
}

/// The accounts on this iPhone: switch, add, remove (ADR-0031).
public struct AccountSwitcherView: View {
    private let actions: AccountSwitcherActions
    @Environment(\.dismiss) private var dismiss
    /// Read on every render: the rows follow the app's account list as it changes (a removal finishing, an added account).
    private var rows: [AccountSwitcherRow] { actions.rows() }
    @State private var removing: AccountSwitcherRow?
    @State private var busy = false

    public init(actions: AccountSwitcherActions) { self.actions = actions }

    private func scheduledWarning(_ account: AccountID) -> String {
        switch actions.scheduledMessages(account) {
        case 0: ""
        case let count?:
            "\n\n" + String(localized: "\(count) scheduled messages will be cancelled. If your server can't be reached now, it will still send them.", bundle: .module)
        case nil:
            "\n\n" + String(localized: "Messages it scheduled are cancelled. If its server can't be reached now, it will still send them.", bundle: .module)
        }
    }

    public var body: some View {
        NavigationStack {
            HaloGroupedList {
                Section {
                    ForEach(rows) { row in
                        Button {
                            guard !busy else { return }
                            if row.isActive { dismiss(); return }
                            busy = true
                            Task {
                                await actions.select(row.id)
                                busy = false
                                dismiss()
                            }
                        } label: {
                            AccountSwitcherRowView(row: row)
                        }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("account-\(row.id.rawValue)")
                        .swipeActions(edge: .trailing) {
                            Button(String(localized: "Remove", bundle: .module), role: .destructive) { removing = row }
                        }
                        .contextMenu {
                            Button(String(localized: "Remove account", bundle: .module), systemImage: "trash", role: .destructive) { removing = row }
                        }
                    }
                } footer: {
                    Text("Swipe an account to remove it from this device. App preferences are shared across accounts.", bundle: .module)
                }
                Section {
                    Button {
                        dismiss()
                        actions.add()
                    } label: {
                        Label(String(localized: "Add account", bundle: .module), systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("account-add")
                }
            }
            .navigationTitle(String(localized: "Accounts", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
            .disabled(busy)
            .interactiveDismissDisabled(busy)
            .overlay {
                if busy {
                    ZStack {
                        HaloColor.mediaBackdrop.opacity(0.18).ignoresSafeArea()
                        VStack(spacing: HaloSpacing.s) {
                            ProgressView()
                            Text(removing != nil ? String(localized: "Removing account…", bundle: .module) : String(localized: "Switching…", bundle: .module))
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                        .padding(HaloSpacing.l)
                        .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .haloContrastBorder(cornerRadius: HaloRadius.medium)
                    }
                }
            }
            .alert(
                String(localized: "Remove this account?", bundle: .module),
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                presenting: removing
            ) { row in
                Button(String(localized: "Remove", bundle: .module), role: .destructive) {
                    busy = true
                    Task {
                        await actions.remove(row.id)
                        busy = false
                        if rows.isEmpty { dismiss() }
                    }
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: { row in
                Text(String(localized: "\(row.id.rawValue) is signed out on this device and its messages, keys and drafts here are deleted. Your other accounts stay as they are.", bundle: .module)
                    + scheduledWarning(row.id))
            }
        }
    }
}

private struct AccountSwitcherRowView: View {
    let row: AccountSwitcherRow

    var body: some View {
        HStack(spacing: HaloSpacing.m) {
            AvatarCircle(name: row.title, imageData: row.avatar, size: 44, showsOuterFrame: false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(row.title).font(HaloTypography.bodyEmphasis).lineLimit(1)
                if row.title != row.id.rawValue {
                    Text(row.id.rawValue).font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
                }
                Text(row.homeserver).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
                if row.needsSignIn {
                    Text(String(localized: "Sign in again", bundle: .module)).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.warning)
                }
            }
            Spacer(minLength: HaloSpacing.s)
            if let unread = row.unread, unread > 0 {
                UnreadIndicator(.count(unread))
                    .accessibilityLabel(String(localized: "\(unread) chats need attention", bundle: .module))
            }
            if row.isActive {
                Image(systemName: "checkmark").font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.accent)
                    .accessibilityLabel(String(localized: "Current account", bundle: .module))
            }
        }
        .padding(.vertical, HaloSpacing.xs)
        .contentShape(.rect)
        // One element with a written label, like a chat row: the avatar's letter repeats the name and is not read.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [row.title]
        if row.title != row.id.rawValue { parts.append(row.id.rawValue) }
        parts.append(row.homeserver)
        if row.needsSignIn { parts.append(String(localized: "Sign in again", bundle: .module)) }
        if let unread = row.unread, unread > 0 { parts.append(String(localized: "\(unread) chats need attention", bundle: .module)) }
        if row.isActive { parts.append(String(localized: "Current account", bundle: .module)) }
        return parts.joined(separator: ", ")
    }
}
#endif
