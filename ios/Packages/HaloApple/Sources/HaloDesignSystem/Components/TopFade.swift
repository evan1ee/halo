import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public extension View {
    /// Content scrolled to the top of a screen fades out under the clock; the floating bar buttons stay as they are.
    ///
    /// Halo's bars have no background and no scroll-edge blur, so without this the clock and battery sit directly on whatever
    /// text or photo passes under them. Apply to the scroll view itself.
    ///
    /// - Parameter surface: what the scrolled content lies on, and so fades into.
    func haloTopFade(_ surface: HaloTopFade.Surface = .plain) -> some View {
        modifier(HaloTopFadeModifier(surface: surface))
    }
}

/// The shape of `haloTopFade()`, public so a test can pin that the clock's half of the bar stays covered.
public enum HaloTopFade {
    /// The system's own list backgrounds, so the fade has no visible edge where nothing is scrolled under it.
    public enum Surface: Sendable {
        case plain, grouped

        var color: Color {
            #if canImport(UIKit)
            switch self {
            case .plain: Color(uiColor: .systemBackground)
            case .grouped: Color(uiColor: .systemGroupedBackground)
            }
            #else
            HaloColor.bgPrimary
            #endif
        }
    }

    /// Opacity by position in the bar: 0 is the top of the screen, 1 the bottom of the navigation bar. The status bar takes
    /// about the upper half on an iPhone and the upper third on an iPad.
    public static let stops: [(opacity: Double, location: Double)] = [(0.96, 0), (0.9, 0.42), (0.55, 0.62), (0, 1)]
}

private struct HaloTopFadeModifier: ViewModifier {
    let surface: HaloTopFade.Surface
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(true, for: .top)
            .overlay(alignment: .top) {
                GeometryReader { proxy in
                    let height = proxy.safeAreaInsets.top
                    Group {
                        if hasBackdrop {
                            if reduceTransparency {
                                gradient(HaloColor.bgPrimary)
                            } else {
                                // No single colour to fade into: the messages blur into whatever the chat's backdrop shows there.
                                Rectangle().fill(.ultraThinMaterial).mask { gradient(HaloColor.mediaBackdrop) }
                            }
                        } else {
                            gradient(surface.color)
                        }
                    }
                    .frame(height: height)
                    .offset(y: -height)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }

    private func gradient(_ color: Color) -> LinearGradient {
        LinearGradient(
            stops: HaloTopFade.stops.map { .init(color: color.opacity($0.opacity), location: $0.location) },
            startPoint: .top, endPoint: .bottom
        )
    }
}
