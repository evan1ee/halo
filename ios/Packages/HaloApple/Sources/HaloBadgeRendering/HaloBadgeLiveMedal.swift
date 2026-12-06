#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A medal for large, featured places (detail, reveal): its light follows the device's tilt and it leans a few degrees with
/// the hand, like a real medal catching the light. Under Reduce Motion it is the still medal.
public struct HaloBadgeLiveMedal: View {
    let template: HaloBadgeTemplate
    let content: HaloBadgeMedal.Content?
    let size: CGFloat
    let treatment: HaloBadgeMedal.Treatment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(template: HaloBadgeTemplate, content: HaloBadgeMedal.Content? = nil, size: CGFloat, treatment: HaloBadgeMedal.Treatment = .honored) {
        self.template = template
        self.content = content
        self.size = size
        self.treatment = treatment
    }

    public init(artwork: HaloBadgeArtwork, image: Image? = nil, size: CGFloat, treatment: HaloBadgeMedal.Treatment = .honored) {
        self.init(template: artwork.frame, content: image.map(HaloBadgeMedal.Content.image), size: size, treatment: treatment)
    }

    public var body: some View {
        if reduceMotion || treatment == .muted {
            HaloBadgeMedal(template: template, content: content, size: size, treatment: treatment)
        } else {
            TiltingMedal(template: template, content: content, size: size)
        }
    }
}

#if canImport(CoreMotion)
private struct TiltingMedal: View {
    let template: HaloBadgeTemplate
    let content: HaloBadgeMedal.Content?
    let size: CGFloat
    private let tilt = HaloBadgeTilt.shared

    var body: some View {
        let roll = tilt.roll, pitch = tilt.pitch
        HaloBadgeMedal(template: template, content: content, size: size, sheen: 0.32 + CGFloat(roll + pitch) * 0.28)
            .rotation3DEffect(.degrees(roll * 9), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(-pitch * 7), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .animation(HaloMotion.honorTilt, value: roll)
            .animation(HaloMotion.honorTilt, value: pitch)
            .onAppear { tilt.start() }
            .onDisappear { tilt.stop() }
    }
}
#else
private struct TiltingMedal: View {
    let template: HaloBadgeTemplate
    let content: HaloBadgeMedal.Content?
    let size: CGFloat

    var body: some View { HaloBadgeMedal(template: template, content: content, size: size) }
}
#endif

/// The reveal of a newly awarded badge: the medal turns in from edge-on, overshoots a touch and settles while a band of light
/// sweeps across it, with a soft halo behind. `revealed` drives it; under Reduce Motion the medal simply fades in.
public struct HaloBadgeRevealStage: View {
    let template: HaloBadgeTemplate
    let content: HaloBadgeMedal.Content?
    let size: CGFloat
    let revealed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep: CGFloat = -0.4
    @State private var settled = false

    public init(artwork: HaloBadgeArtwork, image: Image? = nil, size: CGFloat, revealed: Bool) {
        template = artwork.frame
        content = image.map(HaloBadgeMedal.Content.image)
        self.size = size
        self.revealed = revealed
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [HaloBadgeMaterialStyle.glow(template.material).opacity(0.55), .clear],
                                     center: .center, startRadius: size * 0.2, endRadius: size * 0.85))
                .frame(width: size * 1.7, height: size * 1.7)
                .scaleEffect(revealed && !reduceMotion ? 1 : 0.6)
                .opacity(revealed ? 1 : 0)
                .accessibilityHidden(true)
            Group {
                if settled {
                    HaloBadgeLiveMedal(template: template, content: content, size: size)
                } else {
                    HaloBadgeMedal(template: template, content: content, size: size, sheen: reduceMotion ? 0.32 : sweep)
                }
            }
            .rotation3DEffect(.degrees(revealed || reduceMotion ? 0 : 95), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            .scaleEffect(revealed || reduceMotion ? 1 : 0.55)
            .opacity(revealed ? 1 : 0)
        }
        .animation(HaloMotion.honorReveal(reduceMotion: reduceMotion), value: revealed)
        .onChange(of: revealed, initial: true) { _, isRevealed in
            guard isRevealed else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))  // best-effort: a cancelled reveal just settles
                HaloMotion.animate(HaloMotion.honorSweep(reduceMotion: reduceMotion)) { sweep = 1.3 }
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 1_150))  // best-effort: as above
                settled = true
            }
        }
    }
}
#endif
