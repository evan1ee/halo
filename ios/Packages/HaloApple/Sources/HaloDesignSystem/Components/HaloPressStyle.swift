import SwiftUI

/// The press state for Halo's own tappable tiles and rows, in place of `.plain`. A tile shrinks a little and dims; a
/// full-width row only dims, so its text doesn't move. A tile on interactive glass takes the row style too: the
/// glass already grows under the finger. Reduce Motion keeps the dim and drops the shrink.
///
/// Not for message content in the timeline: a press effect there flashes as a scroll begins.
public struct HaloPressStyle: ButtonStyle {
    public enum Shape: Sendable { case tile, row }

    static let tileScale = 0.96
    static let pressedOpacity = 0.7

    static func scale(_ shape: Shape, pressed: Bool, reduceMotion: Bool) -> Double {
        pressed && shape == .tile && !reduceMotion ? tileScale : 1
    }

    static func opacity(pressed: Bool, enabled: Bool) -> Double {
        if !enabled { return 0.5 }
        return pressed ? pressedOpacity : 1
    }

    private let shape: Shape

    public init(_ shape: Shape) { self.shape = shape }

    public func makeBody(configuration: Configuration) -> some View {
        PressBody(shape: shape, configuration: configuration)
    }

    private struct PressBody: View {
        let shape: Shape
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                // The whole label takes the tap, spacers included, as a row in a list is expected to.
                .contentShape(.rect)
                .opacity(HaloPressStyle.opacity(pressed: configuration.isPressed, enabled: isEnabled))
                .scaleEffect(HaloPressStyle.scale(shape, pressed: configuration.isPressed, reduceMotion: reduceMotion))
                .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}

public extension ButtonStyle where Self == HaloPressStyle {
    /// Tiles, cards, chips and icon buttons.
    static var haloPress: HaloPressStyle { HaloPressStyle(.tile) }
    /// Full-width rows, and tiles on interactive glass.
    static var haloPressRow: HaloPressStyle { HaloPressStyle(.row) }
}
