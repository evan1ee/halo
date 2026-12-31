#if canImport(UIKit)
import SwiftUI
import UIKit
#endif
import Testing
@testable import HaloDesignSystem

@Suite("Top fade")
struct TopFadeTests {
    @Test("content is nearly gone behind the clock and fully there at the bottom of the bar")
    func coversTheClock() {
        let stops = HaloTopFade.stops
        #expect(stops.filter { $0.location <= 0.42 }.allSatisfy { $0.opacity >= 0.9 })
        #expect(stops.last?.opacity == 0 && stops.last?.location == 1)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
    }

    @Test("bottom fade starts strong behind the search pill and fades monotonically to clear")
    func bottomFadeCoversSearchArea() {
        let stops = HaloBottomFade.stops
        #expect(stops.first.map { $0.location == 0 && $0.opacity >= 0.9 } == true)
        #expect(stops.last.map { $0.location == 1 && $0.opacity == 0 } == true)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
    }

    #if canImport(UIKit)
    @MainActor
    @Test("a side column on glass gets no band of colour at its bottom, a full screen does")
    func noBandOnGlassColumn() throws {
        // Drawn on solid blue: a picture with nothing in it can come back with the previous picture's pixels.
        func bottomRed(glass: Bool) throws -> UInt8 {
            let view = Color(red: 0, green: 0, blue: 1).haloBottomFade().haloGlassColumn(glass)
                .frame(width: 20, height: 100)
                .environment(\.colorScheme, .light)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let context = try #require(CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            // The bitmap's origin is its bottom left corner, so this keeps the bottom row's first pixel.
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let pixel = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            return pixel[0]
        }
        let screen = try bottomRed(glass: false)
        let column = try bottomRed(glass: true)
        #expect(screen > 200)
        #expect(column < 20)
    }
    #endif
}
