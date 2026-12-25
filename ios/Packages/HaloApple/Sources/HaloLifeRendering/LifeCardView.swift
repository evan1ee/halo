import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The card for one LifeShare message: dispatches by payload, or shows a hint when the schema is newer than this Halo reads.
public struct LifeCardView: View {
    private let content: LifeTimelineContent
    private let isOwn: Bool
    private let isSuperseded: Bool
    private let bubbleCorners: HaloBubbleCorners
    private let senderName: String?
    private let footer: AnyView?
    @Environment(\.colorScheme) private var colorScheme

    /// `isOwn`: the viewer sent it (tinted like an own bubble). `isSuperseded`: a later revision of the same snapshot exists, so the card carries an "Updated" badge.
    public init(
        content: LifeTimelineContent,
        isOwn: Bool,
        isSuperseded: Bool = false,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        footer: AnyView? = nil
    ) {
        self.content = content
        self.isOwn = isOwn
        self.isSuperseded = isSuperseded
        self.bubbleCorners = bubbleCorners
        self.senderName = senderName
        self.footer = footer
    }

    private var hasOuterShell: Bool {
        senderName != nil || footer != nil
    }

    public var body: some View {
        let configuredCard = card
            .environment(\.lifeCardIsOwn, isOwn)
            .environment(\.lifeCardIsSuperseded, isSuperseded)
            .environment(\.lifeCardBubbleCorners, bubbleCorners)
            .environment(\.lifeCardHasOuterShell, hasOuterShell)

        Group {
            if hasOuterShell {
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    if let senderName {
                        Text(senderName)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(AvatarTint.senderColor(for: senderName, dark: colorScheme == .dark))
                            .lineLimit(1)
                            .accessibilityRespondsToUserInteraction(false)
                    }
                    configuredCard
                    if let footer {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            footer
                        }
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, senderName != nil ? 7 : HaloSpacing.m)
                .padding(.bottom, footer != nil ? 7 : HaloSpacing.m)
                .frame(maxWidth: LifeCardMetrics.maxWidth, alignment: .leading)
                .background(HaloBubbleFill(isOwn: isOwn), in: bubbleCorners.shape)
                .haloBackdropBase(corners: bubbleCorners)
                .haloContrastBorder(corners: bubbleCorners)
            } else {
                configuredCard
            }
        }
        .accessibilityIdentifier(identifier)
    }

    /// `life-card-sleep`, `life-card-newer`, … for UI tests.
    private var identifier: String {
        if case .snapshot(let snapshot) = content { "life-card-\(snapshot.signal.rawValue)" } else { "life-card-newer" }
    }

    @ViewBuilder
    private var card: some View {
        switch content {
        case .snapshot(let snapshot):
            switch snapshot.payload {
            case .sleep: SleepCardView(snapshot: snapshot)
            case .activity: ActivityCardView(snapshot: snapshot)
            case .workout: WorkoutCardView(snapshot: snapshot)
            case .recap: DailyRecapCardView(snapshot: snapshot)
            }
        case .newerVersion:
            NewerVersionCardView(isOwn: isOwn)
        }
    }
}

/// Shown for a card whose schema is newer than this version of Halo understands.
struct NewerVersionCardView: View {
    let isOwn: Bool
    @Environment(\.lifeCardBubbleCorners) private var bubbleCorners
    @Environment(\.lifeCardHasOuterShell) private var hasOuterShell

    var body: some View {
        let label = Label {
            Text("Update Halo to see this card", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
        } icon: {
            Image(systemName: "arrow.down.app")
                .foregroundStyle(HaloColor.accent)
        }
        .accessibilityElement(children: .combine)

        if hasOuterShell {
            label
        } else {
            label
                .padding(HaloSpacing.m)
                .frame(maxWidth: LifeCardMetrics.maxWidth, alignment: .leading)
                .background(HaloBubbleFill(isOwn: isOwn), in: bubbleCorners.shape)
                .haloBackdropBase(corners: bubbleCorners)
                .haloContrastBorder(corners: bubbleCorners)
        }
    }
}
