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
