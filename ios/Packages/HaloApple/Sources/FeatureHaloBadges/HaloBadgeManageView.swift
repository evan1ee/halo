#if canImport(SwiftUI)
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Room Badge Management (admins): every badge of the room, active then archived, a new badge, and anything that couldn't be
/// verified so nothing disappears silently.
public struct HaloBadgeManageView: View {
    @Bindable var model: HaloBadgeRoomViewModel
    @State private var creating = false

    public init(model: HaloBadgeRoomViewModel) { self.model = model }

    public var body: some View {
        HaloGroupedList {
            if model.canOfferSetUp {
                Section { HaloBadgeSetUpCard(model: model).listRowInsets(EdgeInsets()) }
            }
            Section {
                if model.badges.isEmpty {
                    Text("No badges yet. A badge recognizes something that matters in this room: helping out, a great idea, being there from the start.", bundle: .module)
                        .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
                ForEach(model.badges) { record in
                    NavigationLink { HaloBadgeAdminView(model: model, badgeID: record.badgeID) } label: { row(record) }
                        .accessibilityIdentifier("badge-manage-\(record.badgeID)")
                }
            } header: {
                Text("Badges", bundle: .module)
            }
            if !model.problems.isEmpty {
                Section {
                    ForEach(model.problems, id: \.stateKey) { problem in
                        HaloBadgeProblemRow(problem: problem)
                    }
                } header: {
                    Text("Couldn't be verified", bundle: .module)
                } footer: {
                    Text("These badge records aren't counted. Some may appear once this device has the messages or keys.", bundle: .module)
                }
            }
        }
        .navigationTitle(Text("Manage Badges", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: {
                    Label { Text("New Badge", bundle: .module) } icon: { Image(systemName: "plus") }
                }
                .disabled(!model.isAdmin)
                .accessibilityIdentifier("badge-new")
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { HaloBadgeEditorView(model: model, editing: nil) }
        }
    }

    private func row(_ record: HaloBadgeRecord) -> some View {
        let awarded = model.history(of: record.badgeID).filter { $0.status == .accepted }.count
        return HStack(spacing: HaloSpacing.m) {
            HaloBadgeArt(definition: record.current.definition, size: 44, treatment: record.isArchived ? .muted : .honored)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(record.name).font(HaloTypography.bodyEmphasis)
                Group {
                    if record.isArchived {
                        Text("Archived", bundle: .module)
                    } else {
                        Text("^[\(awarded) holder](inflect: true)", bundle: .module)
                    }
                }
                .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
        }
    }
}

struct HaloBadgeProblemRow: View {
    let problem: HaloBadgeProblem

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(title).font(HaloTypography.body)
                Text(verbatim: problem.stateKey).font(HaloTypography.codeMeta).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
            }
        } icon: {
            Image(systemName: problem.kind == .waitingForKeys || problem.kind == .missing ? "clock" : "exclamationmark.triangle")
                .foregroundStyle(problem.kind == .changed ? HaloColor.danger : HaloColor.warning)
        }
    }

    private var title: String {
        switch problem.kind {
        case .missing: String(localized: "Not on this device yet", bundle: .module)
        case .removed: String(localized: "Removed from the room", bundle: .module)
        case .waitingForKeys: String(localized: "Waiting for encryption keys", bundle: .module)
        case .changed: String(localized: "Doesn't match its record: not counted", bundle: .module)
        case .unproven: String(localized: "Can't be verified: not counted", bundle: .module)
        case .malformed: String(localized: "Unreadable record", bundle: .module)
        case .unknownBadge: String(localized: "Award of a badge not in this room", bundle: .module)
        case .archivedBadge: String(localized: "Awarded after the badge was archived", bundle: .module)
        }
    }
}

/// One badge for its admins: the medal, Award, Edit, Archive, and its full award history.
struct HaloBadgeAdminView: View {
    @Bindable var model: HaloBadgeRoomViewModel
    let badgeID: String
    @State private var awarding = false
    @State private var editing = false
    @State private var confirmingArchive = false
    @State private var revoking: HaloBadgeGrant?

    var body: some View {
        HaloGroupedList {
            if let record = model.badge(badgeID) {
                Section { header(record) }
                Section {
                    let sending = model.sending(of: badgeID)
                    ForEach(sending, id: \.self) { user in
                        HStack {
                            Text(model.name(of: user))
                            Spacer()
                            ProgressView()
                            Text("Sending…", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                    let history = model.history(of: badgeID)
                    if history.isEmpty && sending.isEmpty {
                        Text("Not awarded yet.", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                    ForEach(history) { grant in
                        NavigationLink { HaloBadgeDetailView(model: model, grantID: grant.id) } label: { HaloBadgeHistoryRow(model: model, grant: grant) }
                            .swipeActions {
                                if grant.status.isActive {
                                    Button(role: .destructive) { revoking = grant } label: { Text("Revoke", bundle: .module) }
                                }
                            }
                    }
                } header: {
                    Text("History", bundle: .module)
                }
            }
        }
        .navigationTitle(model.badge(badgeID).map { Text($0.name) } ?? Text("Badge", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let record = model.badge(badgeID), !record.isArchived {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { editing = true } label: { Label { Text("Edit", bundle: .module) } icon: { Image(systemName: "pencil") } }
                        Button(role: .destructive) { confirmingArchive = true } label: {
                            Label { Text("Archive", bundle: .module) } icon: { Image(systemName: "archivebox") }
                        }
                    } label: {
                        Label { Text("More", bundle: .module) } icon: { Image(systemName: "ellipsis.circle") }
                    }
                    .accessibilityIdentifier("badge-admin-more")
                }
            }
        }
        .sheet(isPresented: $awarding) { NavigationStack { HaloBadgeAwardView(model: model, badgeID: badgeID) } }
        .sheet(isPresented: $editing) { NavigationStack { HaloBadgeEditorView(model: model, editing: badgeID) } }
        .sheet(item: $revoking) { grant in HaloBadgeRevokeSheet(model: model, grant: grant) }
        .confirmationDialog(Text("Archive this badge?", bundle: .module), isPresented: $confirmingArchive, titleVisibility: .visible) {
            Button(role: .destructive) { Task { await model.archive(badgeID) } } label: { Text("Archive", bundle: .module) }
        } message: {
            Text("No one can be awarded it any more. Everyone who has it keeps it, and its history stays.", bundle: .module)
        }
    }

    private func header(_ record: HaloBadgeRecord) -> some View {
        VStack(spacing: HaloSpacing.m) {
            HaloBadgeArt(definition: record.current.definition, size: 132, treatment: record.isArchived ? .muted : .honored)
            Text(record.name).font(HaloTypography.title)
            if !record.current.definition.description.isEmpty {
                Text(record.current.definition.description).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Text("Created by \(model.name(of: record.createdBy)) on \(record.createdAt.badgeDate.formatted(date: .abbreviated, time: .omitted))", bundle: .module)
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
            if record.isArchived {
                Text("Archived", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
            } else {
                Button { awarding = true } label: {
                    Label { Text("Award Badge", bundle: .module) } icon: { Image(systemName: "rosette") }
                }
                .buttonStyle(.haloPrimary)
                .accessibilityIdentifier("badge-award")
            }
            HaloBadgeErrorLine(message: model.actionError)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HaloSpacing.m)
    }
}

/// A history row: recipient, issuer, date, status.
struct HaloBadgeHistoryRow: View {
    let model: HaloBadgeRoomViewModel
    let grant: HaloBadgeGrant

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            HStack {
                Text(model.name(of: grant.recipient)).font(HaloTypography.bodyEmphasis)
                Spacer()
                HaloBadgeStatusChip(status: grant.status)
            }
            Text("By \(model.name(of: grant.issuer)) · \(grant.issuedDate.formatted(date: .abbreviated, time: .omitted))", bundle: .module)
                .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            if let reason = grant.revocation?.reason {
                Text("Reason: \(reason)", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Revoke confirmation with an optional reason the recipient sees.
struct HaloBadgeRevokeSheet: View {
    let model: HaloBadgeRoomViewModel
    let grant: HaloBadgeGrant
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""

    var body: some View {
        NavigationStack {
            HaloGroupedForm {
                Section {
                    HStack(spacing: HaloSpacing.m) {
                        HaloBadgeArt(definition: grant.definition.definition, size: 56)
                        VStack(alignment: .leading) {
                            Text(grant.name).font(HaloTypography.bodyEmphasis)
                            Text("Held by \(model.name(of: grant.recipient))", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                }
                Section {
                    TextField(text: $reason, axis: .vertical) { Text("Reason (optional)", bundle: .module) }
                        .lineLimit(2...5)
                        .accessibilityIdentifier("badge-revoke-reason")
                } footer: {
                    HStack(alignment: .top) {
                        Text("\(model.name(of: grant.recipient)) and room admins see the reason. The badge leaves their collection; its history stays.", bundle: .module)
                        Spacer()
                        HaloBadgeCounter(text: reason, limit: HaloBadgeLimits.reason)
                    }
                }
                HaloBadgeErrorLine(message: model.actionError)
            }
            .navigationTitle(Text("Revoke Badge", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel", bundle: .module) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .destructive) {
                        Task { if await model.revoke(grant, reason: reason) { dismiss() } }
                    } label: { Text("Revoke", bundle: .module) }
                    .disabled(model.isWorking || reason.count > HaloBadgeLimits.reason)
                    .accessibilityIdentifier("badge-revoke-confirm")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
