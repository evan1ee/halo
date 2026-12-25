#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A Halo Badge notice in the chat (ADR-0033): a compact chip, not the plain text other apps show. It names neither the badge
/// nor the message (only recipients and admins see those, on the Badges page), and says "couldn't be verified" when the
/// award it points at isn't an anchored award of this room.
struct BadgeNoticeRow<Footer: View>: View {
    let row: TimelineRow
    let notice: HaloBadgeNoticeRef
    let model: TimelineViewModel
    let bubbleCorners: HaloBubbleCorners
    let showsFooter: Bool
    let footer: Footer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        row: TimelineRow,
        notice: HaloBadgeNoticeRef,
        model: TimelineViewModel,
        bubbleCorners: HaloBubbleCorners = .uniform,
        showsFooter: Bool = false,
        @ViewBuilder footer: () -> Footer
    ) {
        self.row = row
        self.notice = notice
        self.model = model
        self.bubbleCorners = bubbleCorners
        self.showsFooter = showsFooter
        self.footer = footer()
    }

    private var sender: UserID? { row.senderID.flatMap { try? UserID($0) } }  // best-effort: no sender reads "Someone"
    private var me: UserID? { model.badges.me ?? model.interactive.ownUserID }
    private var isForMe: Bool { me.map(notice.recipients.contains) ?? false }
    private var status: TimelineBadgeModel.Status { model.badges.status(of: notice.award) }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Button { model.badges.open?() } label: {
                HStack(spacing: HaloSpacing.s) {
                    Image(systemName: status == .unverified ? "exclamationmark.triangle" : "rosette")
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(status == .unverified ? HaloColor.textSecondary : HaloColor.warning)
                        .symbolEffect(.bounce, value: !reduceMotion && status == .verified && isForMe)
                    VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                        title.font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.textPrimary)
                        subtitle.font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                    if model.badges.open != nil, status != .unverified {
                        Spacer(minLength: HaloSpacing.s)
                        Image(systemName: "chevron.forward").font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(ScrollFriendlyTapButtonStyle())
            .disabled(model.badges.open == nil)
            .accessibilityElement(children: .combine)
            .accessibilityHint(model.badges.open == nil ? "" : String(localized: "Opens this room's badges", bundle: .module))
            .accessibilityIdentifier("badge-notice")

            if showsFooter {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    footer
                }
            }
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, HaloSpacing.s)
        .padding(.bottom, showsFooter ? 7 : HaloSpacing.s)
        .frame(maxWidth: 320, alignment: .leading)
        .background(HaloBubbleFill(isOwn: row.style == .ownMessage), in: bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .task(id: notice.award) { await model.badges.check(notice.award) }
    }

    private var senderName: String {
        guard let sender else { return String(localized: "Someone", bundle: .module) }
        return model.cardName(of: sender)
    }

    private var title: Text {
        if status == .unverified { return Text("Badge notice", bundle: .module) }
        if row.style == .ownMessage { return Text("You awarded a badge", bundle: .module) }
        if isForMe { return Text("\(senderName) awarded you a badge", bundle: .module) }
        return Text("\(senderName) awarded a badge", bundle: .module)
    }

    private var subtitle: Text {
        switch status {
        case .checking: Text("Checking…", bundle: .module)
        case .unverified: Text("This award couldn't be verified.", bundle: .module)
        case .verified where isForMe: Text("Tap to see it and accept or decline.", bundle: .module)
        case .verified: Text("Recognized in this room", bundle: .module)
        }
    }
}

extension BadgeNoticeRow where Footer == EmptyView {
    init(
        row: TimelineRow,
        notice: HaloBadgeNoticeRef,
        model: TimelineViewModel,
        bubbleCorners: HaloBubbleCorners = .uniform
    ) {
        self.init(row: row, notice: notice, model: model, bubbleCorners: bubbleCorners, showsFooter: false) { EmptyView() }
    }
}
#endif
