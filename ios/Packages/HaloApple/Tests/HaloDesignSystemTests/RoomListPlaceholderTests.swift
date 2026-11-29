#if canImport(SwiftUI) && canImport(UIKit)
import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

/// The chat list shows a placeholder for a moment at launch. It has to look like the list that replaces it, or the swap
/// reads as a flash (founder report on iPhone, M19-9).
@Suite("Room list placeholder")
@MainActor
struct RoomListPlaceholderTests {
    @Test("the placeholder sits on the plain list's background, not an inset card on grey", arguments: [UIUserInterfaceStyle.light, .dark])
    func background(style: UIUserInterfaceStyle) throws {
        let size = CGSize(width: 390, height: 600)
        let host = UIHostingController(rootView: LoadingState(.roomList()))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in host.view.layer.render(in: context.cgContext) }
        let expected: [UInt8] = style == .dark ? [0, 0, 0] : [255, 255, 255]
        // The left margin beside the rows, and the space under the last one.
        for point in [CGPoint(x: 4, y: 120), CGPoint(x: 4, y: 300), CGPoint(x: 195, y: 590)] {
            let colour = try rgb(of: image, at: point)
            #expect(zip(colour, expected).allSatisfy { abs(Int($0) - Int($1)) <= 3 }, "\(style.rawValue) at \(point): \(colour)")
        }
    }

    private func rgb(of image: UIImage, at point: CGPoint) throws -> [UInt8] {
        let pixel = try #require(image.cgImage?.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
        var data = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Array(data.prefix(3))
    }
}
#endif
