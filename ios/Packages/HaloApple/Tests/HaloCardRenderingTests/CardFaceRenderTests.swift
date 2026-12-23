import Foundation
import HaloDomain
import SwiftUI
import Testing
import UIKit
@testable import HaloCardRendering

/// Renders the card face in every status, light and dark, at the default and the largest accessibility text size, with long
/// German-length text: nothing may fail to lay out, and the face grows rather than clips at accessibility sizes. With
/// `HALO_CARD_RENDER_DIR` set (`TEST_RUNNER_HALO_CARD_RENDER_DIR` through xcodebuild) the images are written there for a look.
@MainActor
@Suite("Card face rendering")
struct CardFaceRenderTests {
    private func model(_ status: CardModule.Status) -> CardFaceModel {
        CardFaceModel(
            title: "Frühstück im Bett mit frischen Brötchen und Kaffee", description: "Ein ganzer Sonntagmorgen ohne Wecker, mit allem, was dazugehört.",
            emoji: "🥞", category: .experience, artwork: .sunrise, issuer: "Alexandra Schmidt-Hoffmann", recipient: "You",
            expiresAt: Date(timeIntervalSince1970: 1_900_000_000), status: status,
            waitingFor: status == .redeemed ? "Alexandra Schmidt-Hoffmann" : (status == .fulfilled ? "You" : nil))
    }

    private func render(_ status: CardModule.Status, scheme: ColorScheme, size: DynamicTypeSize) -> UIImage? {
        let view = HaloCardFace(model(status))
            .frame(width: 360)
            .padding(12)
            .background(scheme == .dark ? Color.black : Color.white)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, size)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.uiImage
    }

    /// Brightness of one pixel, 0 to 1. `point` is in the image's points.
    private func brightness(_ image: UIImage, at point: CGPoint) throws -> Double {
        let source = try #require(image.cgImage)
        let pixel = try #require(source.cropping(to: CGRect(x: point.x * image.scale, y: point.y * image.scale, width: 1, height: 1)))
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return rgba.prefix(3).reduce(0) { $0 + Double($1) } / (3 * 255)
    }

    @Test("the declined and withdrawn ribbon runs from one side of the card to the other, not clipped to a wedge",
          arguments: [CardModule.Status.rejected, .cancelled])
    func ribbonCrossesTheCard(status: CardModule.Status) throws {
        let card = CardFaceModel(title: "x", description: nil, emoji: nil, category: .service, artwork: .sunrise,
                                 issuer: "A", recipient: "B", expiresAt: nil, status: status, waitingFor: nil)
        let renderer = ImageRenderer(content: HaloCardFace(card).frame(width: 360))
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        let centre = CGPoint(x: image.size.width / 2, y: image.size.height / 2)
        // The ribbon rises to the right at 16°: 150 points either side of the centre its middle is 43 points lower or higher.
        for side in [-1.0, 1.0] {
            let onRibbon = CGPoint(x: centre.x + side * 150, y: centre.y - side * 43)
            let beside = CGPoint(x: onRibbon.x, y: onRibbon.y + side * 45)
            #expect(try brightness(image, at: onRibbon) < brightness(image, at: beside) * 0.75, "side \(side)")
        }
    }

    @Test("every status renders in light and dark, at default and accessibility sizes; large text makes the face taller, never clipped to the card ratio")
    func renders() throws {
        let folder = ProcessInfo.processInfo.environment["HALO_CARD_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
        for status in CardModule.Status.allCases {
            var heights: [DynamicTypeSize: CGFloat] = [:]
            for scheme in [ColorScheme.light, .dark] {
                for size in [DynamicTypeSize.large, .accessibility5] {
                    let image = try #require(render(status, scheme: scheme, size: size), "\(status) \(scheme) \(size)")
                    #expect(image.size.width > 300 && image.size.height > 150)
                    heights[size] = image.size.height
                    if let folder {
                        let name = "card-\(status.rawValue)-\(scheme == .dark ? "dark" : "light")-\(size == .large ? "default" : "ax5").png"
                        try image.pngData()?.write(to: folder.appendingPathComponent(name))
                    }
                }
            }
            #expect((heights[.accessibility5] ?? 0) > (heights[.large] ?? 0), "\(status): the face grows with the text")
        }
    }
}
