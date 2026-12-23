#if canImport(UIKit)
import Foundation
@testable import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor @Suite("Room backdrops")
struct RoomBackdropTests {
    private typealias RGB = FeatureIconTone.RGB
    private let white = RGB(r: 1, g: 1, b: 1), black = RGB(r: 0, g: 0, b: 0)

    @Test("secondary text meets AA on every scene, on and off its pattern", arguments: RoomBackdropScene.allCases)
    func scenesAreReadable(scene: RoomBackdropScene) throws {
        for dark in [false, true] {
            let text = try ColorMath.token("TextSecondary", dark: dark)
            for color in scene.colors(dark: dark) {
                #expect(ColorMath.contrast(text, color) >= 4.5, "\(scene) dark=\(dark)")
                #expect(ColorMath.contrast(text, ColorMath.mix(white, RoomBackdropScene.patternOpacity(dark: dark), over: color)) >= 4.5, "\(scene) dark=\(dark) pattern")
            }
        }
    }

    @Test("secondary text on a chip meets AA over the brightest and the darkest photo")
    func chipIsReadableOverAnyPhoto() throws {
        for dark in [false, true] {
            let text = try ColorMath.token("TextSecondary", dark: dark), surface = try ColorMath.token("BgPrimary", dark: dark)
            for photo in [white, black] {
                #expect(ColorMath.contrast(text, ColorMath.mix(surface, RoomBackdropChip.opacity, over: photo)) >= 4.5, "dark=\(dark)")
            }
        }
    }

    @Test("an own bubble looks the same on a black and a white picture")
    func ownBubbleHidesThePicture() throws {
        func pixels(over picture: Color) throws -> Data {
            let bubble = Text(verbatim: "Hello").padding()
                .background(HaloColor.bubbleOwn)
                .haloBackdropBase(cornerRadius: 0)
                .environment(\.hasRoomBackdrop, true)
                .background(picture)
            return try #require(ImageRenderer(content: bubble).uiImage?.pngData())
        }
        #expect(try pixels(over: .black) == pixels(over: .white))
    }

    @Test("stored names stay valid: a rename would silently reset people's rooms")
    func storedNames() {
        #expect(RoomBackdropScene.allCases.map(\.rawValue)
            == ["dawn", "lagoon", "meadow", "lavender", "sand", "blossom", "graphite", "starlight"])
    }

    @Test("the backdrop never changes the size of what it lies behind")
    func keepsLayout() throws {
        func size(_ view: some View) throws -> CGSize {
            let renderer = ImageRenderer(content: view)
            return try #require(renderer.uiImage).size
        }
        let content = Text(verbatim: "Hello").padding()
        #expect(try size(content) == size(content.haloRoomBackdrop(.scene(.dawn))))
        let caption = Text(verbatim: "12:30").haloBackdropCaption()
        #expect(try size(caption.environment(\.hasRoomBackdrop, false)) == size(caption.environment(\.hasRoomBackdrop, true)))
    }
}
#endif
