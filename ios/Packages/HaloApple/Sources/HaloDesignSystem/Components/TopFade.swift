import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public extension View {
    /// Content scrolled to the top of a screen fades out under the clock; the floating bar buttons stay as they are.
    ///
    /// Halo's bars have no background and no scroll-edge blur, so without this the clock and battery sit directly on whatever
    /// text or photo passes under them. Apply to the scroll view itself.
    /// `surface` is what the scrolled content lies on, and so fades into.
    func haloTopFade(_ surface: HaloTopFade.Surface = .plain) -> some View {
        modifier(HaloTopFadeModifier(surface: surface))
    }

    /// Says the view is a side column (sidebar or inspector) drawn on the system's glass.
    ///
    /// Such a column has no colour of its own to fade into: the fades drew a white or black band across it. Inside it they
    /// are off and the system's own scroll-edge effect is used.
    func haloGlassColumn(_ isGlassColumn: Bool = true) -> some View {
        environment(\.isGlassColumn, isGlassColumn)
    }
}

extension EnvironmentValues {
    @Entry var isGlassColumn = false
}

/// The shape of `haloTopFade()`, public so a test can pin that the clock's half of the bar stays covered.
public enum HaloTopFade {
    /// The system's own list backgrounds, so the fade has no visible edge where nothing is scrolled under it.
    public enum Surface: Sendable {
        case plain, grouped, bgPrimary, bgSecondary

        var color: Color {
            #if canImport(UIKit)
            switch self {
            case .plain: Color(uiColor: .systemBackground)
            case .grouped: Color(uiColor: .systemGroupedBackground)
            case .bgPrimary: HaloColor.bgPrimary
            case .bgSecondary: HaloColor.bgSecondary
            }
            #else
            switch self {
            case .bgSecondary: HaloColor.bgSecondary
            default: HaloColor.bgPrimary
            }
            #endif
        }
    }

    /// Opacity by position in the bar: 0 is the top of the screen, 1 the bottom of the navigation bar. The status bar takes
    /// about the upper half on an iPhone and the upper third on an iPad.
    public static let stops: [(opacity: Double, location: Double)] = [(0.96, 0), (0.92, 0.42), (0.72, 0.68), (0.28, 0.86), (0, 1)]
}

/// Progressive fade under a bottom floating search pill so scrolling rows melt cleanly behind it.
public enum HaloBottomFade {
    /// Opacity by position from the bottom edge (0) upward to the fade's top edge (1).
    public static let stops: [(opacity: Double, location: Double)] = [(0.96, 0), (0.86, 0.48), (0.38, 0.78), (0, 1)]
}

public extension View {
    /// Content scrolled behind a bottom floating search bar fades softly into `surface`.
    func haloBottomFade(_ surface: HaloTopFade.Surface = .plain) -> some View {
        modifier(HaloBottomFadeModifier(surface: surface))
    }
}

private struct HaloTopFadeModifier: ViewModifier {
    let surface: HaloTopFade.Surface
    @Environment(\.isGlassColumn) private var isGlassColumn
    @Environment(\.haloPaper) private var paper
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(!isGlassColumn, for: .top)
            .overlay(alignment: .top) {
                GeometryReader { proxy in
                    let height = proxy.safeAreaInsets.top
                    Group {
                        if hasBackdrop {
                            if reduceTransparency {
                                gradient(HaloColor.bgPrimary)
                            } else {
                                // No single colour to fade into: blur scrolled messages softly into the screen surface tint.
                                ZStack {
                                    Rectangle().fill(.ultraThinMaterial)
                                    HaloColor.bgPrimary.opacity(0.22)
                                }
                                .mask { gradient(HaloColor.mediaBackdrop) }
                            }
                        } else {
                            gradient(paper ? HaloColor.bgPrimary : surface.color)
                        }
                    }
                    .frame(height: height)
                    .offset(y: -height)
                }
                .opacity(isGlassColumn ? 0 : 1)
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

private struct HaloBottomFadeModifier: ViewModifier {
    let surface: HaloTopFade.Surface
    @Environment(\.isGlassColumn) private var isGlassColumn
    @Environment(\.haloPaper) private var paper

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                GeometryReader { proxy in
                    let height = proxy.safeAreaInsets.bottom + 18
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LinearGradient(
                            stops: HaloBottomFade.stops.map { .init(color: (paper ? HaloColor.bgPrimary : surface.color).opacity($0.opacity), location: $0.location) },
                            startPoint: .bottom, endPoint: .top
                        )
                        .frame(height: height)
                        .offset(y: proxy.safeAreaInsets.bottom)
                    }
                }
                .opacity(isGlassColumn ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}
