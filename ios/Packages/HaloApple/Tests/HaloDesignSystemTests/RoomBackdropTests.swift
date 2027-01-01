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

    @Test("secondary text meets AA on every scene, on and off its tinted motif", arguments: RoomBackdropScene.allCases)
    func scenesAreReadable(scene: RoomBackdropScene) throws {
        for dark in [false, true] {
            let text = try ColorMath.token("TextSecondary", dark: dark)
            let ink = scene.patternInk(dark: dark)
            for color in scene.colors(dark: dark) {
                #expect(ColorMath.contrast(text, color) >= 4.5, "\(scene) dark=\(dark)")
                #expect(
                    ColorMath.contrast(text, ColorMath.mix(ink, RoomBackdropScene.patternOpacity(dark: dark), over: color)) >= 4.5,
                    "\(scene) dark=\(dark) pattern"
                )
            }
        }
    }

    @Test("the dawn arcs are never joined by straight lines")
    func dawnArcsStaySeparate() {
        let arcs = RoomBackdropPatterns.sunbeamArcs(size: CGSize(width: 440, height: 440))
        for path in [arcs.solid, arcs.dashed] {
            var end = CGPoint.zero, longestLine: CGFloat = 0, curves = 0
            path.forEach { element in
                switch element {
                case .move(let point): end = point
                // `addArc` always adds a line to its start, which has no length once the path is already there.
                case .line(let point):
                    longestLine = max(longestLine, hypot(point.x - end.x, point.y - end.y))
                    end = point
                case .curve(let point, _, _):
                    curves += 1
                    end = point
                case .quadCurve(let point, _): end = point
                case .closeSubpath: break
                }
            }
            #expect(curves > 0)
            #expect(longestLine < 0.01)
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
            == ["dawn", "lagoon", "meadow", "lavender", "sand", "blossom", "graphite", "starlight",
                "paper", "aurora", "doodle", "terracotta"])
    }

    @Test("every scene has a category and a suggested bubble theme")
    func sceneMetadata() {
        let grouped = RoomBackdropScene.Category.allCases.flatMap { cat in
            RoomBackdropScene.allCases.filter { $0.category == cat }
        }
        #expect(grouped.count == RoomBackdropScene.allCases.count)
        for scene in RoomBackdropScene.allCases {
            #expect(HaloBubbleTheme.allCases.contains(scene.suggestedBubbleTheme))
        }
    }

    @Test("photo style clamps values and enforces dark auto-dim and high-contrast veil floors")
    func photoStyleVeil() {
        let clamped = RoomBackdrop.PhotoStyle(blur: 100, dim: -0.5, autoDimInDarkMode: true)
        #expect(clamped.blur == 24)
        #expect(clamped.dim == 0)
        #expect(clamped.effectiveVeilOpacity(dark: false, increasedContrast: false) == 0)
        #expect(clamped.effectiveVeilOpacity(dark: true, increasedContrast: false) == 0.34)
        #expect(clamped.effectiveVeilOpacity(dark: true, increasedContrast: true) == 0.5)

        let manual = RoomBackdrop.PhotoStyle(blur: 6, dim: 0.1, autoDimInDarkMode: false)
        #expect(manual.effectiveVeilOpacity(dark: true, increasedContrast: false) == 0.1)
    }

    @Test("the backdrop, caption, and pill never change the size of what they decorate")
    func keepsLayout() throws {
        func size(_ view: some View) throws -> CGSize {
            let renderer = ImageRenderer(content: view)
            return try #require(renderer.uiImage).size
        }
        let content = Text(verbatim: "Hello").padding()
        #expect(try size(content) == size(content.haloRoomBackdrop(.scene(.dawn))))
        let caption = Text(verbatim: "12:30").haloBackdropCaption()
        #expect(try size(caption.haloRoomBackdropEnvironment(nil)) == size(caption.haloRoomBackdropEnvironment(.scene(.dawn))))
        let pill = Text(verbatim: "Today").haloBackdropPill()
        #expect(try size(pill.haloRoomBackdropEnvironment(nil)) == size(pill.haloRoomBackdropEnvironment(.scene(.lagoon))))
        #expect(try size(caption.haloRoomBackdropEnvironment(nil)) == size(caption.haloRoomBackdropEnvironment(.graphic(.everyday))))
        #expect(try size(pill.haloRoomBackdropEnvironment(nil)) == size(pill.haloRoomBackdropEnvironment(.graphic(.peaks))))
    }

    @Test("graphic and palette stored names stay stable")
    func graphicStoredNames() {
        #expect(RoomBackdropGraphic.allCases.map(\.rawValue)
            == ["everyday", "cosmos", "cafe", "botanical", "voyage", "pets", "seigaiha", "peaks", "lanterns", "editorial"])
        #expect(RoomBackdropPalette.allCases.map(\.rawValue)
            == ["meadow", "iris", "cafe", "eucalyptus", "azure", "sakura", "sunset", "slate"])
    }

    @Test("every graphic wallpaper renders cleanly in Light, Dark OLED luminous, and Dark tinted modes", arguments: RoomBackdropGraphic.allCases)
    func graphicsRender(graphic: RoomBackdropGraphic) throws {
        let modes: [(ColorScheme, RoomBackdropGraphicStyle.DarkStyle)] = [
            (.light, .oledInk),
            (.dark, .oledInk),
            (.dark, .tintedCanvas),
        ]
        for (scheme, darkStyle) in modes {
            let style = RoomBackdropGraphicStyle(palette: graphic.defaultPalette, intensity: .balanced, darkStyle: darkStyle)
            let view = RoomBackdropView(.graphic(graphic, style: style))
                .frame(width: 120, height: 180)
                .environment(\.colorScheme, scheme)
            let image = try #require(ImageRenderer(content: view).uiImage)
            #expect(image.size == CGSize(width: 120, height: 180), "\(graphic) \(scheme) \(darkStyle)")
        }
        #expect(HaloBubbleTheme.allCases.contains(graphic.suggestedBubbleTheme))
    }

    @Test("compact picker swatches render cleanly at 0.58x tile scale", arguments: RoomBackdropGraphic.allCases)
    func graphicThumbnailsRenderScaled(graphic: RoomBackdropGraphic) throws {
        let view = RoomBackdropView(.graphic(graphic, style: .default), tileScale: 0.58)
            .frame(width: 100, height: 128)
            .environment(\.colorScheme, .light)
        let image = try #require(ImageRenderer(content: view).uiImage)
        #expect(image.size == CGSize(width: 100, height: 128))
    }

    @Test("graphic micro-capsule opacity keeps secondary text readable against scenic extremes")
    func graphicChipIsReadable() throws {
        let darkRidge = RGB(r: 0x34 / 255.0, g: 0x47 / 255.0, b: 0x63 / 255.0)
        let brightSun = RGB(r: 0xFF / 255.0, g: 0xFB / 255.0, b: 0xF0 / 255.0)
        let lightText = try ColorMath.token("TextSecondary", dark: false)
        let lightSurface = try ColorMath.token("BgPrimary", dark: false)
        let darkText = try ColorMath.token("TextSecondary", dark: true)
        let darkSurface = try ColorMath.token("BgPrimary", dark: true)

        #expect(ColorMath.contrast(lightText, ColorMath.mix(lightSurface, RoomBackdropChip.graphicOpacity(dark: false), over: darkRidge)) >= 4.5)
        #expect(ColorMath.contrast(darkText, ColorMath.mix(darkSurface, RoomBackdropChip.graphicOpacity(dark: true), over: brightSun)) >= 4.5)
    }

    @Test("every scene keeps its asymmetric mesh focal point safely inside the interior")
    func sceneMeshCentersStayInterior() {
        for scene in RoomBackdropScene.allCases {
            let center = scene.meshCenter
            #expect((0.1...0.9).contains(center.x), "\(scene) x=\(center.x)")
            #expect((0.1...0.9).contains(center.y), "\(scene) y=\(center.y)")
        }
    }

    @Test("seigaiha tile preserves transparent background pixels so mesh gradients show through")
    func seigaihaKeepsTransparency() throws {
        let image = RoomBackdropGraphicArt.tileImage(
            for: .seigaiha,
            color: FeatureIconTone.RGB(r: 0.1, g: 0.3, b: 0.5),
            scale: 2,
            tileScale: 1,
            isMask: false
        )
        let cg = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = try #require(CGContext(
            data: &pixels, width: cg.width, height: cg.height,
            bitsPerComponent: 8, bytesPerRow: cg.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let hasTransparent = stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] < 200 }
        #expect(hasTransparent)
    }

    @Test("smoked date pill meets WCAG AA (>= 4.5:1) over both white and black wallpapers")
    func smokedDatePillIsReadable() {
        for backdrop in [white, black] {
            let pillBg = ColorMath.mix(black, RoomBackdropChip.smokedPillOpacity, over: backdrop)
            #expect(ColorMath.contrast(white, pillBg) >= 4.5, "backdrop=\(backdrop)")
        }
    }

    @Test("grouped bubble corners round outer edges, tighten inner stacked edges, and anchor the run tail")
    func bubbleCornersGroupCorrectly() {
        let outer = HaloRadius.bubble
        let inner = HaloRadius.bubbleGrouped
        let tail = HaloRadius.bubbleTail

        let incSolo = HaloBubbleCorners.grouped(isOwn: false, continuesRun: false, endsRun: true)
        #expect(incSolo == HaloBubbleCorners(topLeading: outer, bottomLeading: tail, bottomTrailing: outer, topTrailing: outer))

        let incFirst = HaloBubbleCorners.grouped(isOwn: false, continuesRun: false, endsRun: false)
        #expect(incFirst == HaloBubbleCorners(topLeading: outer, bottomLeading: inner, bottomTrailing: outer, topTrailing: outer))

        let incMid = HaloBubbleCorners.grouped(isOwn: false, continuesRun: true, endsRun: false)
        #expect(incMid == HaloBubbleCorners(topLeading: inner, bottomLeading: inner, bottomTrailing: outer, topTrailing: outer))

        let incLast = HaloBubbleCorners.grouped(isOwn: false, continuesRun: true, endsRun: true)
        #expect(incLast == HaloBubbleCorners(topLeading: inner, bottomLeading: tail, bottomTrailing: outer, topTrailing: outer))

        let ownSolo = HaloBubbleCorners.grouped(isOwn: true, continuesRun: false, endsRun: true)
        #expect(ownSolo == HaloBubbleCorners(topLeading: outer, bottomLeading: outer, bottomTrailing: tail, topTrailing: outer))

        let ownFirst = HaloBubbleCorners.grouped(isOwn: true, continuesRun: false, endsRun: false)
        #expect(ownFirst == HaloBubbleCorners(topLeading: outer, bottomLeading: outer, bottomTrailing: inner, topTrailing: outer))

        let ownMid = HaloBubbleCorners.grouped(isOwn: true, continuesRun: true, endsRun: false)
        #expect(ownMid == HaloBubbleCorners(topLeading: outer, bottomLeading: outer, bottomTrailing: inner, topTrailing: inner))

        let ownLast = HaloBubbleCorners.grouped(isOwn: true, continuesRun: true, endsRun: true)
        #expect(ownLast == HaloBubbleCorners(topLeading: outer, bottomLeading: outer, bottomTrailing: tail, topTrailing: inner))
    }
}
#endif
