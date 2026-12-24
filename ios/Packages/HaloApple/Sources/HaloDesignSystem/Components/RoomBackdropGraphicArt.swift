import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Clean-room CoreGraphics & SwiftUI vector artwork for Halo's graphic chat wallpapers.
///
/// Tiled patterns are rendered once into cached `@MainActor` `UIImage` tiles (`240×240 pt`) so scrolling a
/// timeline never re-strokes dozens of paths per frame.
@MainActor
enum RoomBackdropGraphicArt {
    static let tileSize: CGFloat = 240

    #if canImport(UIKit)
    private static let cache = NSCache<NSString, UIImage>()

    static func tileImage(for graphic: RoomBackdropGraphic, color: FeatureIconTone.RGB, scale: CGFloat) -> UIImage {
        let key = "\(graphic.rawValue)-\(Int((color.r * 255).rounded()))-\(Int((color.g * 255).rounded()))-\(Int((color.b * 255).rounded()))-\(Int(scale))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: tileSize, height: tileSize), format: format)
        let image = renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setLineWidth(2.05)
            let uiColor = UIColor(red: color.r, green: color.g, blue: color.b, alpha: 1.0)
            cg.setStrokeColor(uiColor.cgColor)
            cg.setFillColor(uiColor.cgColor)
            drawTile(graphic, in: cg)
        }
        cache.setObject(image, forKey: key)
        return image
    }
    #endif

    static func drawTiledFallback(_ graphic: RoomBackdropGraphic, in context: inout GraphicsContext, size: CGSize, color: Color) {
        let resolved = context.resolve(Text(verbatim: ""))
        _ = resolved
        context.fill(Path(ellipseIn: CGRect(origin: CGPoint(x: size.width / 2, y: size.height / 2), size: .zero)), with: .color(color))
    }

    // MARK: - CoreGraphics Tile Drawing (240×240 seamless tiles)

    #if canImport(UIKit)
    private static func drawTile(_ graphic: RoomBackdropGraphic, in cg: CGContext) {
        switch graphic {
        case .everyday: drawEveryday(in: cg)
        case .cosmos: drawCosmos(in: cg)
        case .cafe: drawCafe(in: cg)
        case .botanical: drawBotanical(in: cg)
        case .voyage: drawVoyage(in: cg)
        case .pets: drawPets(in: cg)
        case .seigaiha: drawSeigaiha(in: cg)
        case .peaks, .lanterns, .editorial: break
        }
    }

    private static func withTransform(_ cg: CGContext, tx: CGFloat, ty: CGFloat, degrees: CGFloat = 0, _ body: () -> Void) {
        cg.saveGState()
        cg.translateBy(x: tx, y: ty)
        if degrees != 0 { cg.rotate(by: degrees * .pi / 180) }
        body()
        cg.restoreGState()
    }

    private static func strokeCircle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        cg.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func fillCircle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        cg.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func strokeRoundedRect(_ cg: CGContext, rect: CGRect, radius: CGFloat) {
        cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        cg.strokePath()
    }

    private static func strokeSparkle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, filled: Bool = false) {
        let inner = r * 0.28
        cg.beginPath()
        cg.move(to: CGPoint(x: cx, y: cy - r))
        cg.addLine(to: CGPoint(x: cx + inner, y: cy - inner))
        cg.addLine(to: CGPoint(x: cx + r, y: cy))
        cg.addLine(to: CGPoint(x: cx + inner, y: cy + inner))
        cg.addLine(to: CGPoint(x: cx, y: cy + r))
        cg.addLine(to: CGPoint(x: cx - inner, y: cy + inner))
        cg.addLine(to: CGPoint(x: cx - r, y: cy))
        cg.addLine(to: CGPoint(x: cx - inner, y: cy - inner))
        cg.closePath()
        if filled { cg.fillPath() } else { cg.strokePath() }
    }

    private static func strokeStar(_ cg: CGContext, cx: CGFloat, cy: CGFloat, outer: CGFloat, inner: CGFloat) {
        cg.beginPath()
        for i in 0..<10 {
            let angle = (CGFloat(i) * 36 - 90) * .pi / 180
            let rad = i.isMultiple(of: 2) ? outer : inner
            let pt = CGPoint(x: cx + cos(angle) * rad, y: cy + sin(angle) * rad)
            if i == 0 { cg.move(to: pt) } else { cg.addLine(to: pt) }
        }
        cg.closePath()
        cg.strokePath()
    }

    private static func strokeHeart(_ cg: CGContext, cx: CGFloat, cy: CGFloat, s: CGFloat) {
        cg.beginPath()
        cg.move(to: CGPoint(x: cx, y: cy + s * 0.85))
        cg.addCurve(to: CGPoint(x: cx - s, y: cy - s * 0.3), control1: CGPoint(x: cx - s * 0.5, y: cy + s * 0.4), control2: CGPoint(x: cx - s, y: cy + s * 0.05))
        cg.addCurve(to: CGPoint(x: cx, y: cy - s * 0.35), control1: CGPoint(x: cx - s, y: cy - s * 0.9), control2: CGPoint(x: cx - s * 0.2, y: cy - s * 0.9))
        cg.addCurve(to: CGPoint(x: cx + s, y: cy - s * 0.3), control1: CGPoint(x: cx + s * 0.2, y: cy - s * 0.9), control2: CGPoint(x: cx + s, y: cy - s * 0.9))
        cg.addCurve(to: CGPoint(x: cx, y: cy + s * 0.85), control1: CGPoint(x: cx + s, y: cy + s * 0.05), control2: CGPoint(x: cx + s * 0.5, y: cy + s * 0.4))
        cg.strokePath()
    }

    private static func strokeCrescent(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        cg.beginPath()
        cg.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: -0.45 * .pi, endAngle: 0.9 * .pi, clockwise: true)
        cg.addQuadCurve(to: CGPoint(x: cx + cos(-0.45 * .pi) * r, y: cy + sin(-0.45 * .pi) * r), control: CGPoint(x: cx + r * 0.12, y: cy + r * 0.1))
        cg.strokePath()
    }

    private static func strokePaw(_ cg: CGContext, cx: CGFloat, cy: CGFloat, s: CGFloat) {
        strokeCircle(cg, cx: cx, cy: cy + s * 0.3, r: s * 0.42)
        strokeCircle(cg, cx: cx - s * 0.52, cy: cy - s * 0.34, r: s * 0.2)
        strokeCircle(cg, cx: cx, cy: cy - s * 0.62, r: s * 0.2)
        strokeCircle(cg, cx: cx + s * 0.52, cy: cy - s * 0.34, r: s * 0.2)
    }

    // 1. Everyday Chat (Halo signature)
    private static func drawEveryday(in cg: CGContext) {
        // Chat bubble with dots
        withTransform(cg, tx: 14, ty: 22, degrees: -4) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 42, height: 28), radius: 8)
            for x in [11, 21, 31] as [CGFloat] { fillCircle(cg, cx: x, cy: 14, r: 1.7) }
        }
        // Paper plane
        withTransform(cg, tx: 88, ty: 18, degrees: -14) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: 16)); cg.addLine(to: CGPoint(x: 34, y: 2))
            cg.addLine(to: CGPoint(x: 24, y: 34)); cg.addLine(to: CGPoint(x: 16, y: 20)); cg.closePath()
            cg.move(to: CGPoint(x: 16, y: 20)); cg.addLine(to: CGPoint(x: 34, y: 2))
            cg.strokePath()
        }
        // Halo concentric ripple mark
        fillCircle(cg, cx: 168, cy: 36, r: 4)
        strokeCircle(cg, cx: 168, cy: 36, r: 11)
        strokeCircle(cg, cx: 168, cy: 36, r: 18)
        // Music note
        withTransform(cg, tx: 205, ty: 18, degrees: 8) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 6, y: 26)); cg.addLine(to: CGPoint(x: 6, y: 6))
            cg.addLine(to: CGPoint(x: 22, y: 2)); cg.addLine(to: CGPoint(x: 22, y: 22))
            cg.strokePath()
            strokeCircle(cg, cx: 2, cy: 27, r: 4)
            strokeCircle(cg, cx: 18, cy: 23, r: 4)
        }
        // Coffee mug
        withTransform(cg, tx: 22, ty: 88, degrees: -8) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 8, width: 22, height: 22), radius: 5)
            cg.addArc(center: CGPoint(x: 22, y: 18), radius: 5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
            cg.strokePath()
            cg.move(to: CGPoint(x: 7, y: 3)); cg.addLine(to: CGPoint(x: 7, y: -3))
            cg.move(to: CGPoint(x: 15, y: 3)); cg.addLine(to: CGPoint(x: 15, y: -3))
            cg.strokePath()
        }
        // Heart
        withTransform(cg, tx: 96, ty: 102, degrees: 12) { strokeHeart(cg, cx: 0, cy: 0, s: 14) }
        // Headphones
        withTransform(cg, tx: 136, ty: 84, degrees: -10) {
            cg.addArc(center: CGPoint(x: 18, y: 16), radius: 14, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.strokePath()
            strokeRoundedRect(cg, rect: CGRect(x: 1, y: 16, width: 7, height: 14), radius: 3)
            strokeRoundedRect(cg, rect: CGRect(x: 28, y: 16, width: 7, height: 14), radius: 3)
        }
        // Camera
        withTransform(cg, tx: 190, ty: 84, degrees: 10) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 6, width: 32, height: 22), radius: 5)
            strokeCircle(cg, cx: 16, cy: 17, r: 6)
            fillCircle(cg, cx: 26, cy: 11, r: 1.6)
        }
        // Crescent moon
        withTransform(cg, tx: 30, ty: 166, degrees: -15) { strokeCrescent(cg, cx: 0, cy: 0, r: 13) }
        // Envelope
        withTransform(cg, tx: 68, ty: 154, degrees: 8) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 32, height: 22), radius: 4)
            cg.move(to: CGPoint(x: 2, y: 3)); cg.addLine(to: CGPoint(x: 16, y: 13)); cg.addLine(to: CGPoint(x: 30, y: 3))
            cg.strokePath()
        }
        // Lightbulb
        withTransform(cg, tx: 128, ty: 148, degrees: -6) {
            strokeCircle(cg, cx: 12, cy: 11, r: 10)
            cg.move(to: CGPoint(x: 8, y: 24)); cg.addLine(to: CGPoint(x: 16, y: 24))
            cg.move(to: CGPoint(x: 9, y: 28)); cg.addLine(to: CGPoint(x: 15, y: 28))
            cg.strokePath()
        }
        // Clock
        strokeCircle(cg, cx: 199, cy: 162, r: 13)
        cg.move(to: CGPoint(x: 199, y: 154)); cg.addLine(to: CGPoint(x: 199, y: 162)); cg.addLine(to: CGPoint(x: 205, y: 165))
        cg.strokePath()
        // Star, sparkle, mini bubble, smile
        withTransform(cg, tx: 46, ty: 214, degrees: 14) { strokeStar(cg, cx: 0, cy: 0, outer: 13, inner: 5.5) }
        strokeSparkle(cg, cx: 104, cy: 210, r: 12)
        withTransform(cg, tx: 138, ty: 202, degrees: -10) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 28, height: 18), radius: 7)
            cg.move(to: CGPoint(x: 7, y: 9)); cg.addLine(to: CGPoint(x: 21, y: 9)); cg.strokePath()
        }
        withTransform(cg, tx: 208, ty: 212, degrees: 12) {
            strokeCircle(cg, cx: 0, cy: 0, r: 12)
            fillCircle(cg, cx: -4, cy: -3, r: 1.4); fillCircle(cg, cx: 4, cy: -3, r: 1.4)
            cg.move(to: CGPoint(x: -5, y: 3)); cg.addQuadCurve(to: CGPoint(x: 5, y: 3), control: CGPoint(x: 0, y: 8))
            cg.strokePath()
        }
        // Filler sparkles & dots
        strokeSparkle(cg, cx: 124, cy: 29, r: 6.5, filled: true)
        strokeSparkle(cg, cx: 62, cy: 189, r: 5.5, filled: true)
        for (x, y, r) in [(70, 62, 2.2), (142, 60, 1.8), (220, 68, 2.1), (58, 136, 2.0), (178, 134, 2.2), (14, 218, 2.0)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
    }

    // 2. Night Sky & Cosmos
    private static func drawCosmos(in cg: CGContext) {
        // Ringed Saturn
        withTransform(cg, tx: 40, ty: 40, degrees: -18) {
            strokeCircle(cg, cx: 0, cy: 0, r: 11)
            cg.strokeEllipse(in: CGRect(x: -24, y: -6.5, width: 48, height: 13))
        }
        // Rocket
        withTransform(cg, tx: 112, ty: 16, degrees: 28) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: 0))
            cg.addCurve(to: CGPoint(x: 7, y: 26), control1: CGPoint(x: 6, y: 8), control2: CGPoint(x: 7, y: 20))
            cg.addLine(to: CGPoint(x: -7, y: 26))
            cg.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: -7, y: 20), control2: CGPoint(x: -6, y: 8))
            cg.move(to: CGPoint(x: -7, y: 20)); cg.addLine(to: CGPoint(x: -12, y: 27)); cg.addLine(to: CGPoint(x: -7, y: 26))
            cg.move(to: CGPoint(x: 7, y: 20)); cg.addLine(to: CGPoint(x: 12, y: 27)); cg.addLine(to: CGPoint(x: 7, y: 26))
            cg.move(to: CGPoint(x: -3, y: 26)); cg.addLine(to: CGPoint(x: 0, y: 34)); cg.addLine(to: CGPoint(x: 3, y: 26))
            cg.strokePath()
            strokeCircle(cg, cx: 0, cy: 13, r: 3)
        }
        // Crescent moon
        withTransform(cg, tx: 192, ty: 34, degrees: -12) { strokeCrescent(cg, cx: 0, cy: 0, r: 15) }
        // Shooting comet
        withTransform(cg, tx: 20, ty: 88, degrees: 12) {
            strokeCircle(cg, cx: 30, cy: 14, r: 5.5)
            cg.move(to: CGPoint(x: 24, y: 11)); cg.addLine(to: CGPoint(x: 0, y: 4))
            cg.move(to: CGPoint(x: 24, y: 15)); cg.addLine(to: CGPoint(x: 4, y: 13))
            cg.move(to: CGPoint(x: 25, y: 18)); cg.addLine(to: CGPoint(x: 10, y: 21))
            cg.strokePath()
        }
        // Constellation
        cg.saveGState()
        cg.setLineDash(phase: 0, lengths: [2, 4])
        cg.move(to: CGPoint(x: 90, y: 88)); cg.addLine(to: CGPoint(x: 112, y: 76))
        cg.addLine(to: CGPoint(x: 132, y: 96)); cg.addLine(to: CGPoint(x: 154, y: 84))
        cg.strokePath()
        cg.restoreGState()
        for (x, y, r) in [(90, 88, 2.8), (112, 76, 2.2), (132, 96, 2.8), (154, 84, 2.4)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
        // Spiral galaxy
        fillCircle(cg, cx: 198, cy: 92, r: 3)
        cg.beginPath()
        cg.move(to: CGPoint(x: 198, y: 89))
        cg.addCurve(to: CGPoint(x: 208, y: 104), control1: CGPoint(x: 208, y: 84), control2: CGPoint(x: 216, y: 94))
        cg.addCurve(to: CGPoint(x: 184, y: 90), control1: CGPoint(x: 200, y: 112), control2: CGPoint(x: 182, y: 106))
        cg.addCurve(to: CGPoint(x: 220, y: 86), control1: CGPoint(x: 186, y: 74), control2: CGPoint(x: 212, y: 70))
        cg.strokePath()
        // Satellite
        withTransform(cg, tx: 34, ty: 162, degrees: -28) {
            strokeRoundedRect(cg, rect: CGRect(x: -6, y: -6, width: 12, height: 12), radius: 2)
            strokeRoundedRect(cg, rect: CGRect(x: -18, y: -4, width: 11, height: 8), radius: 1)
            strokeRoundedRect(cg, rect: CGRect(x: 7, y: -4, width: 11, height: 8), radius: 1)
            cg.move(to: CGPoint(x: 0, y: 6)); cg.addLine(to: CGPoint(x: 0, y: 13)); cg.strokePath()
        }
        // Moon trio
        strokeCircle(cg, cx: 102, cy: 158, r: 8)
        strokeCircle(cg, cx: 124, cy: 158, r: 8)
        cg.saveGState(); cg.setAlpha(0.35); fillCircle(cg, cx: 124, cy: 158, r: 8); cg.restoreGState()
        strokeCircle(cg, cx: 146, cy: 158, r: 8)
        // Starburst, telescope, orbit, 5-pt star
        strokeSparkle(cg, cx: 196, cy: 158, r: 16)
        withTransform(cg, tx: 32, ty: 208, degrees: -20) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 28, height: 8), radius: 2)
            cg.move(to: CGPoint(x: 14, y: 8)); cg.addLine(to: CGPoint(x: 7, y: 21))
            cg.move(to: CGPoint(x: 14, y: 8)); cg.addLine(to: CGPoint(x: 21, y: 21))
            cg.strokePath()
        }
        withTransform(cg, tx: 118, ty: 206, degrees: 22) {
            fillCircle(cg, cx: 0, cy: 0, r: 4.5)
            cg.strokeEllipse(in: CGRect(x: -22, y: -9, width: 44, height: 18))
            fillCircle(cg, cx: 22, cy: 0, r: 2.8)
        }
        withTransform(cg, tx: 190, ty: 208, degrees: 14) { strokeStar(cg, cx: 0, cy: 0, outer: 12, inner: 5) }
        // Sparkle & dot stars
        strokeSparkle(cg, cx: 78, cy: 32, r: 7, filled: true)
        strokeSparkle(cg, cx: 218, cy: 58, r: 6, filled: true)
        strokeSparkle(cg, cx: 74, cy: 133, r: 5, filled: true)
        for (x, y, r) in [(148, 46, 2.2), (228, 180, 2.0), (14, 58, 1.9), (80, 226, 2.2), (160, 128, 1.8), (220, 224, 1.8)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
    }

    // 3. Cozy Café
    private static func drawCafe(in cg: CGContext) {
        // Croissant
        withTransform(cg, tx: 18, ty: 24, degrees: -14) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 2, y: 20))
            cg.addCurve(to: CGPoint(x: 34, y: 20), control1: CGPoint(x: 4, y: 2), control2: CGPoint(x: 32, y: 2))
            cg.addQuadCurve(to: CGPoint(x: 18, y: 24), control: CGPoint(x: 24, y: 15))
            cg.addQuadCurve(to: CGPoint(x: 2, y: 20), control: CGPoint(x: 12, y: 15))
            cg.move(to: CGPoint(x: 12, y: 10)); cg.addLine(to: CGPoint(x: 14, y: 19))
            cg.move(to: CGPoint(x: 24, y: 10)); cg.addLine(to: CGPoint(x: 22, y: 19))
            cg.strokePath()
        }
        // Latte mug
        withTransform(cg, tx: 86, ty: 20, degrees: 8) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 8, width: 24, height: 22), radius: 6)
            cg.addArc(center: CGPoint(x: 24, y: 19), radius: 5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
            cg.strokePath()
            cg.move(to: CGPoint(x: 8, y: 3)); cg.addLine(to: CGPoint(x: 8, y: -3))
            cg.move(to: CGPoint(x: 16, y: 3)); cg.addLine(to: CGPoint(x: 16, y: -3))
            cg.strokePath()
        }
        // Teapot
        withTransform(cg, tx: 150, ty: 20, degrees: -6) {
            cg.strokeEllipse(in: CGRect(x: 6, y: 6, width: 26, height: 22))
            cg.move(to: CGPoint(x: 15, y: 3)); cg.addLine(to: CGPoint(x: 23, y: 3))
            cg.move(to: CGPoint(x: 32, y: 14)); cg.addLine(to: CGPoint(x: 40, y: 8))
            cg.addArc(center: CGPoint(x: 6, y: 17), radius: 5, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: false)
            cg.strokePath()
        }
        // Cherries
        cg.move(to: CGPoint(x: 218, y: 22)); cg.addQuadCurve(to: CGPoint(x: 210, y: 42), control: CGPoint(x: 212, y: 30))
        cg.move(to: CGPoint(x: 218, y: 22)); cg.addQuadCurve(to: CGPoint(x: 226, y: 42), control: CGPoint(x: 226, y: 30))
        cg.strokePath()
        strokeCircle(cg, cx: 210, cy: 46, r: 5.5)
        strokeCircle(cg, cx: 226, cy: 46, r: 5.5)
        // Open book
        withTransform(cg, tx: 18, ty: 86, degrees: 8) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addQuadCurve(to: CGPoint(x: 18, y: 6), control: CGPoint(x: 10, y: 0))
            cg.addQuadCurve(to: CGPoint(x: 36, y: 4), control: CGPoint(x: 26, y: 0))
            cg.addLine(to: CGPoint(x: 36, y: 24))
            cg.addQuadCurve(to: CGPoint(x: 18, y: 26), control: CGPoint(x: 26, y: 20))
            cg.addQuadCurve(to: CGPoint(x: 0, y: 24), control: CGPoint(x: 10, y: 20))
            cg.closePath()
            cg.move(to: CGPoint(x: 18, y: 6)); cg.addLine(to: CGPoint(x: 18, y: 26))
            cg.strokePath()
        }
        // Vinyl record
        strokeCircle(cg, cx: 96, cy: 96, r: 16)
        cg.saveGState(); cg.setLineDash(phase: 0, lengths: [6, 5]); strokeCircle(cg, cx: 96, cy: 96, r: 10); cg.restoreGState()
        strokeCircle(cg, cx: 96, cy: 96, r: 4)
        // Potted succulent
        withTransform(cg, tx: 146, ty: 84, degrees: -8) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 4, y: 22)); cg.addLine(to: CGPoint(x: 24, y: 22))
            cg.addLine(to: CGPoint(x: 21, y: 34)); cg.addLine(to: CGPoint(x: 7, y: 34)); cg.closePath()
            cg.move(to: CGPoint(x: 14, y: 22)); cg.addLine(to: CGPoint(x: 14, y: 6))
            cg.move(to: CGPoint(x: 14, y: 22)); cg.addQuadCurve(to: CGPoint(x: 4, y: 12), control: CGPoint(x: 4, y: 20))
            cg.move(to: CGPoint(x: 14, y: 22)); cg.addQuadCurve(to: CGPoint(x: 24, y: 12), control: CGPoint(x: 24, y: 20))
            cg.strokePath()
        }
        // Cupcake
        withTransform(cg, tx: 198, ty: 84, degrees: 10) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 4, y: 18)); cg.addLine(to: CGPoint(x: 26, y: 18))
            cg.addLine(to: CGPoint(x: 23, y: 31)); cg.addLine(to: CGPoint(x: 7, y: 31)); cg.closePath()
            cg.strokePath()
            cg.addArc(center: CGPoint(x: 15, y: 18), radius: 12, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.strokePath()
            strokeCircle(cg, cx: 15, cy: 4, r: 2.5)
        }
        // Donut
        strokeCircle(cg, cx: 154, cy: 158, r: 14)
        strokeCircle(cg, cx: 154, cy: 158, r: 5)
        // Cozy lamp
        cg.beginPath()
        cg.move(to: CGPoint(x: 96, y: 162)); cg.addLine(to: CGPoint(x: 100, y: 146))
        cg.addLine(to: CGPoint(x: 112, y: 146)); cg.addLine(to: CGPoint(x: 116, y: 162)); cg.closePath()
        cg.move(to: CGPoint(x: 106, y: 162)); cg.addLine(to: CGPoint(x: 106, y: 176))
        cg.move(to: CGPoint(x: 99, y: 176)); cg.addLine(to: CGPoint(x: 113, y: 176))
        cg.strokePath()
        // Coffee bean
        withTransform(cg, tx: 206, ty: 162, degrees: 28) {
            cg.strokeEllipse(in: CGRect(x: -8, y: -12, width: 16, height: 24))
            cg.move(to: CGPoint(x: 0, y: -12)); cg.addCurve(to: CGPoint(x: 0, y: 12), control1: CGPoint(x: -4, y: -4), control2: CGPoint(x: 4, y: 4))
            cg.strokePath()
        }
        // Pretzel & paw & cake slice & sparkles
        withTransform(cg, tx: 40, ty: 162, degrees: -12) {
            strokeCircle(cg, cx: -6, cy: 0, r: 9)
            strokeCircle(cg, cx: 6, cy: 0, r: 9)
        }
        withTransform(cg, tx: 34, ty: 202, degrees: 6) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: 24)); cg.addLine(to: CGPoint(x: 26, y: 24))
            cg.addLine(to: CGPoint(x: 26, y: 10)); cg.addLine(to: CGPoint(x: 10, y: 0)); cg.closePath()
            cg.move(to: CGPoint(x: 0, y: 17)); cg.addLine(to: CGPoint(x: 26, y: 17))
            cg.strokePath()
        }
        withTransform(cg, tx: 110, ty: 212, degrees: -8) {
            strokeRoundedRect(cg, rect: CGRect(x: -9, y: -8, width: 18, height: 22), radius: 5)
            cg.move(to: CGPoint(x: -11, y: -12)); cg.addLine(to: CGPoint(x: 11, y: -12)); cg.strokePath()
        }
        withTransform(cg, tx: 164, ty: 214, degrees: 14) { strokePaw(cg, cx: 0, cy: 0, s: 12) }
        strokeSparkle(cg, cx: 210, cy: 210, r: 12)
        strokeSparkle(cg, cx: 68, cy: 64, r: 6.5, filled: true)
        strokeSparkle(cg, cx: 186, cy: 70, r: 5.5, filled: true)
        for (x, y, r) in [(132, 60, 2.2), (66, 132, 2.0), (132, 192, 2.0), (14, 124, 1.9)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
    }

    // 4. Botanical Garden
    private static func drawBotanical(in cg: CGContext) {
        // Monstera-inspired leaf
        withTransform(cg, tx: 36, ty: 38, degrees: -14) {
            cg.move(to: CGPoint(x: 0, y: 20)); cg.addLine(to: CGPoint(x: 0, y: -16)); cg.strokePath()
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: -20))
            cg.addCurve(to: CGPoint(x: 0, y: 12), control1: CGPoint(x: -18, y: -14), control2: CGPoint(x: -18, y: 14))
            cg.addCurve(to: CGPoint(x: 0, y: -20), control1: CGPoint(x: 18, y: 14), control2: CGPoint(x: 18, y: -14))
            cg.move(to: CGPoint(x: -12, y: -6)); cg.addLine(to: CGPoint(x: -5, y: -6))
            cg.move(to: CGPoint(x: 5, y: -6)); cg.addLine(to: CGPoint(x: 12, y: -6))
            cg.strokePath()
        }
        // Ginkgo fan
        withTransform(cg, tx: 106, ty: 38, degrees: 12) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: 18)); cg.addLine(to: CGPoint(x: 0, y: 2))
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addLine(to: CGPoint(x: -16, y: -6))
            cg.addQuadCurve(to: CGPoint(x: 0, y: -10), control: CGPoint(x: -8, y: -18))
            cg.addQuadCurve(to: CGPoint(x: 16, y: -6), control: CGPoint(x: 8, y: -18))
            cg.closePath()
            cg.strokePath()
        }
        // Fern frond
        withTransform(cg, tx: 162, ty: 36, degrees: 24) {
            cg.move(to: CGPoint(x: 0, y: 20)); cg.addLine(to: CGPoint(x: 0, y: -20))
            for y in [-12, -4, 4, 12] as [CGFloat] {
                cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: -9, y: y - 4))
                cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: 9, y: y - 4))
            }
            cg.strokePath()
        }
        // Butterfly
        withTransform(cg, tx: 212, ty: 36, degrees: -16) {
            cg.move(to: CGPoint(x: 0, y: -10)); cg.addLine(to: CGPoint(x: 0, y: 10))
            cg.strokePath()
            cg.strokeEllipse(in: CGRect(x: -13, y: -10, width: 12, height: 10))
            cg.strokeEllipse(in: CGRect(x: 1, y: -10, width: 12, height: 10))
            cg.strokeEllipse(in: CGRect(x: -10, y: 1, width: 9, height: 8))
            cg.strokeEllipse(in: CGRect(x: 1, y: 1, width: 9, height: 8))
        }
        // Eucalyptus sprig
        withTransform(cg, tx: 32, ty: 104, degrees: 28) {
            cg.move(to: CGPoint(x: 0, y: -20)); cg.addLine(to: CGPoint(x: 0, y: 20)); cg.strokePath()
            strokeCircle(cg, cx: -7, cy: -10, r: 5); strokeCircle(cg, cx: 7, cy: -4, r: 5)
            strokeCircle(cg, cx: -7, cy: 5, r: 5); strokeCircle(cg, cx: 7, cy: 11, r: 5)
        }
        // Wildflower
        strokeCircle(cg, cx: 98, cy: 102, r: 4)
        for i in 0..<5 {
            let a = CGFloat(i) * (2 * .pi / 5) - .pi / 2
            strokeCircle(cg, cx: 98 + cos(a) * 10, cy: 102 + sin(a) * 10, r: 5)
        }
        // Mushroom
        withTransform(cg, tx: 158, ty: 104, degrees: -8) {
            cg.addArc(center: CGPoint(x: 0, y: 2), radius: 14, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.closePath()
            cg.strokePath()
            strokeRoundedRect(cg, rect: CGRect(x: -4, y: 2, width: 8, height: 14), radius: 3)
            fillCircle(cg, cx: -5, cy: -4, r: 1.7); fillCircle(cg, cx: 5, cy: -2, r: 1.5)
        }
        // Acorn
        withTransform(cg, tx: 212, ty: 102, degrees: 18) {
            cg.addArc(center: CGPoint(x: 0, y: 0), radius: 11, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.closePath()
            cg.strokePath()
            strokeRoundedRect(cg, rect: CGRect(x: -9, y: 0, width: 18, height: 16), radius: 8)
            cg.move(to: CGPoint(x: 0, y: -11)); cg.addLine(to: CGPoint(x: 0, y: -16)); cg.strokePath()
        }
        // Lower botanical mix
        withTransform(cg, tx: 34, ty: 168, degrees: -18) {
            cg.move(to: CGPoint(x: -16, y: 12)); cg.addQuadCurve(to: CGPoint(x: 16, y: -12), control: CGPoint(x: 0, y: 2))
            cg.strokePath()
            cg.strokeEllipse(in: CGRect(x: -14, y: -6, width: 12, height: 7))
            cg.strokeEllipse(in: CGRect(x: 2, y: -2, width: 12, height: 7))
        }
        withTransform(cg, tx: 102, ty: 168, degrees: 10) {
            cg.move(to: CGPoint(x: 0, y: 16)); cg.addLine(to: CGPoint(x: 0, y: -2)); cg.strokePath()
            strokeCircle(cg, cx: 0, cy: -8, r: 6)
        }
        withTransform(cg, tx: 162, ty: 168, degrees: 22) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 0, y: -17))
            cg.addCurve(to: CGPoint(x: 0, y: 17), control1: CGPoint(x: 14, y: -7), control2: CGPoint(x: 14, y: 7))
            cg.addCurve(to: CGPoint(x: 0, y: -17), control1: CGPoint(x: -14, y: 7), control2: CGPoint(x: -14, y: -7))
            cg.move(to: CGPoint(x: 0, y: -15)); cg.addLine(to: CGPoint(x: 0, y: 15))
            cg.strokePath()
        }
        withTransform(cg, tx: 210, ty: 166, degrees: -12) {
            cg.move(to: CGPoint(x: 0, y: 14)); cg.addLine(to: CGPoint(x: 0, y: -8))
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addLine(to: CGPoint(x: -8, y: -2))
            cg.move(to: CGPoint(x: 0, y: 0)); cg.addLine(to: CGPoint(x: 8, y: -6))
            cg.strokePath()
            strokeCircle(cg, cx: -8, cy: -5, r: 3.5); strokeCircle(cg, cx: 8, cy: -9, r: 3.5); strokeCircle(cg, cx: 0, cy: -12, r: 3.5)
        }
        // Clover, tulip, spiral, dew drops
        withTransform(cg, tx: 174, ty: 210, degrees: 15) {
            for (dx, dy) in [(-6, -6), (6, -6), (-6, 6), (6, 6)] as [(CGFloat, CGFloat)] { strokeCircle(cg, cx: dx, cy: dy, r: 5.5) }
        }
        withTransform(cg, tx: 118, ty: 210, degrees: -10) {
            cg.move(to: CGPoint(x: 0, y: 18)); cg.addLine(to: CGPoint(x: 0, y: 2)); cg.strokePath()
            cg.addArc(center: CGPoint(x: 0, y: -6), radius: 8, startAngle: 0, endAngle: .pi, clockwise: false)
            cg.strokePath()
        }
        strokeCircle(cg, cx: 46, cy: 212, r: 10)
        strokeCircle(cg, cx: 46, cy: 212, r: 5)
        for (x, y, r) in [(72, 60, 2.1), (138, 62, 1.8), (226, 128, 2.0), (70, 192, 2.1), (216, 218, 2.0), (14, 224, 1.8)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
    }

    // 5. Coastal Voyage
    private static func drawVoyage(in cg: CGContext) {
        // Sailboat
        withTransform(cg, tx: 18, ty: 18) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 16, y: 4)); cg.addLine(to: CGPoint(x: 16, y: 24))
            cg.move(to: CGPoint(x: 16, y: 4)); cg.addLine(to: CGPoint(x: 30, y: 22)); cg.addLine(to: CGPoint(x: 16, y: 22))
            cg.move(to: CGPoint(x: 16, y: 8)); cg.addLine(to: CGPoint(x: 6, y: 22)); cg.addLine(to: CGPoint(x: 16, y: 22))
            cg.move(to: CGPoint(x: 2, y: 26)); cg.addLine(to: CGPoint(x: 34, y: 26))
            cg.addLine(to: CGPoint(x: 29, y: 33)); cg.addLine(to: CGPoint(x: 7, y: 33)); cg.closePath()
            cg.strokePath()
        }
        // Compass rose
        strokeCircle(cg, cx: 102, cy: 34, r: 15)
        strokeSparkle(cg, cx: 102, cy: 34, r: 11)
        // Lighthouse
        withTransform(cg, tx: 154, ty: 14, degrees: 6) {
            cg.beginPath()
            cg.move(to: CGPoint(x: 8, y: 36)); cg.addLine(to: CGPoint(x: 11, y: 10))
            cg.addLine(to: CGPoint(x: 21, y: 10)); cg.addLine(to: CGPoint(x: 24, y: 36)); cg.closePath()
            cg.move(to: CGPoint(x: 10, y: 20)); cg.addLine(to: CGPoint(x: 22, y: 20))
            cg.move(to: CGPoint(x: 9, y: 28)); cg.addLine(to: CGPoint(x: 23, y: 28))
            cg.move(to: CGPoint(x: 26, y: 6)); cg.addLine(to: CGPoint(x: 34, y: 2))
            cg.strokePath()
        }
        // Airplane
        withTransform(cg, tx: 212, ty: 34, degrees: 22) {
            cg.move(to: CGPoint(x: -14, y: 0)); cg.addLine(to: CGPoint(x: 14, y: 0))
            cg.move(to: CGPoint(x: 2, y: -12)); cg.addLine(to: CGPoint(x: -4, y: 0)); cg.addLine(to: CGPoint(x: 2, y: 12))
            cg.strokePath()
        }
        // Seashell
        withTransform(cg, tx: 34, ty: 104, degrees: -14) {
            cg.addArc(center: CGPoint(x: 0, y: 0), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.addLine(to: CGPoint(x: 0, y: 14)); cg.closePath()
            cg.move(to: CGPoint(x: 0, y: 14)); cg.addLine(to: CGPoint(x: 0, y: -12))
            cg.strokePath()
        }
        // Waves
        for dy in [0, 10] as [CGFloat] {
            cg.move(to: CGPoint(x: 78, y: 100 + dy))
            cg.addQuadCurve(to: CGPoint(x: 98, y: 100 + dy), control: CGPoint(x: 88, y: 92 + dy))
            cg.addQuadCurve(to: CGPoint(x: 118, y: 100 + dy), control: CGPoint(x: 108, y: 108 + dy))
            cg.strokePath()
        }
        // Anchor
        withTransform(cg, tx: 156, ty: 98, degrees: 12) {
            strokeCircle(cg, cx: 0, cy: -11, r: 3.5)
            cg.move(to: CGPoint(x: 0, y: -7.5)); cg.addLine(to: CGPoint(x: 0, y: 13))
            cg.move(to: CGPoint(x: -8, y: -2)); cg.addLine(to: CGPoint(x: 8, y: -2))
            cg.addArc(center: CGPoint(x: 0, y: 3), radius: 10, startAngle: 0, endAngle: .pi, clockwise: false)
            cg.strokePath()
        }
        // Sunglasses
        withTransform(cg, tx: 192, ty: 90, degrees: -10) {
            strokeRoundedRect(cg, rect: CGRect(x: 2, y: 4, width: 13, height: 10), radius: 5)
            strokeRoundedRect(cg, rect: CGRect(x: 21, y: 4, width: 13, height: 10), radius: 5)
            cg.move(to: CGPoint(x: 15, y: 8)); cg.addLine(to: CGPoint(x: 21, y: 8)); cg.strokePath()
        }
        // Suitcase, palm, postcard, gulls, buoy, sun, fish
        withTransform(cg, tx: 20, ty: 152, degrees: 8) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 6, width: 32, height: 22), radius: 4)
            strokeRoundedRect(cg, rect: CGRect(x: 10, y: 0, width: 12, height: 6), radius: 2)
            cg.move(to: CGPoint(x: 9, y: 6)); cg.addLine(to: CGPoint(x: 9, y: 28))
            cg.move(to: CGPoint(x: 23, y: 6)); cg.addLine(to: CGPoint(x: 23, y: 28))
            cg.strokePath()
        }
        withTransform(cg, tx: 102, ty: 164, degrees: -14) {
            cg.move(to: CGPoint(x: 0, y: 16)); cg.addLine(to: CGPoint(x: 0, y: -14))
            for dy in [-10, -2, 6] as [CGFloat] {
                cg.move(to: CGPoint(x: 0, y: dy)); cg.addLine(to: CGPoint(x: -10, y: dy + 4))
                cg.move(to: CGPoint(x: 0, y: dy)); cg.addLine(to: CGPoint(x: 10, y: dy + 4))
            }
            cg.strokePath()
        }
        withTransform(cg, tx: 136, ty: 152, degrees: -8) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 34, height: 22), radius: 3)
            strokeRoundedRect(cg, rect: CGRect(x: 22, y: 4, width: 8, height: 8), radius: 1)
            cg.move(to: CGPoint(x: 5, y: 10)); cg.addLine(to: CGPoint(x: 17, y: 10))
            cg.move(to: CGPoint(x: 5, y: 15)); cg.addLine(to: CGPoint(x: 15, y: 15))
            cg.strokePath()
        }
        cg.move(to: CGPoint(x: 196, y: 160)); cg.addQuadCurve(to: CGPoint(x: 210, y: 160), control: CGPoint(x: 203, y: 152))
        cg.addQuadCurve(to: CGPoint(x: 224, y: 160), control: CGPoint(x: 217, y: 152)); cg.strokePath()
        strokeCircle(cg, cx: 44, cy: 212, r: 13); strokeCircle(cg, cx: 44, cy: 212, r: 6)
        strokeCircle(cg, cx: 114, cy: 210, r: 8)
        for i in 0..<8 {
            let a = CGFloat(i) * (.pi / 4)
            cg.move(to: CGPoint(x: 114 + cos(a) * 11, y: 210 + sin(a) * 11))
            cg.addLine(to: CGPoint(x: 114 + cos(a) * 15, y: 210 + sin(a) * 15))
        }
        cg.strokePath()
        withTransform(cg, tx: 182, ty: 208, degrees: 10) {
            cg.beginPath()
            cg.move(to: CGPoint(x: -14, y: 0)); cg.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: -1, y: -12))
            cg.addQuadCurve(to: CGPoint(x: -14, y: 0), control: CGPoint(x: -1, y: 12))
            cg.move(to: CGPoint(x: 12, y: 0)); cg.addLine(to: CGPoint(x: 20, y: -7)); cg.addLine(to: CGPoint(x: 20, y: 7)); cg.closePath()
            cg.strokePath()
            fillCircle(cg, cx: -6, cy: -2, r: 1.5)
        }
        for (x, y, r) in [(72, 58, 2.0), (138, 60, 2.0), (226, 66, 2.0), (68, 132, 2.0), (224, 218, 2.0)] as [(CGFloat, CGFloat, CGFloat)] {
            fillCircle(cg, cx: x, cy: y, r: r)
        }
    }

    // 6. Cats & Paws
    private static func drawPets(in cg: CGContext) {
        // Cat face
        withTransform(cg, tx: 38, ty: 38, degrees: -10) {
            strokeCircle(cg, cx: 0, cy: 2, r: 14)
            cg.move(to: CGPoint(x: -12, y: -6)); cg.addLine(to: CGPoint(x: -10, y: -18)); cg.addLine(to: CGPoint(x: -3, y: -11))
            cg.move(to: CGPoint(x: 12, y: -6)); cg.addLine(to: CGPoint(x: 10, y: -18)); cg.addLine(to: CGPoint(x: 3, y: -11))
            cg.move(to: CGPoint(x: -18, y: 2)); cg.addLine(to: CGPoint(x: -11, y: 2))
            cg.move(to: CGPoint(x: 11, y: 2)); cg.addLine(to: CGPoint(x: 18, y: 2))
            cg.strokePath()
            fillCircle(cg, cx: -5, cy: 0, r: 1.6); fillCircle(cg, cx: 5, cy: 0, r: 1.6)
        }
        withTransform(cg, tx: 106, ty: 36, degrees: 16) { strokePaw(cg, cx: 0, cy: 0, s: 14) }
        // Yarn ball
        strokeCircle(cg, cx: 164, cy: 36, r: 14)
        cg.move(to: CGPoint(x: 153, y: 30)); cg.addQuadCurve(to: CGPoint(x: 175, y: 30), control: CGPoint(x: 164, y: 38))
        cg.move(to: CGPoint(x: 151, y: 39)); cg.addQuadCurve(to: CGPoint(x: 177, y: 38), control: CGPoint(x: 164, y: 46))
        cg.strokePath()
        withTransform(cg, tx: 214, ty: 34, degrees: 12) { strokeHeart(cg, cx: 0, cy: 0, s: 12) }
        // Fishbone
        withTransform(cg, tx: 18, ty: 94, degrees: -18) {
            cg.move(to: CGPoint(x: 2, y: 12)); cg.addLine(to: CGPoint(x: 28, y: 12))
            cg.move(to: CGPoint(x: 18, y: 6)); cg.addLine(to: CGPoint(x: 18, y: 18))
            cg.move(to: CGPoint(x: 23, y: 8)); cg.addLine(to: CGPoint(x: 23, y: 16))
            cg.move(to: CGPoint(x: 28, y: 12)); cg.addLine(to: CGPoint(x: 34, y: 6)); cg.addLine(to: CGPoint(x: 34, y: 18)); cg.closePath()
            cg.strokePath()
            strokeCircle(cg, cx: 6, cy: 12, r: 5)
        }
        // Sleeping curled cat
        withTransform(cg, tx: 104, ty: 102, degrees: 6) {
            cg.strokeEllipse(in: CGRect(x: -17, y: -12, width: 34, height: 24))
            cg.move(to: CGPoint(x: -12, y: -8)); cg.addLine(to: CGPoint(x: -9, y: -16)); cg.addLine(to: CGPoint(x: -3, y: -11))
            cg.strokePath()
        }
        // Bell
        withTransform(cg, tx: 166, ty: 98, degrees: -10) {
            cg.addArc(center: CGPoint(x: 0, y: 0), radius: 11, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.addLine(to: CGPoint(x: 13, y: 10)); cg.addLine(to: CGPoint(x: -13, y: 10)); cg.closePath()
            cg.strokePath()
            strokeCircle(cg, cx: 0, cy: 13, r: 2.5)
        }
        // Milk carton
        withTransform(cg, tx: 202, ty: 88, degrees: 10) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 8, width: 20, height: 20), radius: 3)
            cg.move(to: CGPoint(x: 0, y: 8)); cg.addLine(to: CGPoint(x: 5, y: 0)); cg.addLine(to: CGPoint(x: 15, y: 0)); cg.addLine(to: CGPoint(x: 20, y: 8))
            cg.strokePath()
        }
        withTransform(cg, tx: 36, ty: 166, degrees: -20) { strokePaw(cg, cx: 0, cy: 0, s: 12) }
        withTransform(cg, tx: 96, ty: 164, degrees: 14) {
            cg.move(to: CGPoint(x: 0, y: -8)); cg.addLine(to: CGPoint(x: 0, y: 8)); cg.strokePath()
            cg.strokeEllipse(in: CGRect(x: -12, y: -8, width: 11, height: 9))
            cg.strokeEllipse(in: CGRect(x: 1, y: -8, width: 11, height: 9))
        }
        withTransform(cg, tx: 156, ty: 166, degrees: -8) {
            strokeCircle(cg, cx: 0, cy: 2, r: 12)
            cg.move(to: CGPoint(x: -10, y: -6)); cg.addLine(to: CGPoint(x: -8, y: -15)); cg.addLine(to: CGPoint(x: -2, y: -9))
            cg.move(to: CGPoint(x: 10, y: -6)); cg.addLine(to: CGPoint(x: 8, y: -15)); cg.addLine(to: CGPoint(x: 2, y: -9))
            cg.strokePath()
        }
        withTransform(cg, tx: 196, ty: 154, degrees: 10) {
            strokeRoundedRect(cg, rect: CGRect(x: 0, y: 0, width: 28, height: 22), radius: 7)
            strokeCircle(cg, cx: 14, cy: 11, r: 2.5)
        }
        withTransform(cg, tx: 46, ty: 214, degrees: -8) {
            cg.strokeEllipse(in: CGRect(x: -14, y: -6, width: 13, height: 12))
            cg.strokeEllipse(in: CGRect(x: 1, y: -6, width: 13, height: 12))
            fillCircle(cg, cx: 0, cy: 0, r: 3)
        }
        strokeSparkle(cg, cx: 110, cy: 210, r: 12)
        withTransform(cg, tx: 168, ty: 212, degrees: 12) {
            cg.strokeEllipse(in: CGRect(x: -12, y: -7, width: 24, height: 14))
            cg.move(to: CGPoint(x: 12, y: 0)); cg.addQuadCurve(to: CGPoint(x: 22, y: -8), control: CGPoint(x: 18, y: 0)); cg.strokePath()
            fillCircle(cg, cx: -6, cy: -2, r: 1.4)
        }
        strokeSparkle(cg, cx: 72, cy: 67, r: 6.5, filled: true)
        strokeSparkle(cg, cx: 222, cy: 138, r: 5.5, filled: true)
        fillCircle(cg, cx: 140, cy: 62, r: 2.2)
        fillCircle(cg, cx: 216, cy: 218, r: 2.2)
    }

    // 7. Seigaiha (Artisan Overlapping Waves)
    private static func drawSeigaiha(in cg: CGContext) {
        let centers: [CGPoint] = [
            .init(x: 0, y: 0), .init(x: 120, y: 0), .init(x: 240, y: 0),
            .init(x: 60, y: 60), .init(x: 180, y: 60),
            .init(x: 0, y: 120), .init(x: 120, y: 120), .init(x: 240, y: 120),
            .init(x: 60, y: 180), .init(x: 180, y: 180),
            .init(x: 0, y: 240), .init(x: 120, y: 240), .init(x: 240, y: 240),
        ]
        for center in centers {
            for r in [8, 20, 32, 44, 56] as [CGFloat] {
                strokeCircle(cg, cx: center.x, cy: center.y, r: r)
            }
        }
    }
    #endif

    // MARK: - Full-Canvas Scenic & Editorial Artworks

    static func drawScenic(_ graphic: RoomBackdropGraphic, in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        switch graphic {
        case .peaks: drawMistyPeaks(in: &context, size: size, dark: dark, boost: boost)
        case .lanterns: drawLanternDusk(in: &context, size: size, dark: dark, boost: boost)
        case .editorial: drawEditorialArches(in: &context, size: size, dark: dark, boost: boost)
        default: break
        }
    }

    private static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        let c = FeatureIconTone.RGB.hex(hex)
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: alpha)
    }

    private static func drawMistyPeaks(in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        let w = size.width, h = size.height
        let sky = dark
            ? Gradient(colors: [rgb(0x090F26), rgb(0x152A4A), rgb(0x23485E), rgb(0x0B1622)])
            : Gradient(colors: [rgb(0x8DBCE5), rgb(0xF4CEB8), rgb(0xFCE2C6), rgb(0xA8B8CE)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        if dark {
            // Soft aurora ribbons
            var aur = Path()
            aur.move(to: CGPoint(x: -w * 0.1, y: h * 0.28))
            aur.addQuadCurve(to: CGPoint(x: w * 0.52, y: h * 0.25), control: CGPoint(x: w * 0.22, y: h * 0.12))
            aur.addQuadCurve(to: CGPoint(x: w * 1.1, y: h * 0.18), control: CGPoint(x: w * 0.8, y: h * 0.34))
            aur.addLine(to: CGPoint(x: w * 1.1, y: h * 0.34))
            aur.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.32), control: CGPoint(x: w * 0.72, y: h * 0.40))
            aur.addQuadCurve(to: CGPoint(x: -w * 0.1, y: h * 0.39), control: CGPoint(x: w * 0.18, y: h * 0.24))
            aur.closeSubpath()
            let aurGrad = Gradient(colors: [rgb(0x3FE8C5, 0), rgb(0x3FE8C5, min(0.45, 0.3 * boost)), rgb(0x8E80FF, min(0.4, 0.26 * boost)), rgb(0x3FE8C5, 0)])
            context.fill(aur, with: .linearGradient(aurGrad, startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.35)))
            drawStarField(in: &context, size: size, color: rgb(0xEAF2FF, 0.72))
        }

        // Sun / moon halo disc
        let discCenter = CGPoint(x: dark ? w * 0.69 : w * 0.51, y: h * (dark ? 0.31 : 0.35))
        let r = min(w, h) * 0.11
        context.fill(Path(ellipseIn: CGRect(x: discCenter.x - r * 2.4, y: discCenter.y - r * 2.4, width: r * 4.8, height: r * 4.8)),
                     with: .radialGradient(Gradient(colors: [dark ? rgb(0xC8E2FF, 0.32) : rgb(0xFFD4A3, 0.5), .clear]), center: discCenter, startRadius: 0, endRadius: r * 2.4))
        context.fill(Path(ellipseIn: CGRect(x: discCenter.x - r, y: discCenter.y - r, width: r * 2, height: r * 2)),
                     with: .color(dark ? rgb(0xF5F8FF, 0.94) : rgb(0xFFF7E6, 0.92)))
        context.stroke(Path(ellipseIn: CGRect(x: discCenter.x - r * 1.45, y: discCenter.y - r * 1.45, width: r * 2.9, height: r * 2.9)),
                       with: .color(dark ? rgb(0xDCEAFF, 0.22) : rgb(0xFFFFFF, 0.38)), lineWidth: 1.4)

        // Layered ridges
        let ridges: [([CGPoint], Color)] = dark ? [
            ([.init(x: 0, y: 0.57), .init(x: 0.22, y: 0.46), .init(x: 0.41, y: 0.53), .init(x: 0.66, y: 0.42), .init(x: 0.87, y: 0.50), .init(x: 1, y: 0.45)], rgb(0x1C3650, 0.92)),
            ([.init(x: 0, y: 0.64), .init(x: 0.17, y: 0.56), .init(x: 0.43, y: 0.62), .init(x: 0.61, y: 0.54), .init(x: 0.86, y: 0.62), .init(x: 1, y: 0.57)], rgb(0x142B40)),
            ([.init(x: 0, y: 0.74), .init(x: 0.26, y: 0.68), .init(x: 0.54, y: 0.73), .init(x: 0.80, y: 0.67), .init(x: 1, y: 0.70)], rgb(0x0F2132)),
            ([.init(x: 0, y: 0.84), .init(x: 0.32, y: 0.78), .init(x: 0.65, y: 0.83), .init(x: 1, y: 0.79)], rgb(0x091522)),
        ] : [
            ([.init(x: 0, y: 0.55), .init(x: 0.20, y: 0.46), .init(x: 0.41, y: 0.52), .init(x: 0.65, y: 0.42), .init(x: 0.86, y: 0.50), .init(x: 1, y: 0.45)], rgb(0xB7B5CC, 0.84)),
            ([.init(x: 0, y: 0.64), .init(x: 0.21, y: 0.56), .init(x: 0.45, y: 0.62), .init(x: 0.68, y: 0.54), .init(x: 0.89, y: 0.62), .init(x: 1, y: 0.58)], rgb(0x8C9CB8, 0.90)),
            ([.init(x: 0, y: 0.74), .init(x: 0.27, y: 0.68), .init(x: 0.53, y: 0.73), .init(x: 0.82, y: 0.67), .init(x: 1, y: 0.69)], rgb(0x647D99)),
            ([.init(x: 0, y: 0.84), .init(x: 0.31, y: 0.78), .init(x: 0.63, y: 0.82), .init(x: 1, y: 0.79)], rgb(0x455C75)),
        ]
        for (pts, col) in ridges {
            var p = Path()
            if let first = pts.first { p.move(to: CGPoint(x: first.x * w, y: first.y * h)) }
            for pt in pts.dropFirst() { p.addLine(to: CGPoint(x: pt.x * w, y: pt.y * h)) }
            p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
            context.fill(p, with: .color(col))
        }
    }

    private static func drawLanternDusk(in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        let w = size.width, h = size.height
        let sky = dark
            ? Gradient(colors: [rgb(0x0C1129), rgb(0x2A1E45), rgb(0x5E2D45), rgb(0x1F1322)])
            : Gradient(colors: [rgb(0x6D7EB8), rgb(0xC39AC4), rgb(0xF5BFA8), rgb(0xF9DFC2)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        drawStarField(in: &context, size: size, color: rgb(0xFFEEC7, dark ? 0.7 : 0.45))

        // Drifting glowing paper sky lanterns
        let lanterns: [(CGFloat, CGFloat, CGFloat)] = [
            (0.18, 0.25, 1.0), (0.71, 0.21, 1.15), (0.45, 0.34, 0.85), (0.83, 0.41, 0.72),
            (0.27, 0.46, 0.68), (0.60, 0.53, 0.58), (0.13, 0.60, 0.50), (0.76, 0.63, 0.46),
        ]
        for (lx, ly, ls) in lanterns {
            let center = CGPoint(x: lx * w, y: ly * h)
            let glowR = 32 * ls
            context.fill(Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
                         with: .radialGradient(Gradient(colors: [rgb(dark ? 0xFF9D4D : 0xFFD38A, min(0.55, 0.32 * boost)), .clear]), center: center, startRadius: 0, endRadius: glowR))
            let bodyRect = CGRect(x: center.x - 10 * ls, y: center.y - 13 * ls, width: 20 * ls, height: 26 * ls)
            context.fill(Path(roundedRect: bodyRect, cornerRadius: 5 * ls), with: .color(rgb(dark ? 0xFF9E59 : 0xFFB86B, 0.94)))
            let coreRect = CGRect(x: center.x - 6.5 * ls, y: center.y - 9 * ls, width: 13 * ls, height: 18 * ls)
            context.fill(Path(roundedRect: coreRect, cornerRadius: 3.5 * ls), with: .color(rgb(dark ? 0xFFE5A3 : 0xFFF1C2, 0.9)))
        }

        // Distant hills
        var h1 = Path()
        h1.move(to: CGPoint(x: 0, y: h * 0.80))
        h1.addQuadCurve(to: CGPoint(x: w * 0.56, y: h * 0.78), control: CGPoint(x: w * 0.28, y: h * 0.72))
        h1.addQuadCurve(to: CGPoint(x: w, y: h * 0.76), control: CGPoint(x: w * 0.82, y: h * 0.81))
        h1.addLine(to: CGPoint(x: w, y: h)); h1.addLine(to: CGPoint(x: 0, y: h)); h1.closeSubpath()
        context.fill(h1, with: .color(rgb(dark ? 0x23162D : 0x856B8A, 0.88)))

        var h2 = Path()
        h2.move(to: CGPoint(x: 0, y: h * 0.87))
        h2.addQuadCurve(to: CGPoint(x: w * 0.65, y: h * 0.86), control: CGPoint(x: w * 0.34, y: h * 0.80))
        h2.addQuadCurve(to: CGPoint(x: w, y: h * 0.83), control: CGPoint(x: w * 0.84, y: h * 0.89))
        h2.addLine(to: CGPoint(x: w, y: h)); h2.addLine(to: CGPoint(x: 0, y: h)); h2.closeSubpath()
        context.fill(h2, with: .color(rgb(dark ? 0x140D1B : 0x574666)))
    }

    private static func drawEditorialArches(in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        let w = size.width, h = size.height
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(rgb(dark ? 0x1C1917 : 0xF6EEE2)))

        // Sun orbs
        let r1 = min(w, h) * 0.22
        context.fill(Path(ellipseIn: CGRect(x: w * 0.79 - r1, y: h * 0.19 - r1, width: r1 * 2, height: r1 * 2)),
                     with: .color(rgb(dark ? 0xA65D43 : 0xF0B794, min(0.85, (dark ? 0.42 : 0.68) * boost))))
        let r2 = min(w, h) * 0.15
        context.fill(Path(ellipseIn: CGRect(x: w * 0.24 - r2, y: h * 0.35 - r2, width: r2 * 2, height: r2 * 2)),
                     with: .color(rgb(dark ? 0xB5894A : 0xE9D196, min(0.85, (dark ? 0.32 : 0.70) * boost))))

        // Top inverted arch
        context.fill(archPath(cx: w * 0.34, top: -20, width: w * 0.56, height: h * 0.29, inverted: true),
                     with: .color(rgb(dark ? 0x282C26 : 0xC6D7C2, 0.84)))
        // Bottom stacked organic arches
        context.fill(archPath(cx: w * 0.43, top: h * 0.38, width: w * 0.72, height: h * 0.64, inverted: false),
                     with: .color(rgb(dark ? 0x332620 : 0xE5C1AD, 0.82)))
        context.fill(archPath(cx: w * 0.46, top: h * 0.54, width: w * 0.42, height: h * 0.48, inverted: false),
                     with: .color(rgb(dark ? 0x5E3B2E : 0xD98E73, 0.72)))
        context.fill(archPath(cx: w * 0.68, top: h * 0.56, width: w * 0.68, height: h * 0.46, inverted: false),
                     with: .color(rgb(dark ? 0x3F3728 : 0xA8C2AE, 0.80)))

        // Delicate botanical sprig
        var sprig = Path()
        sprig.move(to: CGPoint(x: w * 0.18, y: h * 0.70))
        sprig.addQuadCurve(to: CGPoint(x: w * 0.33, y: h * 0.35), control: CGPoint(x: w * 0.22, y: h * 0.50))
        sprig.move(to: CGPoint(x: w * 0.20, y: h * 0.59))
        sprig.addQuadCurve(to: CGPoint(x: w * 0.12, y: h * 0.53), control: CGPoint(x: w * 0.12, y: h * 0.57))
        sprig.addQuadCurve(to: CGPoint(x: w * 0.20, y: h * 0.59), control: CGPoint(x: w * 0.19, y: h * 0.54))
        sprig.move(to: CGPoint(x: w * 0.25, y: h * 0.50))
        sprig.addQuadCurve(to: CGPoint(x: w * 0.35, y: h * 0.46), control: CGPoint(x: w * 0.33, y: h * 0.49))
        sprig.addQuadCurve(to: CGPoint(x: w * 0.25, y: h * 0.50), control: CGPoint(x: w * 0.28, y: h * 0.46))
        context.stroke(sprig, with: .color(rgb(dark ? 0xE8C69B : 0x5A4234, 0.46)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

        // Terrazzo flecks
        let fleckColors = dark ? [rgb(0xE3B488, 0.30)] : [rgb(0xC76F53, 0.45), rgb(0x70917A, 0.45), rgb(0xD9A84E, 0.45)]
        for (idx, pt) in [(0.14, 0.12), (0.86, 0.37), (0.72, 0.66), (0.52, 0.25), (0.18, 0.85), (0.85, 0.55)].enumerated() {
            let col = fleckColors[idx % fleckColors.count]
            context.fill(Path(ellipseIn: CGRect(x: pt.0 * w - 4, y: pt.1 * h - 4, width: 8, height: 8)), with: .color(col))
        }
    }

    private static func archPath(cx: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat, inverted: Bool) -> Path {
        let r = width / 2
        var p = Path()
        if inverted {
            p.move(to: CGPoint(x: cx - r, y: top))
            p.addLine(to: CGPoint(x: cx - r, y: top + height - r))
            p.addArc(center: CGPoint(x: cx, y: top + height - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: CGPoint(x: cx + r, y: top))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: cx - r, y: top + height))
            p.addLine(to: CGPoint(x: cx - r, y: top + r))
            p.addArc(center: CGPoint(x: cx, y: top + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: cx + r, y: top + height))
            p.closeSubpath()
        }
        return p
    }

    private static func drawStarField(in context: inout GraphicsContext, size: CGSize, color: Color) {
        var path = Path()
        for i in 0..<24 {
            let x = CGFloat((i * 73 + 19) % 344 + 8) / 360 * size.width
            let y = CGFloat((i * 41 + 23) % 300 + 16) / 720 * size.height
            let r: CGFloat = i.isMultiple(of: 5) ? 1.8 : 1.1
            path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        context.fill(path, with: .color(color))
    }
}
