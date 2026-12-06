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
            HaloBadgeArt(definition: definition, size: 200, treatment: grant.status == .accepted || grant.status == .pending ? .honored : .muted)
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
                    .buttonStyle(.haloSecondary)
                    .accessibilityIdentifier("badge-revoke")
            }
        }
        .padding(HaloSpacing.l)
    }

    private func fact(_ label: Text, _ value: Text) -> some View {
        HStack(alignment: .firstTextBaseline) {
            label.font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            Spacer(minLength: HaloSpacing.m)
            value.font(HaloTypography.body).multilineTextAlignment(.trailing)
        }
    }
}

/// An award waiting for the recipient: the reveal, then Accept or Decline. Answering is final; the first answer counts.
public struct HaloBadgePendingView: View {
    @Bindable var model: HaloBadgeRoomViewModel
    let grantID: HaloBadgeGrant.ID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    @State private var confirmingDecline = false

    public init(model: HaloBadgeRoomViewModel, grantID: HaloBadgeGrant.ID) {
        self.model = model
        self.grantID = grantID
    }

    public var body: some View {
        Group {
            if let grant = model.grant(grantID) {
                reveal(grant)
            } else {
                EmptyState(icon: "rosette", title: String(localized: "This award isn't here any more", bundle: .module))
            }
        }
        .background(HaloColor.bgPrimary)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) { revealed = true } }
    }

    private func reveal(_ grant: HaloBadgeGrant) -> some View {
        let definition = grant.definition.definition
        return ScrollView {
            VStack(spacing: HaloSpacing.l) {
                Text("\(model.name(of: grant.issuer)) awarded you", bundle: .module)
                    .font(HaloTypography.headline).foregroundStyle(HaloColor.textSecondary)
                    .padding(.top, HaloSpacing.xl)
                HaloBadgeArt(definition: definition, size: 220)
                    .scaleEffect(revealed || reduceMotion ? 1 : 0.6)
                    .opacity(revealed ? 1 : 0)
                    .accessibilityHidden(false)
                    .accessibilityLabel(HaloBadgeAccessibility.label(name: definition.name, template: definition.artwork.frame,
                                                                     awardedBy: model.name(of: grant.issuer), on: grant.issuedDate))
                Text(definition.name).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
                if !definition.description.isEmpty {
                    Text(definition.description).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                }
                if let message = grant.message {
                    Text(message)
                        .font(HaloTypography.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(HaloSpacing.l)
                        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
                }
                if model.roomName != nil {
                    Text("Accepted badges show on your profile in \(model.roomName ?? "")", bundle: .module)
                        .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                }
                HaloBadgeErrorLine(message: model.actionError)
                VStack(spacing: HaloSpacing.s) {
                    Button {
                        Task { if await model.respond(.accept, to: grant) { dismiss() } }
                    } label: {
                        Text("Accept Badge", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloPrimary)
                    .accessibilityIdentifier("badge-accept")
                    Button { confirmingDecline = true } label: {
                        Text("Decline", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloSecondary)
                    .accessibilityIdentifier("badge-decline")
                }
                .disabled(model.isWorking)
            }
            .padding(HaloSpacing.l)
        }
        .confirmationDialog(Text("Decline this badge?", bundle: .module), isPresented: $confirmingDecline, titleVisibility: .visible) {
            Button(role: .destructive) {
                Task { if await model.respond(.decline, to: grant) { dismiss() } }
            } label: { Text("Decline", bundle: .module) }
        } message: {
            Text("You can't accept it later. An admin could award it to you again.", bundle: .module)
        }
    }
}
#endif
