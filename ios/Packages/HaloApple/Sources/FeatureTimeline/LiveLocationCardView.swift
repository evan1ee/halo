#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Renders an MSC3488/MSC3672 live location beacon (`m.beacon_info` + latest `m.beacon`).
struct LiveLocationCardView<Footer: View>: View {
    let live: TimelineRow.LiveLocation
    let isOwn: Bool
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let onStop: (() -> Void)?
    let footer: Footer

    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        live: TimelineRow.LiveLocation,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        showsFooter: Bool = false,
        onStop: (() -> Void)? = nil,
        @ViewBuilder footer: () -> Footer
    ) {
        self.live = live
        self.isOwn = isOwn
        self.bubbleCorners = bubbleCorners
        self.senderName = senderName
        self.showsFooter = showsFooter
        self.onStop = onStop
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            if let senderName {
                Text(senderName)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
            }

            HStack(spacing: HaloSpacing.s) {
                HaloStatusPill(
                    live.isActive
                        ? String(localized: "Live", bundle: .module)
                        : String(localized: "Ended", bundle: .module),
                    tone: live.isActive ? .teal : .indigo
                )
                Text(live.title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: HaloSpacing.xs)
            }

            if let updated = live.lastUpdatedAt {
                Text("Updated \(updated, style: .relative) ago", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            } else if live.isActive {
                Text("Waiting for location…", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }

            if let subtitle = live.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .lineLimit(1)
            }

            if live.mapsURL != nil || (live.isOwn && live.isActive && onStop != nil) {
                HStack(spacing: HaloSpacing.s) {
                    if let mapsURL = live.mapsURL {
                        Button {
                            openURL(mapsURL)
                        } label: {
                            Label(String(localized: "Open in Maps", bundle: .module), systemImage: "map.fill")
                        }
                        .buttonStyle(.haloSecondary(.small))
                        .accessibilityIdentifier("open-live-location-maps")
                    }
                    if live.isOwn && live.isActive, let onStop {
                        Button(String(localized: "Stop sharing", bundle: .module), role: .destructive, action: onStop)
                            .buttonStyle(.haloSecondary(.small))
                            .accessibilityIdentifier("stop-live-location-card")
                    }
                }
            }

            if showsFooter {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    footer
                }
            }
        }
        .padding(HaloSpacing.s)
        .frame(maxWidth: horizontalSizeClass == .regular ? 320 : .infinity, alignment: .leading)
        .background(HaloBubbleFill(isOwn: isOwn))
        .clipShape(bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-location-card")
    }
}

/// Persistent top banner shown while this device is actively sharing a foreground live location.
struct LiveLocationActiveBanner: View {
    let share: LiveLocationCoordinator.ActiveShare
    let isStopping: Bool
    let now: Date
    let onStop: () -> Void

    private var message: String {
        if share.isPaused {
            return String(localized: "Live location paused while Halo is in the background", bundle: .module)
        }
        if share.isDelayed {
            return String(localized: "Live location update delayed — retrying", bundle: .module)
        }
        let remaining = LiveLocationSharePolicy.remainingMinutes(until: share.expiresAt, from: now)
        return String(localized: "Sharing live location while Halo is open · \(remaining) min left", bundle: .module)
    }

    var body: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: share.isPaused ? "location.slash.fill" : "location.fill")
                .foregroundStyle(share.isDelayed ? HaloColor.warning : HaloColor.accent)
                .accessibilityHidden(true)
            Text(message)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .lineLimit(2)
            Spacer(minLength: HaloSpacing.xs)
            if isStopping {
                ProgressView().controlSize(.small)
            } else {
                Button(String(localized: "Stop", bundle: .module), role: .destructive, action: onStop)
                    .buttonStyle(.haloSecondary(.small))
                    .accessibilityIdentifier("stop-live-location-banner")
            }
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s)
        .background(HaloColor.bgElevated)
        .overlay(alignment: .bottom) {
            Divider()
        }
        .accessibilityIdentifier("live-location-active-banner")
    }
}
#endif
