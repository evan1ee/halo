#if canImport(SwiftUI)
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// One awarded badge: the medal large, what it is for, who gave it and when, the recognition message (recipient and admins
/// only), and its status. Admins can revoke it from here.
public struct HaloBadgeDetailView: View {
    @Bindable var model: HaloBadgeRoomViewModel
    let grantID: HaloBadgeGrant.ID
    @State private var revoking = false

    public init(model: HaloBadgeRoomViewModel, grantID: HaloBadgeGrant.ID) {
        self.model = model
        self.grantID = grantID
    }

    public var body: some View {
        ScrollView {
            if let grant = model.grant(grantID) {
                content(grant)
            } else {
                EmptyState(icon: "rosette", title: String(localized: "This badge isn't here any more", bundle: .module))
            }
        }
        .background(HaloColor.bgPrimary)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $revoking) {
            if let grant = model.grant(grantID) {
                HaloBadgeRevokeSheet(model: model, grant: grant)
            }
        }
    }

    private func content(_ grant: HaloBadgeGrant) -> some View {
        let definition = grant.definition.definition
        return VStack(spacing: HaloSpacing.l) {
            HaloBadgeLiveMedal(artwork: definition.artwork, size: 200, treatment: grant.status == .accepted || grant.status == .pending ? .honored : .muted)
                .padding(.top, HaloSpacing.xl)
                .accessibilityHidden(false)
                .accessibilityLabel(HaloBadgeAccessibility.label(name: definition.name, template: definition.artwork.frame,
                                                                 awardedBy: model.name(of: grant.issuer), on: grant.issuedDate))
            VStack(spacing: HaloSpacing.xs) {
                Text(definition.name).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
                if !definition.description.isEmpty {
                    Text(definition.description).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                }
            }
            HaloBadgeStatusChip(status: grant.status)

            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                fact(Text("Awarded to", bundle: .module), Text(model.name(of: grant.recipient)))
                fact(Text("Awarded by", bundle: .module), Text(model.name(of: grant.issuer)))
                fact(Text("Awarded on", bundle: .module), Text(grant.issuedDate, format: .dateTime.day().month().year()))
                if let roomName = model.roomName { fact(Text("Room", bundle: .module), Text(roomName)) }
                if let answered = grant.answeredAt, grant.status == .accepted {
                    fact(Text("Accepted on", bundle: .module), Text(answered.badgeDate, format: .dateTime.day().month().year()))
                }
                if let revocation = grant.revocation {
                    fact(Text("Revoked on", bundle: .module), Text(revocation.at.badgeDate, format: .dateTime.day().month().year()))
                    if let reason = revocation.reason { fact(Text("Reason", bundle: .module), Text(reason)) }
                }
                if model.hasChanged(since: grant) {
                    Label { Text("This badge was changed after it was awarded. You see it as it was given.", bundle: .module) } icon: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
                if model.badge(grant.badgeID)?.isArchived == true {
                    Label { Text("No longer awarded in this room", bundle: .module) } icon: { Image(systemName: "archivebox") }
                        .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
                if grant.isSelfAward {
                    Label { Text("Awarded by its recipient", bundle: .module) } icon: { Image(systemName: "exclamationmark.circle") }
                        .font(HaloTypography.meta).foregroundStyle(HaloColor.warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(HaloSpacing.l)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))

            if let message = grant.message {
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text("Message from \(model.name(of: grant.issuer))", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                    Text(message).font(HaloTypography.body)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(HaloSpacing.l)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
            }

            Text("Badges belong to this room. They can't be traded, sent on, or exchanged for anything.", bundle: .module)
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)

            if model.isAdmin && grant.status.isActive {
                Button(role: .destructive) { revoking = true } label: { Text("Revoke Badge", bundle: .module) }
                    .buttonStyle(.haloDestructive(.regular))
                    .accessibilityIdentifier("badge-revoke")
            }
        }
        .padding(HaloSpacing.l)
    }

    private func fact(_ label: Text, _ value: Text) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                label.font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                Spacer(minLength: HaloSpacing.m)
                value.font(HaloTypography.body).multilineTextAlignment(.trailing)
            }
            // Large text: the value goes under its label instead of being squeezed.
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                label.font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                value.font(HaloTypography.body)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// An award waiting for the recipient: the medal turns in with a sweep of light, then Accept or Decline. Accepting settles the
/// medal into the collection with a success haptic; declining is quiet and asks once. Answering is final; the first answer counts.
public struct HaloBadgePendingView: View {
    @Bindable var model: HaloBadgeRoomViewModel
    let grantID: HaloBadgeGrant.ID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    @State private var detailsShown = false
    @State private var collected = false
    @State private var confirmingDecline = false
    /// Kept once loaded, so the medal stays on screen while it is collected (the grant leaves `pending` when accepted).
    @State private var shown: HaloBadgeGrant?

    public init(model: HaloBadgeRoomViewModel, grantID: HaloBadgeGrant.ID) {
        self.model = model
        self.grantID = grantID
    }

    public var body: some View {
        Group {
            if let grant = shown ?? model.grant(grantID) {
                reveal(grant)
            } else {
                EmptyState(icon: "rosette", title: String(localized: "This award isn't here any more", bundle: .module))
            }
        }
        .background(HaloColor.bgPrimary)
        .navigationBarTitleDisplayMode(.inline)
        .haloFeedback(.success, trigger: collected)
        .haloFeedback(.failure, trigger: model.actionError)
        .task {
            shown = model.grant(grantID)
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 200))  // best-effort: a cancelled wait just reveals
            revealed = true
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 700))  // best-effort: as above
            HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) { detailsShown = true }
        }
    }

    private func reveal(_ grant: HaloBadgeGrant) -> some View {
        let definition = grant.definition.definition
        return ScrollView {
            VStack(spacing: HaloSpacing.l) {
                Text("\(model.name(of: grant.issuer)) awarded you", bundle: .module)
                    .font(HaloTypography.headline).foregroundStyle(HaloColor.textSecondary)
                    .padding(.top, HaloSpacing.xl)
                    .opacity(revealed ? 1 : 0)
                HaloBadgeRevealStage(artwork: definition.artwork, size: 220, revealed: revealed)
                    .scaleEffect(collected && !reduceMotion ? 0.3 : 1)
                    .offset(y: collected && !reduceMotion ? 320 : 0)
                    .opacity(collected ? 0 : 1)
                    .animation(HaloMotion.honorCollect(reduceMotion: reduceMotion), value: collected)
                    .frame(height: 260)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(HaloBadgeAccessibility.label(name: definition.name, template: definition.artwork.frame,
                                                                     awardedBy: model.name(of: grant.issuer), on: grant.issuedDate))
                if collected {
                    Label { Text("Added to your badges", bundle: .module) } icon: { Image(systemName: "checkmark.circle.fill") }
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.success)
                        .transition(HaloMotion.fade)
                        .accessibilityIdentifier("badge-collected")
                }
                VStack(spacing: HaloSpacing.l) {
                    Text(definition.name).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
                    if !definition.description.isEmpty {
                        Text(definition.description).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                    }
                    if let message = grant.message {
                        VStack(alignment: .leading, spacing: HaloSpacing.s) {
                            Text("Message from \(model.name(of: grant.issuer))", bundle: .module)
                                .font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                            Text(message).font(HaloTypography.body)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(HaloSpacing.l)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
                    }
                    if let roomName = model.roomName {
                        Text("Accepted badges show on your profile in \(roomName)", bundle: .module)
                            .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                    }
                    HaloBadgeErrorLine(message: model.actionError)
                    VStack(spacing: HaloSpacing.s) {
                        Button { Task { await accept(grant) } } label: {
                            HStack(spacing: HaloSpacing.s) {
                                if model.isWorking { ProgressView().controlSize(.small) }
                                Text("Accept Badge", bundle: .module)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.haloPrimary)
                        .accessibilityIdentifier("badge-accept")
                        Button { confirmingDecline = true } label: {
                            Text("Decline", bundle: .module).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.haloSecondary)
                        .accessibilityIdentifier("badge-decline")
                    }
                    .disabled(model.isWorking || collected)
                }
                .opacity(detailsShown && !collected ? 1 : 0)
                .allowsHitTesting(detailsShown && !collected)
                .accessibilityHidden(!detailsShown || collected)
                .offset(y: detailsShown || reduceMotion ? 0 : 12)
            }
            .padding(HaloSpacing.l)
        }
        .scrollDisabled(!detailsShown)
        .confirmationDialog(Text("Decline this badge?", bundle: .module), isPresented: $confirmingDecline, titleVisibility: .visible) {
            Button(role: .destructive) {
                Task { if await model.respond(.decline, to: grant) { dismiss() } }
            } label: { Text("Decline", bundle: .module) }
        } message: {
            Text("You can't accept it later. An admin could award it to you again.", bundle: .module)
        }
    }

    private func accept(_ grant: HaloBadgeGrant) async {
        guard await model.respond(.accept, to: grant) else { return }
        HaloMotion.animate(HaloMotion.honorCollect(reduceMotion: reduceMotion)) { collected = true }
        AccessibilityNotification.Announcement(String(localized: "\(grant.name) added to your badges", bundle: .module)).post()
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 600 : 1_100))  // best-effort: a cancelled wait just closes
        dismiss()
    }
}
#endif
