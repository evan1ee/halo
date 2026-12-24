#if canImport(SwiftUI)
import Foundation
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A badge's medal from its definition. Custom images are drawn in their frame with a placeholder until media loading lands.
struct HaloBadgeArt: View {
    let definition: HaloBadgeDefinition
    var size: CGFloat
    var treatment: HaloBadgeMedal.Treatment = .honored

    var body: some View {
        HaloBadgeMedal(artwork: definition.artwork, image: nil, size: size, treatment: treatment)
    }
}

/// A badge in a collection grid: medal, name, and when it was awarded.
struct HaloBadgeTile: View {
    let grant: HaloBadgeGrant
    /// Just accepted: the medal drops into its place with a glow, once.
    var welcome = false
    var treatment: HaloBadgeMedal.Treatment = .honored
    var isInteractive = true
    var welcomed: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = true
    /// Grows with Dynamic Type so the medal keeps its weight next to larger names.
    @ScaledMetric(relativeTo: .caption) private var medalSize: CGFloat = 84

    var body: some View {
        VStack(spacing: HaloSpacing.s) {
            HaloBadgeArt(definition: grant.definition.definition, size: min(medalSize, 140), treatment: treatment)
                .background {
                    Circle()
                        .fill(HaloColor.warning.opacity(0.35))
                        .blur(radius: 14)
                        .scaleEffect(1.3)
                        .opacity(welcome && landed ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .scaleEffect(landed || reduceMotion ? 1 : 1.6)
                .offset(y: landed || reduceMotion ? 0 : -60)
                .opacity(landed ? 1 : 0)
                .task(id: welcome) {
                    guard welcome else { return }
                    landed = false
                    try? await Task.sleep(for: .milliseconds(350))  // best-effort: a cancelled wait just lands
                    HaloMotion.animate(HaloMotion.honorCollect(reduceMotion: reduceMotion)) { landed = true }
                    try? await Task.sleep(for: .seconds(2))  // best-effort: as above
                    HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) { welcomed() }
                }
            Text(grant.definition.definition.name)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(grant.issuedDate, format: .dateTime.month(.abbreviated).year())
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HaloSpacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HaloBadgeAccessibility.label(name: grant.definition.definition.name, template: grant.definition.definition.artwork.frame))
        .accessibilityAddTraits(isInteractive ? .isButton : [])
    }
}

/// A status capsule for history rows.
struct HaloBadgeStatusChip: View {
    let status: HaloBadgeGrant.Status

    var body: some View {
        Text(title)
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(tint)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xxs)
            .background(tint.opacity(0.14), in: Capsule())
    }

    private var title: String {
        switch status {
        case .pending: String(localized: "Waiting", bundle: .module)
        case .accepted: String(localized: "Accepted", bundle: .module)
        case .declined: String(localized: "Declined", bundle: .module)
        case .revoked: String(localized: "Revoked", bundle: .module)
        case .duplicate: String(localized: "Duplicate", bundle: .module)
        }
    }

    private var tint: Color {
        switch status {
        case .pending: HaloColor.warning
        case .accepted: HaloColor.success
        case .declined, .duplicate: HaloColor.textSecondary
        case .revoked: HaloColor.danger
        }
    }
}

/// A line of secondary text under a form: an action's problem.
struct HaloBadgeErrorLine: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.danger)
                .accessibilityIdentifier("badge-error")
        }
    }
}

/// A text field's count against its limit, red once over.
struct HaloBadgeCounter: View {
    let text: String
    let limit: Int

    var body: some View {
        Text(verbatim: "\(text.count)/\(limit)")
            .font(HaloTypography.caption.monospacedDigit())
            .foregroundStyle(text.count > limit ? HaloColor.danger : HaloColor.textSecondary)
            .accessibilityHidden(true)
    }
}

extension HaloBadgeGrant {
    var issuedDate: Date { Date(timeIntervalSince1970: TimeInterval(issuedAt) / 1000) }
    var name: String { definition.definition.name }
}

extension HaloBadgeRecord {
    var name: String { current.definition.name }
}

extension Int64 {
    var badgeDate: Date { Date(timeIntervalSince1970: TimeInterval(self) / 1000) }
}
#endif
