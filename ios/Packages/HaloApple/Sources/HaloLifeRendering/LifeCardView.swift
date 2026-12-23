import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The card for one LifeShare message: dispatches by payload, or shows a hint when the schema is newer than this Halo reads.
public struct LifeCardView: View {
    private let content: LifeTimelineContent
    private let isOwn: Bool
    private let isSuperseded: Bool

    /// `isOwn`: the viewer sent it (tinted like an own bubble). `isSuperseded`: a later revision of the same snapshot exists, so the card carries an "Updated" badge.
    public init(content: LifeTimelineContent, isOwn: Bool, isSuperseded: Bool = false) {
        self.content = content
        self.isOwn = isOwn
        self.isSuperseded = isSuperseded
    }

    public var body: some View {
        card
            .environment(\.lifeCardIsOwn, isOwn)
            .environment(\.lifeCardIsSuperseded, isSuperseded)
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

    var body: some View {
        Label {
            Text("Update Halo to see this card", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
        } icon: {
            Image(systemName: "arrow.down.app")
                .foregroundStyle(HaloColor.accent)
        }
        .padding(HaloSpacing.m)
        .frame(maxWidth: LifeCardMetrics.maxWidth, alignment: .leading)
        .background(HaloBubbleFill(isOwn: isOwn),
                    in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .haloBackdropBase(cornerRadius: HaloRadius.bubble)
        .accessibilityElement(children: .combine)
    }
}
