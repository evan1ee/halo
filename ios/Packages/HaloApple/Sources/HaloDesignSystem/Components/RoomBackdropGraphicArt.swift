import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Clean-room CoreGraphics & SwiftUI vector artwork for Halo's graphic chat wallpapers.
///
/// Tiled patterns are rendered once into cached `@MainActor` `UIImage` tiles (`240×240 pt`, scaled by
/// `tileScale` for compact picker swatches) so scrolling a timeline never re-strokes dozens of paths per frame.
@MainActor
enum RoomBackdropGraphicArt {
    static let tileSize: CGFloat = 240

    #if canImport(UIKit)
    private static let cache = NSCache<NSString, UIImage>()

    static func tileImage(
        for graphic: RoomBackdropGraphic,
        color: FeatureIconTone.RGB,
        scale: CGFloat,
        tileScale: CGFloat = 1,
        isMask: Bool = false
    ) -> UIImage {
        let clampedScale = min(max(tileScale, 0.35), 1.0)
        let logicalSide = max(64, (tileSize * clampedScale).rounded())
        let key = "\(graphic.rawValue)-\(Int((color.r * 255).rounded()))-\(Int((color.g * 255).rounded()))-\(Int((color.b * 255).rounded()))-\(Int(scale))-\(Int(logicalSide))-\(isMask ? 1 : 0)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: logicalSide, height: logicalSide), format: format)
        let image = renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            let factor = logicalSide / tileSize
            cg.scaleBy(x: factor, y: factor)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setLineWidth(2.15)
            let uiColor = UIColor(red: color.r, green: color.g, blue: color.b, alpha: 1.0)
            cg.setStrokeColor(uiColor.cgColor)
            cg.setFillColor(uiColor.cgColor)
            drawTile(graphic, in: cg, isMask: isMask)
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

    // MARK: - CoreGraphics Tile Drawing (240×240 toroidal seamless tiles)

    #if canImport(UIKit)
    private static func drawTile(_ graphic: RoomBackdropGraphic, in cg: CGContext, isMask: Bool) {
        switch graphic {
        case .everyday: drawEveryday(in: cg, isMask: isMask)
        case .cosmos: drawCosmos(in: cg, isMask: isMask)
        case .cafe: drawCafe(in: cg, isMask: isMask)
        case .botanical: drawBotanical(in: cg, isMask: isMask)
        case .voyage: drawVoyage(in: cg, isMask: isMask)
        case .pets: drawPets(in: cg, isMask: isMask)
        case .seigaiha: drawSeigaiha(in: cg, isMask: isMask)
        case .peaks, .lanterns, .editorial: break
        }
    }

    /// Draws a motif at `(tx, ty)` and mirrors toroidal copies when near a tile edge so seams vanish.
    private static func withToroidalTransform(
        _ cg: CGContext,
        tx: CGFloat,
        ty: CGFloat,
        scale: CGFloat = 1,
        degrees: CGFloat = 0,
        margin: CGFloat = 34,
        _ body: () -> Void
    ) {
        var dxs: [CGFloat] = [0]
        var dys: [CGFloat] = [0]
        if tx < margin { dxs.append(tileSize) }
        if tx > tileSize - margin { dxs.append(-tileSize) }
        if ty < margin { dys.append(tileSize) }
        if ty > tileSize - margin { dys.append(-tileSize) }

        for dx in dxs {
            for dy in dys {
                cg.saveGState()
                cg.translateBy(x: tx + dx, y: ty + dy)
                if degrees != 0 { cg.rotate(by: degrees * .pi / 180) }
                if scale != 1 { cg.scaleBy(x: scale, y: scale) }
                body()
                cg.restoreGState()
            }
        }
    }

    private static func withFill(_ cg: CGContext, isMask: Bool, multiplier: CGFloat = 1, _ body: () -> Void) {
        cg.saveGState()
        cg.setAlpha((isMask ? 0.10 : 0.17) * multiplier)
        body()
        cg.restoreGState()
    }

    private static func withDetail(_ cg: CGContext, alpha: CGFloat = 0.64, _ body: () -> Void) {
        cg.saveGState()
        cg.setLineWidth(1.15)
        cg.setAlpha(alpha)
        body()
        cg.restoreGState()
    }

    private static func strokeCircle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        cg.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func fillCircle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        cg.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func fillAndStrokeCircle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, isMask: Bool) {
        let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
        withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
        cg.strokeEllipse(in: rect)
    }

    private static func fillAndStrokeRoundedRect(_ cg: CGContext, rect: CGRect, radius: CGFloat, isMask: Bool) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        withFill(cg, isMask: isMask) {
            cg.addPath(path)
            cg.fillPath()
        }
        cg.addPath(path)
        cg.strokePath()
    }

    private static func strokeRoundedRect(_ cg: CGContext, rect: CGRect, radius: CGFloat) {
        cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        cg.strokePath()
    }

    private static func drawSparkle(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, filled: Bool = false, isMask: Bool = false) {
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
        if filled {
            cg.fillPath()
        } else {
            withFill(cg, isMask: isMask, multiplier: 1.3) {
                cg.fillPath()
            }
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
            cg.strokePath()
        }
    }

    private static func drawStar(_ cg: CGContext, cx: CGFloat, cy: CGFloat, outer: CGFloat, inner: CGFloat, isMask: Bool) {
        let buildPath = {
            cg.beginPath()
            for i in 0..<10 {
                let angle = (CGFloat(i) * 36 - 90) * .pi / 180
                let rad = i.isMultiple(of: 2) ? outer : inner
                let pt = CGPoint(x: cx + cos(angle) * rad, y: cy + sin(angle) * rad)
                if i == 0 { cg.move(to: pt) } else { cg.addLine(to: pt) }
            }
            cg.closePath()
        }
        withFill(cg, isMask: isMask) { buildPath(); cg.fillPath() }
        buildPath(); cg.strokePath()
    }

    private static func drawHeart(_ cg: CGContext, cx: CGFloat, cy: CGFloat, s: CGFloat, isMask: Bool) {
        let buildPath = {
            cg.beginPath()
            cg.move(to: CGPoint(x: cx, y: cy + s * 0.85))
            cg.addCurve(to: CGPoint(x: cx - s, y: cy - s * 0.3), control1: CGPoint(x: cx - s * 0.5, y: cy + s * 0.4), control2: CGPoint(x: cx - s, y: cy + s * 0.05))
            cg.addCurve(to: CGPoint(x: cx, y: cy - s * 0.35), control1: CGPoint(x: cx - s, y: cy - s * 0.9), control2: CGPoint(x: cx - s * 0.2, y: cy - s * 0.9))
            cg.addCurve(to: CGPoint(x: cx + s, y: cy - s * 0.3), control1: CGPoint(x: cx + s * 0.2, y: cy - s * 0.9), control2: CGPoint(x: cx + s, y: cy - s * 0.9))
            cg.addCurve(to: CGPoint(x: cx, y: cy + s * 0.85), control1: CGPoint(x: cx + s, y: cy + s * 0.05), control2: CGPoint(x: cx + s * 0.5, y: cy + s * 0.4))
            cg.closePath()
        }
        withFill(cg, isMask: isMask) { buildPath(); cg.fillPath() }
        buildPath(); cg.strokePath()
    }

    private static func drawCrescent(_ cg: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, isMask: Bool) {
        let buildPath = {
            cg.beginPath()
            cg.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: -0.45 * .pi, endAngle: 0.9 * .pi, clockwise: true)
            cg.addQuadCurve(to: CGPoint(x: cx + cos(-0.45 * .pi) * r, y: cy + sin(-0.45 * .pi) * r), control: CGPoint(x: cx + r * 0.12, y: cy + r * 0.1))
            cg.closePath()
        }
        withFill(cg, isMask: isMask) { buildPath(); cg.fillPath() }
        buildPath(); cg.strokePath()
    }

    private static func drawPaw(_ cg: CGContext, cx: CGFloat, cy: CGFloat, s: CGFloat, isMask: Bool) {
        fillAndStrokeCircle(cg, cx: cx, cy: cy + s * 0.3, r: s * 0.42, isMask: isMask)
        fillAndStrokeCircle(cg, cx: cx - s * 0.52, cy: cy - s * 0.34, r: s * 0.2, isMask: isMask)
        fillAndStrokeCircle(cg, cx: cx, cy: cy - s * 0.62, r: s * 0.2, isMask: isMask)
        fillAndStrokeCircle(cg, cx: cx + s * 0.52, cy: cy - s * 0.34, r: s * 0.2, isMask: isMask)
    }

    private static func drawFillerDots(_ cg: CGContext, dots: [(CGFloat, CGFloat, CGFloat)]) {
        cg.saveGState()
        cg.setAlpha(0.70)
        for (x, y, r) in dots { fillCircle(cg, cx: x, cy: y, r: r) }
        cg.restoreGState()
    }

    // 1. Everyday Chat (Halo signature — half-drop staggered duotone)
    private static func drawEveryday(in cg: CGContext, isMask: Bool) {
        // Hero: Chat bubble with dots
        withToroidalTransform(cg, tx: 30, ty: 32, scale: 1.12, degrees: -9) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -20, y: -13, width: 40, height: 26), radius: 8, isMask: isMask)
            withDetail(cg, alpha: 0.8) {
                for x in [-9, 0, 9] as [CGFloat] { fillCircle(cg, cx: x, cy: 0, r: 1.8) }
            }
        }
        // Mid: Paper plane
        withToroidalTransform(cg, tx: 96, ty: 24, scale: 0.94, degrees: -12) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -17, y: 2)); cg.addLine(to: CGPoint(x: 17, y: -12))
                cg.addLine(to: CGPoint(x: 7, y: 18)); cg.addLine(to: CGPoint(x: -1, y: 4)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -1, y: 4)); cg.addLine(to: CGPoint(x: 17, y: -12)); cg.strokePath()
            }
        }
        // Hero: Halo concentric ripple mark
        withToroidalTransform(cg, tx: 158, ty: 38, scale: 1.08) {
            fillCircle(cg, cx: 0, cy: 0, r: 4)
            strokeCircle(cg, cx: 0, cy: 0, r: 11)
            withDetail(cg) { strokeCircle(cg, cx: 0, cy: 0, r: 18) }
        }
        // Edge straddler: Music note
        withToroidalTransform(cg, tx: 222, ty: 24, scale: 0.92, degrees: 10) {
            fillAndStrokeCircle(cg, cx: -10, cy: 11, r: 4.2, isMask: isMask)
            fillAndStrokeCircle(cg, cx: 6, cy: 7, r: 4.2, isMask: isMask)
            cg.beginPath()
            cg.move(to: CGPoint(x: -6, y: 10)); cg.addLine(to: CGPoint(x: -6, y: -10))
            cg.addLine(to: CGPoint(x: 10, y: -14)); cg.addLine(to: CGPoint(x: 10, y: 6))
            cg.strokePath()
        }
        // Edge straddler: Coffee mug
        withToroidalTransform(cg, tx: 16, ty: 98, scale: 0.94, degrees: 9) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -11, y: -6, width: 22, height: 20), radius: 5, isMask: isMask)
            cg.addArc(center: CGPoint(x: 11, y: 4), radius: 5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
            cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -4, y: -11)); cg.addLine(to: CGPoint(x: -4, y: -16))
                cg.move(to: CGPoint(x: 4, y: -11)); cg.addLine(to: CGPoint(x: 4, y: -16))
                cg.strokePath()
            }
        }
        // Hero: Heart
        withToroidalTransform(cg, tx: 88, ty: 108, scale: 1.15, degrees: -8) {
            drawHeart(cg, cx: 0, cy: 0, s: 13.5, isMask: isMask)
        }
        // Mid: Headphones
        withToroidalTransform(cg, tx: 174, ty: 92, scale: 0.95, degrees: -11) {
            cg.addArc(center: CGPoint(x: 0, y: 2), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.strokePath()
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -16, y: 2, width: 7, height: 14), radius: 3, isMask: isMask)
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: 9, y: 2, width: 7, height: 14), radius: 3, isMask: isMask)
        }
        // Hero: Camera
        withToroidalTransform(cg, tx: 212, ty: 152, scale: 1.12, degrees: 12) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -16, y: -9, width: 32, height: 22), radius: 5, isMask: isMask)
            withDetail(cg) { strokeCircle(cg, cx: 0, cy: 2, r: 6) }
            fillCircle(cg, cx: 10, cy: -4, r: 1.6)
        }
        // Mid: Crescent moon
        withToroidalTransform(cg, tx: 42, ty: 162, scale: 0.96, degrees: -15) {
            drawCrescent(cg, cx: 0, cy: 0, r: 13, isMask: isMask)
        }
        // Mid: Envelope
        withToroidalTransform(cg, tx: 120, ty: 158, scale: 0.92, degrees: 14) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -16, y: -11, width: 32, height: 22), radius: 4, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: -14, y: -8)); cg.addLine(to: CGPoint(x: 0, y: 2)); cg.addLine(to: CGPoint(x: 14, y: -8))
                cg.strokePath()
            }
        }
        // Micro: Lightbulb
        withToroidalTransform(cg, tx: 126, ty: 68, scale: 0.68, degrees: -10) {
            fillAndStrokeCircle(cg, cx: 0, cy: -3, r: 10, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: -4, y: 10)); cg.addLine(to: CGPoint(x: 4, y: 10))
                cg.move(to: CGPoint(x: -3, y: 14)); cg.addLine(to: CGPoint(x: 3, y: 14))
                cg.strokePath()
            }
        }
        // Micro: Clock
        withToroidalTransform(cg, tx: 66, ty: 66, scale: 0.68, degrees: 14) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 13, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: -7)); cg.addLine(to: CGPoint(x: 0, y: 0)); cg.addLine(to: CGPoint(x: 5, y: 3))
                cg.strokePath()
            }
        }
        // Hero: 5-pt star
        withToroidalTransform(cg, tx: 130, ty: 208, scale: 1.12, degrees: -13) {
            drawStar(cg, cx: 0, cy: 0, outer: 12.5, inner: 5.2, isMask: isMask)
        }
        // Edge straddler: Sparkle
        withToroidalTransform(cg, tx: 238, ty: 84, scale: 0.80, degrees: -8) {
            drawSparkle(cg, cx: 0, cy: 0, r: 11, isMask: isMask)
        }
        // Mid: Mini bubble
        withToroidalTransform(cg, tx: 16, ty: 218, scale: 0.92, degrees: 8) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -14, y: -9, width: 28, height: 18), radius: 7, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: -7, y: 0)); cg.addLine(to: CGPoint(x: 7, y: 0)); cg.strokePath()
            }
        }
        // Mid: Smile
        withToroidalTransform(cg, tx: 200, ty: 222, scale: 0.94, degrees: -12) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 12, isMask: isMask)
            fillCircle(cg, cx: -4, cy: -3, r: 1.4); fillCircle(cg, cx: 4, cy: -3, r: 1.4)
            withDetail(cg, alpha: 0.8) {
                cg.move(to: CGPoint(x: -5, y: 3)); cg.addQuadCurve(to: CGPoint(x: 5, y: 3), control: CGPoint(x: 0, y: 8))
                cg.strokePath()
            }
        }
        // Edge straddler: Sparkles & micro dots
        withToroidalTransform(cg, tx: 188, ty: 2, scale: 0.72, degrees: 12) {
            drawSparkle(cg, cx: 0, cy: 0, r: 9, filled: true)
        }
        withToroidalTransform(cg, tx: 66, ty: 238, scale: 0.70, degrees: -9) {
            drawSparkle(cg, cx: 0, cy: 0, r: 9, filled: true)
        }
        drawSparkle(cg, cx: 68, cy: 192, r: 5.5, filled: true)
        drawSparkle(cg, cx: 174, cy: 192, r: 5.0, filled: true)
        drawFillerDots(cg, dots: [(56, 46, 2.0), (142, 126, 1.9), (74, 144, 1.8), (22, 134, 2.0), (226, 118, 1.8), (98, 228, 1.9), (118, 6, 1.8)])
    }

    // 2. Cosmos (half-drop staggered duotone)
    private static func drawCosmos(in cg: CGContext, isMask: Bool) {
        // Hero: Ringed Saturn
        withToroidalTransform(cg, tx: 34, ty: 34, scale: 1.14, degrees: -18) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 11, isMask: isMask)
            withDetail(cg, alpha: 0.78) { cg.strokeEllipse(in: CGRect(x: -24, y: -6.5, width: 48, height: 13)) }
        }
        // Mid: Rocket
        withToroidalTransform(cg, tx: 102, ty: 28, scale: 0.94, degrees: 28) {
            let hull = {
                cg.beginPath()
                cg.move(to: CGPoint(x: 0, y: -17))
                cg.addCurve(to: CGPoint(x: 7, y: 9), control1: CGPoint(x: 6, y: -9), control2: CGPoint(x: 7, y: 3))
                cg.addLine(to: CGPoint(x: -7, y: 9))
                cg.addCurve(to: CGPoint(x: 0, y: -17), control1: CGPoint(x: -7, y: 3), control2: CGPoint(x: -6, y: -9))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { hull(); cg.fillPath() }
            hull(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -7, y: 3)); cg.addLine(to: CGPoint(x: -12, y: 10)); cg.addLine(to: CGPoint(x: -7, y: 9))
                cg.move(to: CGPoint(x: 7, y: 3)); cg.addLine(to: CGPoint(x: 12, y: 10)); cg.addLine(to: CGPoint(x: 7, y: 9))
                cg.move(to: CGPoint(x: -3, y: 9)); cg.addLine(to: CGPoint(x: 0, y: 17)); cg.addLine(to: CGPoint(x: 3, y: 9))
                cg.strokePath()
                strokeCircle(cg, cx: 0, cy: -4, r: 3)
            }
        }
        // Hero: Crescent moon
        withToroidalTransform(cg, tx: 168, ty: 38, scale: 1.12, degrees: -14) {
            drawCrescent(cg, cx: 0, cy: 0, r: 14, isMask: isMask)
        }
        // Edge: Shooting comet
        withToroidalTransform(cg, tx: 224, ty: 26, scale: 0.90, degrees: 12) {
            fillAndStrokeCircle(cg, cx: 10, cy: 0, r: 5.5, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: 3, y: -2)); cg.addLine(to: CGPoint(x: -17, y: -8))
                cg.move(to: CGPoint(x: 3, y: 1)); cg.addLine(to: CGPoint(x: -13, y: 0))
                cg.move(to: CGPoint(x: 4, y: 4)); cg.addLine(to: CGPoint(x: -8, y: 8))
                cg.strokePath()
            }
        }
        // Mid: Constellation
        withToroidalTransform(cg, tx: 92, ty: 106, scale: 0.96, degrees: -8) {
            withDetail(cg) {
                cg.setLineDash(phase: 0, lengths: [2, 4])
                cg.move(to: CGPoint(x: -20, y: 6)); cg.addLine(to: CGPoint(x: -4, y: -8))
                cg.addLine(to: CGPoint(x: 10, y: 10)); cg.addLine(to: CGPoint(x: 24, y: -4))
                cg.strokePath()
            }
            for (x, y, r) in [(-20, 6, 2.8), (-4, -8, 2.2), (10, 10, 2.8), (24, -4, 2.4)] as [(CGFloat, CGFloat, CGFloat)] {
                fillCircle(cg, cx: x, cy: y, r: r)
            }
        }
        // Hero: Spiral galaxy
        withToroidalTransform(cg, tx: 180, ty: 98, scale: 1.08, degrees: 14) {
            fillCircle(cg, cx: 0, cy: 0, r: 3.2)
            withDetail(cg, alpha: 0.72) {
                cg.beginPath()
                cg.move(to: CGPoint(x: 0, y: -3))
                cg.addCurve(to: CGPoint(x: 10, y: 12), control1: CGPoint(x: 10, y: -8), control2: CGPoint(x: 18, y: 2))
                cg.addCurve(to: CGPoint(x: -14, y: -2), control1: CGPoint(x: 2, y: 20), control2: CGPoint(x: -16, y: 14))
                cg.addCurve(to: CGPoint(x: 22, y: -6), control1: CGPoint(x: -12, y: -18), control2: CGPoint(x: 14, y: -22))
                cg.strokePath()
            }
        }
        // Edge: Satellite
        withToroidalTransform(cg, tx: 18, ty: 108, scale: 0.90, degrees: -28) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -6, y: -6, width: 12, height: 12), radius: 2, isMask: isMask)
            withDetail(cg) {
                strokeRoundedRect(cg, rect: CGRect(x: -18, y: -4, width: 11, height: 8), radius: 1)
                strokeRoundedRect(cg, rect: CGRect(x: 7, y: -4, width: 11, height: 8), radius: 1)
                cg.move(to: CGPoint(x: 0, y: 6)); cg.addLine(to: CGPoint(x: 0, y: 13)); cg.strokePath()
            }
        }
        // Mid: Moon phases trio
        withToroidalTransform(cg, tx: 114, ty: 162, scale: 0.92, degrees: 6) {
            strokeCircle(cg, cx: -16, cy: 0, r: 7.5)
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 7.5, isMask: isMask)
            strokeCircle(cg, cx: 16, cy: 0, r: 7.5)
        }
        // Hero: Starburst
        withToroidalTransform(cg, tx: 208, ty: 156, scale: 1.12, degrees: 8) {
            drawSparkle(cg, cx: 0, cy: 0, r: 15, isMask: isMask)
        }
        // Mid: Telescope
        withToroidalTransform(cg, tx: 42, ty: 168, scale: 0.94, degrees: -20) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -14, y: -5, width: 28, height: 8), radius: 2, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: 3)); cg.addLine(to: CGPoint(x: -7, y: 16))
                cg.move(to: CGPoint(x: 0, y: 3)); cg.addLine(to: CGPoint(x: 7, y: 16))
                cg.strokePath()
            }
        }
        // Hero: Orbit
        withToroidalTransform(cg, tx: 126, ty: 210, scale: 1.10, degrees: 22) {
            fillCircle(cg, cx: 0, cy: 0, r: 4.5)
            withDetail(cg) { cg.strokeEllipse(in: CGRect(x: -21, y: -8.5, width: 42, height: 17)) }
            fillCircle(cg, cx: 21, cy: 0, r: 2.6)
        }
        // Mid: 5-pt star
        withToroidalTransform(cg, tx: 204, ty: 220, scale: 0.96, degrees: 14) {
            drawStar(cg, cx: 0, cy: 0, outer: 12, inner: 5, isMask: isMask)
        }
        // Edge & micro accents
        withToroidalTransform(cg, tx: 18, ty: 222, scale: 0.72) {
            drawStar(cg, cx: 0, cy: 0, outer: 10, inner: 4.2, isMask: isMask)
        }
        withToroidalTransform(cg, tx: 238, ty: 94, scale: 0.68) {
            drawSparkle(cg, cx: 0, cy: 0, r: 10, isMask: isMask)
        }
        withToroidalTransform(cg, tx: 66, ty: 66, scale: 0.66) {
            drawSparkle(cg, cx: 0, cy: 0, r: 10, filled: true)
        }
        drawSparkle(cg, cx: 140, cy: 62, r: 5.5, filled: true)
        drawSparkle(cg, cx: 70, cy: 196, r: 5.2, filled: true)
        drawFillerDots(cg, dots: [(156, 130, 1.9), (228, 192, 1.8), (62, 144, 1.7), (164, 186, 2.0), (118, 8, 1.8)])
    }

    // 3. Cozy Café (half-drop staggered duotone)
    private static func drawCafe(in cg: CGContext, isMask: Bool) {
        // Hero: Croissant
        withToroidalTransform(cg, tx: 30, ty: 32, scale: 1.12, degrees: -12) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -16, y: 6))
                cg.addCurve(to: CGPoint(x: 16, y: 6), control1: CGPoint(x: -14, y: -12), control2: CGPoint(x: 14, y: -12))
                cg.addQuadCurve(to: CGPoint(x: 0, y: 10), control: CGPoint(x: 6, y: 1))
                cg.addQuadCurve(to: CGPoint(x: -16, y: 6), control: CGPoint(x: -6, y: 1))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -6, y: -4)); cg.addLine(to: CGPoint(x: -4, y: 5))
                cg.move(to: CGPoint(x: 6, y: -4)); cg.addLine(to: CGPoint(x: 4, y: 5))
                cg.strokePath()
            }
        }
        // Mid: Latte mug
        withToroidalTransform(cg, tx: 96, ty: 24, scale: 0.94, degrees: 8) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -12, y: -6, width: 24, height: 22), radius: 6, isMask: isMask)
            cg.addArc(center: CGPoint(x: 12, y: 5), radius: 5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
            cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -4, y: -11)); cg.addLine(to: CGPoint(x: -4, y: -16))
                cg.move(to: CGPoint(x: 4, y: -11)); cg.addLine(to: CGPoint(x: 4, y: -16))
                cg.strokePath()
            }
        }
        // Hero: Teapot
        withToroidalTransform(cg, tx: 162, ty: 38, scale: 1.08, degrees: -6) {
            let rect = CGRect(x: -13, y: -9, width: 26, height: 22)
            withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
            cg.strokeEllipse(in: rect)
            cg.move(to: CGPoint(x: -4, y: -12)); cg.addLine(to: CGPoint(x: 4, y: -12))
            cg.move(to: CGPoint(x: 13, y: -1)); cg.addLine(to: CGPoint(x: 21, y: -7))
            cg.addArc(center: CGPoint(x: -13, y: 2), radius: 5, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: false)
            cg.strokePath()
        }
        // Edge: Cherries
        withToroidalTransform(cg, tx: 222, ty: 24, scale: 0.90, degrees: 8) {
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: -14)); cg.addQuadCurve(to: CGPoint(x: -8, y: 6), control: CGPoint(x: -6, y: -4))
                cg.move(to: CGPoint(x: 0, y: -14)); cg.addQuadCurve(to: CGPoint(x: 8, y: 6), control: CGPoint(x: 6, y: -4))
                cg.strokePath()
            }
            fillAndStrokeCircle(cg, cx: -8, cy: 10, r: 5.5, isMask: isMask)
            fillAndStrokeCircle(cg, cx: 8, cy: 10, r: 5.5, isMask: isMask)
        }
        // Edge: Open book
        withToroidalTransform(cg, tx: 18, ty: 102, scale: 0.94, degrees: 8) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -18, y: -8)); cg.addQuadCurve(to: CGPoint(x: 0, y: -6), control: CGPoint(x: -8, y: -12))
                cg.addQuadCurve(to: CGPoint(x: 18, y: -8), control: CGPoint(x: 8, y: -12))
                cg.addLine(to: CGPoint(x: 18, y: 12))
                cg.addQuadCurve(to: CGPoint(x: 0, y: 14), control: CGPoint(x: 8, y: 8))
                cg.addQuadCurve(to: CGPoint(x: -18, y: 12), control: CGPoint(x: -8, y: 8))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: -6)); cg.addLine(to: CGPoint(x: 0, y: 14)); cg.strokePath()
            }
        }
        // Hero: Vinyl record
        withToroidalTransform(cg, tx: 90, ty: 112, scale: 1.12) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 15.5, isMask: isMask)
            withDetail(cg) {
                cg.setLineDash(phase: 0, lengths: [6, 5])
                strokeCircle(cg, cx: 0, cy: 0, r: 9.5)
            }
            strokeCircle(cg, cx: 0, cy: 0, r: 4)
        }
        // Mid: Potted succulent
        withToroidalTransform(cg, tx: 174, ty: 94, scale: 0.95, degrees: -8) {
            let pot = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -10, y: 4)); cg.addLine(to: CGPoint(x: 10, y: 4))
                cg.addLine(to: CGPoint(x: 7, y: 16)); cg.addLine(to: CGPoint(x: -7, y: 16)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { pot(); cg.fillPath() }
            pot(); cg.strokePath()
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addLine(to: CGPoint(x: 0, y: -12))
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addQuadCurve(to: CGPoint(x: -10, y: -6), control: CGPoint(x: -10, y: 2))
            cg.move(to: CGPoint(x: 0, y: 4)); cg.addQuadCurve(to: CGPoint(x: 10, y: -6), control: CGPoint(x: 10, y: 2))
            cg.strokePath()
        }
        // Hero: Cupcake
        withToroidalTransform(cg, tx: 210, ty: 152, scale: 1.10, degrees: 10) {
            let base = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -11, y: 2)); cg.addLine(to: CGPoint(x: 11, y: 2))
                cg.addLine(to: CGPoint(x: 8, y: 15)); cg.addLine(to: CGPoint(x: -8, y: 15)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { base(); cg.fillPath() }
            base(); cg.strokePath()
            cg.addArc(center: CGPoint(x: 0, y: 2), radius: 12, startAngle: .pi, endAngle: 0, clockwise: false)
            cg.strokePath()
            fillAndStrokeCircle(cg, cx: 0, cy: -12, r: 2.5, isMask: isMask)
        }
        // Mid: Donut
        withToroidalTransform(cg, tx: 124, ty: 160, scale: 0.94) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 14, isMask: isMask)
            strokeCircle(cg, cx: 0, cy: 0, r: 5)
        }
        // Mid: Cozy lamp
        withToroidalTransform(cg, tx: 42, ty: 166, scale: 0.92, degrees: -6) {
            let shade = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -10, y: 0)); cg.addLine(to: CGPoint(x: -6, y: -15))
                cg.addLine(to: CGPoint(x: 6, y: -15)); cg.addLine(to: CGPoint(x: 10, y: 0)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { shade(); cg.fillPath() }
            shade(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: 0)); cg.addLine(to: CGPoint(x: 0, y: 14))
                cg.move(to: CGPoint(x: -7, y: 14)); cg.addLine(to: CGPoint(x: 7, y: 14))
                cg.strokePath()
            }
        }
        // Hero: Cake slice
        withToroidalTransform(cg, tx: 132, ty: 208, scale: 1.08, degrees: -8) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -13, y: 12)); cg.addLine(to: CGPoint(x: 13, y: 12))
                cg.addLine(to: CGPoint(x: 13, y: -2)); cg.addLine(to: CGPoint(x: -3, y: -12)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) { cg.move(to: CGPoint(x: -13, y: 5)); cg.addLine(to: CGPoint(x: 13, y: 5)); cg.strokePath() }
        }
        // Mid: Coffee bean, paw, jar & accents
        withToroidalTransform(cg, tx: 202, ty: 218, scale: 0.92, degrees: 28) {
            let rect = CGRect(x: -8, y: -12, width: 16, height: 24)
            withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
            cg.strokeEllipse(in: rect)
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: -12)); cg.addCurve(to: CGPoint(x: 0, y: 12), control1: CGPoint(x: -4, y: -4), control2: CGPoint(x: 4, y: 4))
                cg.strokePath()
            }
        }
        withToroidalTransform(cg, tx: 16, ty: 218, scale: 0.88, degrees: 12) {
            drawPaw(cg, cx: 0, cy: 0, s: 12, isMask: isMask)
        }
        withToroidalTransform(cg, tx: 238, ty: 88, scale: 0.68) {
            drawSparkle(cg, cx: 0, cy: 0, r: 11, isMask: isMask)
        }
        drawSparkle(cg, cx: 64, cy: 66, r: 6.0, filled: true)
        drawSparkle(cg, cx: 134, cy: 66, r: 5.2, filled: true)
        drawSparkle(cg, cx: 70, cy: 196, r: 5.5, filled: true)
        drawFillerDots(cg, dots: [(156, 130, 1.9), (64, 144, 1.8), (224, 192, 1.8), (118, 8, 1.9), (176, 190, 1.9)])
    }

    // 4. Botanical Garden (half-drop staggered duotone)
    private static func drawBotanical(in cg: CGContext, isMask: Bool) {
        // Hero: Monstera-inspired leaf
        withToroidalTransform(cg, tx: 32, ty: 32, scale: 1.14, degrees: -14) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: 0, y: -19))
                cg.addCurve(to: CGPoint(x: 0, y: 13), control1: CGPoint(x: -18, y: -13), control2: CGPoint(x: -18, y: 14))
                cg.addCurve(to: CGPoint(x: 0, y: -19), control1: CGPoint(x: 18, y: 14), control2: CGPoint(x: 18, y: -13))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: 0, y: 19)); cg.addLine(to: CGPoint(x: 0, y: -15))
                cg.move(to: CGPoint(x: -11, y: -4)); cg.addLine(to: CGPoint(x: -4, y: -4))
                cg.move(to: CGPoint(x: 4, y: -4)); cg.addLine(to: CGPoint(x: 11, y: -4))
                cg.strokePath()
            }
        }
        // Mid: Ginkgo fan
        withToroidalTransform(cg, tx: 98, ty: 24, scale: 0.94, degrees: 12) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: 0, y: 4)); cg.addLine(to: CGPoint(x: -16, y: -6))
                cg.addQuadCurve(to: CGPoint(x: 0, y: -10), control: CGPoint(x: -8, y: -18))
                cg.addQuadCurve(to: CGPoint(x: 16, y: -6), control: CGPoint(x: 8, y: -18))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: 18)); cg.addLine(to: CGPoint(x: 0, y: 2)); cg.strokePath() }
        }
        // Hero: Fern frond
        withToroidalTransform(cg, tx: 162, ty: 38, scale: 1.08, degrees: 24) {
            cg.move(to: CGPoint(x: 0, y: 19)); cg.addLine(to: CGPoint(x: 0, y: -19)); cg.strokePath()
            withDetail(cg, alpha: 0.78) {
                for y in [-12, -4, 4, 12] as [CGFloat] {
                    cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: -9, y: y - 4))
                    cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: 9, y: y - 4))
                }
                cg.strokePath()
            }
        }
        // Edge: Butterfly
        withToroidalTransform(cg, tx: 222, ty: 26, scale: 0.92, degrees: -16) {
            cg.move(to: CGPoint(x: 0, y: -10)); cg.addLine(to: CGPoint(x: 0, y: 10)); cg.strokePath()
            for rect in [
                CGRect(x: -13, y: -10, width: 12, height: 10),
                CGRect(x: 1, y: -10, width: 12, height: 10),
                CGRect(x: -10, y: 1, width: 9, height: 8),
                CGRect(x: 1, y: 1, width: 9, height: 8),
            ] {
                withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
                cg.strokeEllipse(in: rect)
            }
        }
        // Edge: Eucalyptus sprig
        withToroidalTransform(cg, tx: 16, ty: 104, scale: 0.92, degrees: 28) {
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: -20)); cg.addLine(to: CGPoint(x: 0, y: 20)); cg.strokePath() }
            fillAndStrokeCircle(cg, cx: -7, cy: -10, r: 5, isMask: isMask)
            fillAndStrokeCircle(cg, cx: 7, cy: -4, r: 5, isMask: isMask)
            fillAndStrokeCircle(cg, cx: -7, cy: 5, r: 5, isMask: isMask)
            fillAndStrokeCircle(cg, cx: 7, cy: 11, r: 5, isMask: isMask)
        }
        // Hero: Wildflower
        withToroidalTransform(cg, tx: 90, ty: 110, scale: 1.12) {
            fillCircle(cg, cx: 0, cy: 0, r: 4)
            for i in 0..<5 {
                let a = CGFloat(i) * (2 * .pi / 5) - .pi / 2
                fillAndStrokeCircle(cg, cx: cos(a) * 10, cy: sin(a) * 10, r: 5, isMask: isMask)
            }
        }
        // Mid: Mushroom
        withToroidalTransform(cg, tx: 174, ty: 94, scale: 0.95, degrees: -8) {
            let cap = {
                cg.beginPath()
                cg.addArc(center: CGPoint(x: 0, y: 2), radius: 14, startAngle: .pi, endAngle: 0, clockwise: false)
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { cap(); cg.fillPath() }
            cap(); cg.strokePath()
            strokeRoundedRect(cg, rect: CGRect(x: -4, y: 2, width: 8, height: 14), radius: 3)
            fillCircle(cg, cx: -5, cy: -4, r: 1.7); fillCircle(cg, cx: 5, cy: -2, r: 1.5)
        }
        // Hero: Acorn
        withToroidalTransform(cg, tx: 210, ty: 154, scale: 1.10, degrees: 18) {
            let cap = {
                cg.beginPath()
                cg.addArc(center: CGPoint(x: 0, y: 0), radius: 11, startAngle: .pi, endAngle: 0, clockwise: false)
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { cap(); cg.fillPath() }
            cap(); cg.strokePath()
            strokeRoundedRect(cg, rect: CGRect(x: -9, y: 0, width: 18, height: 16), radius: 8)
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: -11)); cg.addLine(to: CGPoint(x: 0, y: -16)); cg.strokePath() }
        }
        // Mid: Leafy twig, simple leaf, clover, tulip & accents
        withToroidalTransform(cg, tx: 42, ty: 168, scale: 0.95, degrees: -18) {
            withDetail(cg) { cg.move(to: CGPoint(x: -16, y: 12)); cg.addQuadCurve(to: CGPoint(x: 16, y: -12), control: CGPoint(x: 0, y: 2)); cg.strokePath() }
            for rect in [CGRect(x: -14, y: -6, width: 12, height: 7), CGRect(x: 2, y: -2, width: 12, height: 7)] {
                withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
                cg.strokeEllipse(in: rect)
            }
        }
        withToroidalTransform(cg, tx: 122, ty: 158, scale: 0.94, degrees: 22) {
            let build = {
                cg.beginPath()
                cg.move(to: CGPoint(x: 0, y: -17))
                cg.addCurve(to: CGPoint(x: 0, y: 17), control1: CGPoint(x: 14, y: -7), control2: CGPoint(x: 14, y: 7))
                cg.addCurve(to: CGPoint(x: 0, y: -17), control1: CGPoint(x: -14, y: 7), control2: CGPoint(x: -14, y: -7))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { build(); cg.fillPath() }
            build(); cg.strokePath()
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: -15)); cg.addLine(to: CGPoint(x: 0, y: 15)); cg.strokePath() }
        }
        withToroidalTransform(cg, tx: 128, ty: 208, scale: 1.08, degrees: 15) {
            for (dx, dy) in [(-6, -6), (6, -6), (-6, 6), (6, 6)] as [(CGFloat, CGFloat)] {
                fillAndStrokeCircle(cg, cx: dx, cy: dy, r: 5.5, isMask: isMask)
            }
        }
        withToroidalTransform(cg, tx: 202, ty: 220, scale: 0.92, degrees: -10) {
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: 18)); cg.addLine(to: CGPoint(x: 0, y: 2)); cg.strokePath() }
            let cup = {
                cg.beginPath()
                cg.addArc(center: CGPoint(x: 0, y: -6), radius: 8, startAngle: 0, endAngle: .pi, clockwise: false)
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { cup(); cg.fillPath() }
            cup(); cg.strokePath()
        }
        withToroidalTransform(cg, tx: 16, ty: 218, scale: 0.88) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 10, isMask: isMask)
            withDetail(cg) { strokeCircle(cg, cx: 0, cy: 0, r: 5) }
        }
        drawSparkle(cg, cx: 66, cy: 66, r: 5.8, filled: true)
        drawSparkle(cg, cx: 132, cy: 66, r: 5.0, filled: true)
        drawSparkle(cg, cx: 234, cy: 90, r: 5.8, filled: true)
        drawFillerDots(cg, dots: [(156, 130, 1.9), (68, 196, 2.0), (176, 190, 1.8), (118, 6, 1.9), (224, 192, 1.8)])
    }

    // 5. Coastal Voyage (half-drop staggered duotone)
    private static func drawVoyage(in cg: CGContext, isMask: Bool) {
        // Hero: Sailboat
        withToroidalTransform(cg, tx: 30, ty: 30, scale: 1.12, degrees: -4) {
            let hull = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -16, y: 6)); cg.addLine(to: CGPoint(x: 16, y: 6))
                cg.addLine(to: CGPoint(x: 11, y: 13)); cg.addLine(to: CGPoint(x: -11, y: 13)); cg.closePath()
            }
            let sail = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -2, y: -16)); cg.addLine(to: CGPoint(x: 12, y: 2)); cg.addLine(to: CGPoint(x: -2, y: 2)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { hull(); cg.fillPath(); sail(); cg.fillPath() }
            hull(); cg.strokePath(); sail(); cg.strokePath()
            cg.move(to: CGPoint(x: -2, y: -16)); cg.addLine(to: CGPoint(x: -2, y: 4)); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -2, y: -12)); cg.addLine(to: CGPoint(x: -12, y: 2)); cg.addLine(to: CGPoint(x: -2, y: 2)); cg.strokePath()
            }
        }
        // Mid: Compass rose
        withToroidalTransform(cg, tx: 96, ty: 24, scale: 0.94) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 15, isMask: isMask)
            drawSparkle(cg, cx: 0, cy: 0, r: 10.5, isMask: isMask)
        }
        // Hero: Lighthouse
        withToroidalTransform(cg, tx: 162, ty: 38, scale: 1.08, degrees: 6) {
            let tower = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -8, y: 14)); cg.addLine(to: CGPoint(x: -5, y: -12))
                cg.addLine(to: CGPoint(x: 5, y: -12)); cg.addLine(to: CGPoint(x: 8, y: 14)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { tower(); cg.fillPath() }
            tower(); cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -6, y: -2)); cg.addLine(to: CGPoint(x: 6, y: -2))
                cg.move(to: CGPoint(x: -7, y: 6)); cg.addLine(to: CGPoint(x: 7, y: 6))
                cg.move(to: CGPoint(x: 10, y: -16)); cg.addLine(to: CGPoint(x: 18, y: -20))
                cg.strokePath()
            }
        }
        // Edge: Airplane
        withToroidalTransform(cg, tx: 222, ty: 26, scale: 0.92, degrees: 22) {
            cg.move(to: CGPoint(x: -14, y: 0)); cg.addLine(to: CGPoint(x: 14, y: 0))
            cg.move(to: CGPoint(x: 2, y: -12)); cg.addLine(to: CGPoint(x: -4, y: 0)); cg.addLine(to: CGPoint(x: 2, y: 12))
            cg.strokePath()
        }
        // Edge: Seashell
        withToroidalTransform(cg, tx: 16, ty: 104, scale: 0.94, degrees: -14) {
            let shell = {
                cg.beginPath()
                cg.addArc(center: CGPoint(x: 0, y: 0), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
                cg.addLine(to: CGPoint(x: 0, y: 14)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { shell(); cg.fillPath() }
            shell(); cg.strokePath()
            withDetail(cg) { cg.move(to: CGPoint(x: 0, y: 14)); cg.addLine(to: CGPoint(x: 0, y: -12)); cg.strokePath() }
        }
        // Hero: Anchor
        withToroidalTransform(cg, tx: 90, ty: 112, scale: 1.10, degrees: 12) {
            fillAndStrokeCircle(cg, cx: 0, cy: -11, r: 3.5, isMask: isMask)
            cg.move(to: CGPoint(x: 0, y: -7.5)); cg.addLine(to: CGPoint(x: 0, y: 13))
            cg.move(to: CGPoint(x: -8, y: -2)); cg.addLine(to: CGPoint(x: 8, y: -2))
            cg.addArc(center: CGPoint(x: 0, y: 3), radius: 10, startAngle: 0, endAngle: .pi, clockwise: false)
            cg.strokePath()
        }
        // Mid: Sunglasses
        withToroidalTransform(cg, tx: 174, ty: 92, scale: 0.95, degrees: -10) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -16, y: -5, width: 13, height: 10), radius: 5, isMask: isMask)
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: 3, y: -5, width: 13, height: 10), radius: 5, isMask: isMask)
            cg.move(to: CGPoint(x: -3, y: -1)); cg.addLine(to: CGPoint(x: 3, y: -1)); cg.strokePath()
        }
        // Hero: Suitcase
        withToroidalTransform(cg, tx: 210, ty: 154, scale: 1.08, degrees: 8) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -16, y: -8, width: 32, height: 22), radius: 4, isMask: isMask)
            strokeRoundedRect(cg, rect: CGRect(x: -6, y: -14, width: 12, height: 6), radius: 2)
            withDetail(cg) {
                cg.move(to: CGPoint(x: -7, y: -8)); cg.addLine(to: CGPoint(x: -7, y: 14))
                cg.move(to: CGPoint(x: 7, y: -8)); cg.addLine(to: CGPoint(x: 7, y: 14))
                cg.strokePath()
            }
        }
        // Mid: Postcard, palm, waves, buoy, sun, fish
        withToroidalTransform(cg, tx: 42, ty: 168, scale: 0.92, degrees: -8) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -17, y: -11, width: 34, height: 22), radius: 3, isMask: isMask)
            withDetail(cg) {
                strokeRoundedRect(cg, rect: CGRect(x: 5, y: -7, width: 8, height: 8), radius: 1)
                cg.move(to: CGPoint(x: -12, y: -1)); cg.addLine(to: CGPoint(x: 0, y: -1))
                cg.move(to: CGPoint(x: -12, y: 4)); cg.addLine(to: CGPoint(x: -2, y: 4))
                cg.strokePath()
            }
        }
        withToroidalTransform(cg, tx: 124, ty: 160, scale: 0.92, degrees: -12) {
            cg.move(to: CGPoint(x: 0, y: 16)); cg.addLine(to: CGPoint(x: 0, y: -14)); cg.strokePath()
            withDetail(cg, alpha: 0.78) {
                for dy in [-10, -2, 6] as [CGFloat] {
                    cg.move(to: CGPoint(x: 0, y: dy)); cg.addLine(to: CGPoint(x: -10, y: dy + 4))
                    cg.move(to: CGPoint(x: 0, y: dy)); cg.addLine(to: CGPoint(x: 10, y: dy + 4))
                }
                cg.strokePath()
            }
        }
        withToroidalTransform(cg, tx: 128, ty: 210, scale: 1.08, degrees: 10) {
            let body = {
                cg.beginPath()
                cg.move(to: CGPoint(x: -14, y: 0)); cg.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: -1, y: -12))
                cg.addQuadCurve(to: CGPoint(x: -14, y: 0), control: CGPoint(x: -1, y: 12))
                cg.closePath()
            }
            withFill(cg, isMask: isMask) { body(); cg.fillPath() }
            body(); cg.strokePath()
            cg.move(to: CGPoint(x: 12, y: 0)); cg.addLine(to: CGPoint(x: 20, y: -7)); cg.addLine(to: CGPoint(x: 20, y: 7)); cg.closePath(); cg.strokePath()
            fillCircle(cg, cx: -6, cy: -2, r: 1.5)
        }
        withToroidalTransform(cg, tx: 202, ty: 220, scale: 0.94) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 8, isMask: isMask)
            withDetail(cg, alpha: 0.8) {
                for i in 0..<8 {
                    let a = CGFloat(i) * (.pi / 4)
                    cg.move(to: CGPoint(x: cos(a) * 11, y: sin(a) * 11))
                    cg.addLine(to: CGPoint(x: cos(a) * 15, y: sin(a) * 15))
                }
                cg.strokePath()
            }
        }
        withToroidalTransform(cg, tx: 16, ty: 218, scale: 0.88) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 13, isMask: isMask)
            strokeCircle(cg, cx: 0, cy: 0, r: 6)
        }
        withToroidalTransform(cg, tx: 66, ty: 66, scale: 0.82) {
            withDetail(cg) {
                cg.move(to: CGPoint(x: -14, y: 0)); cg.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: -7, y: -7))
                cg.addQuadCurve(to: CGPoint(x: 14, y: 0), control: CGPoint(x: 7, y: -7)); cg.strokePath()
            }
        }
        drawSparkle(cg, cx: 134, cy: 66, r: 5.0, filled: true)
        drawSparkle(cg, cx: 234, cy: 88, r: 5.5, filled: true)
        drawFillerDots(cg, dots: [(156, 130, 1.9), (68, 196, 1.9), (176, 190, 1.8), (118, 6, 1.8), (224, 192, 1.9)])
    }

    // 6. Cats & Paws (half-drop staggered duotone)
    private static func drawPets(in cg: CGContext, isMask: Bool) {
        // Hero: Cat face
        withToroidalTransform(cg, tx: 32, ty: 34, scale: 1.12, degrees: -10) {
            fillAndStrokeCircle(cg, cx: 0, cy: 2, r: 14, isMask: isMask)
            cg.move(to: CGPoint(x: -12, y: -6)); cg.addLine(to: CGPoint(x: -10, y: -18)); cg.addLine(to: CGPoint(x: -3, y: -11))
            cg.move(to: CGPoint(x: 12, y: -6)); cg.addLine(to: CGPoint(x: 10, y: -18)); cg.addLine(to: CGPoint(x: 3, y: -11))
            cg.strokePath()
            withDetail(cg) {
                cg.move(to: CGPoint(x: -18, y: 2)); cg.addLine(to: CGPoint(x: -11, y: 2))
                cg.move(to: CGPoint(x: 11, y: 2)); cg.addLine(to: CGPoint(x: 18, y: 2))
                cg.strokePath()
            }
            fillCircle(cg, cx: -5, cy: 0, r: 1.6); fillCircle(cg, cx: 5, cy: 0, r: 1.6)
        }
        // Mid: Paw
        withToroidalTransform(cg, tx: 96, ty: 24, scale: 0.94, degrees: 16) {
            drawPaw(cg, cx: 0, cy: 0, s: 13.5, isMask: isMask)
        }
        // Hero: Yarn ball
        withToroidalTransform(cg, tx: 162, ty: 38, scale: 1.08) {
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 14, isMask: isMask)
            withDetail(cg) {
                cg.move(to: CGPoint(x: -11, y: -6)); cg.addQuadCurve(to: CGPoint(x: 11, y: -6), control: CGPoint(x: 0, y: 2))
                cg.move(to: CGPoint(x: -13, y: 3)); cg.addQuadCurve(to: CGPoint(x: 13, y: 2), control: CGPoint(x: 0, y: 10))
                cg.strokePath()
            }
        }
        // Edge: Heart
        withToroidalTransform(cg, tx: 222, ty: 26, scale: 0.92, degrees: 12) {
            drawHeart(cg, cx: 0, cy: 0, s: 12, isMask: isMask)
        }
        // Edge: Fishbone
        withToroidalTransform(cg, tx: 18, ty: 104, scale: 0.94, degrees: -18) {
            withDetail(cg) {
                cg.move(to: CGPoint(x: -10, y: 0)); cg.addLine(to: CGPoint(x: 12, y: 0))
                cg.move(to: CGPoint(x: 2, y: -6)); cg.addLine(to: CGPoint(x: 2, y: 6))
                cg.move(to: CGPoint(x: 7, y: -4)); cg.addLine(to: CGPoint(x: 7, y: 4))
                cg.strokePath()
            }
            cg.move(to: CGPoint(x: 12, y: 0)); cg.addLine(to: CGPoint(x: 18, y: -6)); cg.addLine(to: CGPoint(x: 18, y: 6)); cg.closePath(); cg.strokePath()
            fillAndStrokeCircle(cg, cx: -12, cy: 0, r: 5, isMask: isMask)
        }
        // Hero: Sleeping curled cat
        withToroidalTransform(cg, tx: 90, ty: 112, scale: 1.12, degrees: 6) {
            let rect = CGRect(x: -17, y: -12, width: 34, height: 24)
            withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
            cg.strokeEllipse(in: rect)
            cg.move(to: CGPoint(x: -12, y: -8)); cg.addLine(to: CGPoint(x: -9, y: -16)); cg.addLine(to: CGPoint(x: -3, y: -11))
            cg.strokePath()
        }
        // Mid: Bell
        withToroidalTransform(cg, tx: 174, ty: 94, scale: 0.95, degrees: -10) {
            let bell = {
                cg.beginPath()
                cg.addArc(center: CGPoint(x: 0, y: -4), radius: 11, startAngle: .pi, endAngle: 0, clockwise: false)
                cg.addLine(to: CGPoint(x: 13, y: 6)); cg.addLine(to: CGPoint(x: -13, y: 6)); cg.closePath()
            }
            withFill(cg, isMask: isMask) { bell(); cg.fillPath() }
            bell(); cg.strokePath()
            fillAndStrokeCircle(cg, cx: 0, cy: 9, r: 2.5, isMask: isMask)
        }
        // Hero: Milk carton
        withToroidalTransform(cg, tx: 210, ty: 152, scale: 1.08, degrees: 10) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -10, y: -4, width: 20, height: 20), radius: 3, isMask: isMask)
            cg.move(to: CGPoint(x: -10, y: -4)); cg.addLine(to: CGPoint(x: -5, y: -12)); cg.addLine(to: CGPoint(x: 5, y: -12)); cg.addLine(to: CGPoint(x: 10, y: -4))
            cg.strokePath()
        }
        // Mid: Paw, bow, mouse, pillow, sparkle
        withToroidalTransform(cg, tx: 42, ty: 166, scale: 0.92, degrees: -20) {
            drawPaw(cg, cx: 0, cy: 0, s: 12, isMask: isMask)
        }
        withToroidalTransform(cg, tx: 124, ty: 160, scale: 0.92, degrees: 12) {
            for rect in [CGRect(x: -14, y: -6, width: 13, height: 12), CGRect(x: 1, y: -6, width: 13, height: 12)] {
                withFill(cg, isMask: isMask) { cg.fillEllipse(in: rect) }
                cg.strokeEllipse(in: rect)
            }
            fillCircle(cg, cx: 0, cy: 0, r: 3)
        }
        withToroidalTransform(cg, tx: 128, ty: 210, scale: 1.08, degrees: -8) {
            fillAndStrokeRoundedRect(cg, rect: CGRect(x: -14, y: -11, width: 28, height: 22), radius: 7, isMask: isMask)
            fillAndStrokeCircle(cg, cx: 0, cy: 0, r: 2.5, isMask: isMask)
        }
        withToroidalTransform(cg, tx: 202, ty: 220, scale: 0.94, degrees: 12) {
            let body = CGRect(x: -12, y: -7, width: 24, height: 14)
            withFill(cg, isMask: isMask) { cg.fillEllipse(in: body) }
            cg.strokeEllipse(in: body)
            withDetail(cg) {
                cg.move(to: CGPoint(x: 12, y: 0)); cg.addQuadCurve(to: CGPoint(x: 22, y: -8), control: CGPoint(x: 18, y: 0)); cg.strokePath()
            }
            fillCircle(cg, cx: -6, cy: -2, r: 1.4)
        }
        withToroidalTransform(cg, tx: 16, ty: 218, scale: 0.88, degrees: -12) {
            drawSparkle(cg, cx: 0, cy: 0, r: 11, isMask: isMask)
        }
        drawSparkle(cg, cx: 66, cy: 66, r: 5.8, filled: true)
        drawSparkle(cg, cx: 134, cy: 66, r: 5.0, filled: true)
        drawSparkle(cg, cx: 234, cy: 90, r: 5.5, filled: true)
        drawFillerDots(cg, dots: [(156, 130, 1.9), (68, 196, 1.9), (176, 190, 1.8), (118, 6, 1.8), (224, 192, 1.9)])
    }

    // 7. Seigaiha (True back-to-front occluded Japanese wave scallops)
    private static func drawSeigaiha(in cg: CGContext, isMask: Bool) {
        let rings: [(r: CGFloat, width: CGFloat, alpha: CGFloat)] = [
            (59, 2.15, 1.00),
            (47, 1.20, 0.62),
            (35, 1.10, 0.54),
            (23, 1.00, 0.46),
            (11, 0.95, 0.38),
        ]
        // Vertical step 40pt (period 80pt → 3 exact cycles in 240pt), horizontal step 120pt (2 exact cycles in 240pt).
        for rowIndex in -2...8 {
            let cy = CGFloat(rowIndex) * 40
            let xs: [CGFloat] = rowIndex.isMultiple(of: 2) ? [-120, 0, 120, 240, 360] : [-60, 60, 180, 300]
            for cx in xs {
                // Punch transparent disc so front scallops cleanly occlude rows behind without hiding the underlying MeshGradient.
                cg.saveGState()
                cg.setBlendMode(.clear)
                fillCircle(cg, cx: cx, cy: cy, r: 60)
                cg.restoreGState()

                if !isMask {
                    cg.saveGState()
                    cg.setAlpha(0.11)
                    fillCircle(cg, cx: cx, cy: cy, r: 59)
                    cg.restoreGState()
                }

                for ring in rings {
                    cg.saveGState()
                    cg.setLineWidth(ring.width)
                    cg.setAlpha(ring.alpha)
                    strokeCircle(cg, cx: cx, cy: cy, r: ring.r)
                    cg.restoreGState()
                }

                cg.saveGState()
                cg.setAlpha(0.78)
                fillCircle(cg, cx: cx, cy: cy, r: 2.5)
                cg.restoreGState()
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

    private static func fillPolygon(_ context: inout GraphicsContext, points: [CGPoint], color: Color) {
        guard let first = points.first else { return }
        var p = Path()
        p.move(to: first)
        for pt in points.dropFirst() { p.addLine(to: pt) }
        p.closeSubpath()
        context.fill(p, with: .color(color))
    }

    private static func drawMistyPeaks(in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        let w = size.width, h = size.height
        let sky = dark
            ? Gradient(colors: [rgb(0x060B1E), rgb(0x112446), rgb(0x1E425D), rgb(0x0D1F30)])
            : Gradient(colors: [rgb(0x6EA8DE), rgb(0xD7C8D8), rgb(0xFAD4B8), rgb(0xB9C7DB)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        if dark {
            drawStarField(in: &context, size: size, color: rgb(0xF0F6FF, 0.78), count: 34)
            // Dual layered aurora curtains
            var aur1 = Path()
            aur1.move(to: CGPoint(x: -w * 0.06, y: h * 0.31))
            aur1.addQuadCurve(to: CGPoint(x: w * 0.54, y: h * 0.23), control: CGPoint(x: w * 0.25, y: h * 0.14))
            aur1.addQuadCurve(to: CGPoint(x: w * 1.08, y: h * 0.16), control: CGPoint(x: w * 0.79, y: h * 0.31))
            aur1.addLine(to: CGPoint(x: w * 1.08, y: h * 0.33))
            aur1.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.32), control: CGPoint(x: w * 0.75, y: h * 0.40))
            aur1.addQuadCurve(to: CGPoint(x: -w * 0.06, y: h * 0.38), control: CGPoint(x: w * 0.17, y: h * 0.26))
            aur1.closeSubpath()
            let g1 = Gradient(colors: [rgb(0x3AE8C2, 0), rgb(0x48F2CE, min(0.45, 0.34 * boost)), rgb(0x8B7AFF, min(0.38, 0.28 * boost)), rgb(0x8B7AFF, 0)])
            context.fill(aur1, with: .linearGradient(g1, startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.34)))

            var aur2 = Path()
            aur2.move(to: CGPoint(x: -w * 0.06, y: h * 0.26))
            aur2.addQuadCurve(to: CGPoint(x: w * 0.61, y: h * 0.22), control: CGPoint(x: w * 0.28, y: h * 0.11))
            aur2.addQuadCurve(to: CGPoint(x: w * 1.08, y: h * 0.14), control: CGPoint(x: w * 0.83, y: h * 0.27))
            aur2.addLine(to: CGPoint(x: w * 1.08, y: h * 0.20))
            aur2.addQuadCurve(to: CGPoint(x: w * 0.45, y: h * 0.24), control: CGPoint(x: w * 0.77, y: h * 0.31))
            aur2.addQuadCurve(to: CGPoint(x: -w * 0.06, y: h * 0.30), control: CGPoint(x: w * 0.20, y: h * 0.18))
            aur2.closeSubpath()
            let g2 = Gradient(colors: [rgb(0x3AE8C2, 0), rgb(0x3AE8C2, min(0.36, 0.26 * boost)), rgb(0x3AE8C2, 0)])
            context.fill(aur2, with: .linearGradient(g2, startPoint: CGPoint(x: 0, y: h * 0.30), endPoint: CGPoint(x: 0, y: h * 0.12)))
        }

        // Sun / moon 3-stop halo disc + delicate outer ring
        let disc = CGPoint(x: dark ? w * 0.70 : w * 0.53, y: h * (dark ? 0.28 : 0.31))
        let r = min(w, h) * 0.10
        context.fill(
            Path(ellipseIn: CGRect(x: disc.x - r * 3.4, y: disc.y - r * 3.4, width: r * 6.8, height: r * 6.8)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: dark ? rgb(0xD8EBFF, 0.50) : rgb(0xFFF6DC, 0.72), location: 0),
                    .init(color: dark ? rgb(0x87BFFF, 0.22) : rgb(0xFFD39E, 0.34), location: 0.45),
                    .init(color: .clear, location: 1),
                ]),
                center: disc, startRadius: 0, endRadius: r * 3.4
            )
        )
        context.stroke(
            Path(ellipseIn: CGRect(x: disc.x - r * 1.88, y: disc.y - r * 1.88, width: r * 3.76, height: r * 3.76)),
            with: .color(dark ? rgb(0xDDF0FF, 0.22) : rgb(0xFFFFFF, 0.28)), lineWidth: 0.9
        )
        context.fill(
            Path(ellipseIn: CGRect(x: disc.x - r, y: disc.y - r, width: r * 2, height: r * 2)),
            with: .color(dark ? rgb(0xF5FAFF, 0.96) : rgb(0xFFFBF0, 0.96))
        )

        // Two drifting cloud wisps
        let cloudColor = dark ? rgb(0x8ABCE0, 0.08) : rgb(0xFFFFFF, 0.34)
        var c1 = Path()
        c1.move(to: CGPoint(x: -w * 0.04, y: h * 0.38))
        c1.addQuadCurve(to: CGPoint(x: w * 0.30, y: h * 0.37), control: CGPoint(x: w * 0.13, y: h * 0.35))
        c1.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.375), control: CGPoint(x: w * 0.41, y: h * 0.38))
        c1.addLine(to: CGPoint(x: w * 0.48, y: h * 0.39))
        c1.addLine(to: CGPoint(x: -w * 0.04, y: h * 0.39))
        c1.closeSubpath()
        context.fill(c1, with: .color(cloudColor))

        var c2 = Path()
        c2.move(to: CGPoint(x: w * 0.61, y: h * 0.40))
        c2.addQuadCurve(to: CGPoint(x: w * 0.92, y: h * 0.39), control: CGPoint(x: w * 0.77, y: h * 0.375))
        c2.addLine(to: CGPoint(x: w * 1.04, y: h * 0.39))
        c2.addLine(to: CGPoint(x: w * 1.04, y: h * 0.41))
        c2.addLine(to: CGPoint(x: w * 0.61, y: h * 0.41))
        c2.closeSubpath()
        context.fill(c2, with: .color(cloudColor.opacity(0.82)))

        // Faceted sunlit / shadowed mountain ranges separated by aerial-haze mist bands
        let mistHex: UInt32 = dark ? 0x1E4660 : 0xFBE6D5
        let pt = { (x: CGFloat, y: CGFloat) in CGPoint(x: x * w, y: y * h) }

        // Range 1 (far)
        fillPolygon(&context, points: [pt(0, 0.58), pt(0.23, 0.45), pt(0.35, 0.54), pt(0, 0.65)], color: rgb(dark ? 0x152A44 : 0xACA8C8))
        fillPolygon(&context, points: [pt(0.23, 0.45), pt(0.46, 0.56), pt(0.35, 0.54)], color: rgb(dark ? 0x27486B : 0xDFD2E3))
        fillPolygon(&context, points: [pt(0.35, 0.54), pt(0.66, 0.40), pt(0.77, 0.53), pt(0.48, 0.62)], color: rgb(dark ? 0x152A44 : 0xACA8C8))
        fillPolygon(&context, points: [pt(0.66, 0.40), pt(1, 0.50), pt(1, 0.62), pt(0.77, 0.53)], color: rgb(dark ? 0x27486B : 0xDFD2E3))
        context.fill(
            Path(CGRect(x: 0, y: h * 0.48, width: w, height: h * 0.14)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: rgb(mistHex, 0), location: 0),
                    .init(color: rgb(mistHex, dark ? 0.24 : 0.45), location: 0.6),
                    .init(color: rgb(mistHex, dark ? 0.05 : 0.14), location: 1),
                ]),
                startPoint: CGPoint(x: 0, y: h * 0.48), endPoint: CGPoint(x: 0, y: h * 0.62)
            )
        )

        // Range 2 (mid-back)
        fillPolygon(&context, points: [pt(0, 0.65), pt(0.19, 0.54), pt(0.31, 0.65), pt(0, 0.73)], color: rgb(dark ? 0x102236 : 0x7F8CAE))
        fillPolygon(&context, points: [pt(0.19, 0.54), pt(0.46, 0.64), pt(0.31, 0.65)], color: rgb(dark ? 0x1F3F5E : 0xBAC1D9))
        fillPolygon(&context, points: [pt(0.36, 0.65), pt(0.69, 0.52), pt(0.78, 0.63), pt(0.46, 0.72)], color: rgb(dark ? 0x102236 : 0x7F8CAE))
        fillPolygon(&context, points: [pt(0.69, 0.52), pt(1, 0.61), pt(1, 0.73), pt(0.78, 0.63)], color: rgb(dark ? 0x1F3F5E : 0xBAC1D9))
        var mistBand = Path()
        mistBand.move(to: pt(-0.02, 0.64))
        mistBand.addQuadCurve(to: pt(0.54, 0.63), control: pt(0.26, 0.60))
        mistBand.addQuadCurve(to: pt(1.04, 0.62), control: pt(0.78, 0.66))
        mistBand.addLine(to: pt(1.04, 0.72))
        mistBand.addLine(to: pt(-0.02, 0.72))
        mistBand.closeSubpath()
        context.fill(
            mistBand,
            with: .linearGradient(
                Gradient(colors: [rgb(mistHex, 0), rgb(mistHex, dark ? 0.22 : 0.38)]),
                startPoint: CGPoint(x: 0, y: h * 0.60), endPoint: CGPoint(x: 0, y: h * 0.72)
            )
        )

        // Range 3 (mid-front)
        fillPolygon(&context, points: [pt(0, 0.75), pt(0.27, 0.64), pt(0.37, 0.77), pt(0, 0.84)], color: rgb(dark ? 0x0C1A2A : 0x566A8B))
        fillPolygon(&context, points: [pt(0.27, 0.64), pt(0.55, 0.75), pt(0.37, 0.77)], color: rgb(dark ? 0x18334D : 0x8EA2C2))
        fillPolygon(&context, points: [pt(0.45, 0.77), pt(0.80, 0.63), pt(0.91, 0.78), pt(0.50, 0.86)], color: rgb(dark ? 0x0C1A2A : 0x566A8B))
        fillPolygon(&context, points: [pt(0.80, 0.63), pt(1, 0.70), pt(1, 0.83), pt(0.91, 0.78)], color: rgb(dark ? 0x18334D : 0x8EA2C2))

        // Range 4 (foreground) + subtle sunlit ridge rim
        fillPolygon(&context, points: [pt(0, 0.83), pt(0.34, 0.75), pt(0.44, 1), pt(0, 1)], color: rgb(dark ? 0x070F1B : 0x344763))
        fillPolygon(&context, points: [pt(0.34, 0.75), pt(0.69, 0.83), pt(0.62, 1), pt(0.44, 1)], color: rgb(dark ? 0x11253A : 0x637898))
        fillPolygon(&context, points: [pt(0.57, 0.85), pt(1, 0.76), pt(1, 1), pt(0.62, 1)], color: rgb(dark ? 0x070F1B : 0x344763))
        var rim = Path()
        rim.move(to: pt(0, 0.83)); rim.addLine(to: pt(0.34, 0.75)); rim.addLine(to: pt(0.69, 0.83))
        context.stroke(rim, with: .color(dark ? rgb(0x6CA2C9, 0.16) : rgb(0xFFFFFF, 0.25)), lineWidth: 1.0)
    }

    private static func drawLanternDusk(in context: inout GraphicsContext, size: CGSize, dark: Bool, boost: Double) {
        let w = size.width, h = size.height
        let sky = dark
            ? Gradient(stops: [
                .init(color: rgb(0x070B20), location: 0),
                .init(color: rgb(0x1E1740), location: 0.30),
                .init(color: rgb(0x532544), location: 0.56),
                .init(color: rgb(0x7B3946), location: 0.70),
                .init(color: rgb(0x28162F), location: 0.72),
                .init(color: rgb(0x0B091A), location: 1),
            ])
            : Gradient(stops: [
                .init(color: rgb(0x5D74B2), location: 0),
                .init(color: rgb(0xA88DC4), location: 0.30),
                .init(color: rgb(0xE7B3A4), location: 0.56),
                .init(color: rgb(0xFADAC0), location: 0.70),
                .init(color: rgb(0xA891B8), location: 0.72),
                .init(color: rgb(0x4B436E), location: 1),
            ])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        drawStarField(in: &context, size: size, color: rgb(0xFFF1CE, dark ? 0.68 : 0.42), count: 30)

        // Far-field soft bokeh lantern orbs
        let bokeh: [(CGFloat, CGFloat, CGFloat, Double)] = [
            (0.12, 0.53, 4.5, 0.22), (0.34, 0.58, 3.4, 0.20), (0.87, 0.54, 4.2, 0.22),
            (0.51, 0.62, 2.8, 0.18), (0.69, 0.60, 3.2, 0.19), (0.23, 0.64, 2.5, 0.18),
        ]
        for (bx, by, r, op) in bokeh {
            let pt = CGPoint(x: bx * w, y: by * h)
            context.fill(Path(ellipseIn: CGRect(x: pt.x - r * 2.4, y: pt.y - r * 2.4, width: r * 4.8, height: r * 4.8)),
                         with: .color(rgb(dark ? 0xFFB066 : 0xFFE09E, op * 0.5)))
            context.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                         with: .color(rgb(0xFFE8B5, min(1, op * 1.8))))
        }

        // Tapered paper sky lanterns with bamboo ribs, ember core & dark collar
        let lanterns: [(CGFloat, CGFloat, CGFloat)] = [
            (0.21, 0.26, 1.10), (0.73, 0.21, 1.25), (0.47, 0.34, 0.90),
            (0.84, 0.40, 0.72), (0.30, 0.45, 0.68), (0.62, 0.51, 0.58), (0.15, 0.57, 0.48),
        ]
        let glowAlpha = min(0.62, (dark ? 0.42 : 0.46) * boost)
        let paperGrad = Gradient(colors: [
            rgb(dark ? 0xD9632B : 0xF28F4A),
            rgb(dark ? 0xFFA74A : 0xFFC46B),
            rgb(dark ? 0xFFF0B8 : 0xFFF3CC),
        ])
        for (lx, ly, ls) in lanterns {
            let c = CGPoint(x: lx * w, y: ly * h)
            let glowR = 38 * ls
            context.fill(
                Path(ellipseIn: CGRect(x: c.x - glowR, y: c.y - glowR, width: glowR * 2, height: glowR * 2)),
                with: .radialGradient(Gradient(colors: [rgb(dark ? 0xFF9F4D : 0xFFD080, glowAlpha), .clear]), center: c, startRadius: 0, endRadius: glowR)
            )
            var body = Path()
            body.move(to: CGPoint(x: c.x - 8 * ls, y: c.y + 14 * ls))
            body.addCurve(to: CGPoint(x: c.x - 13 * ls, y: c.y - 11 * ls),
                          control1: CGPoint(x: c.x - 13 * ls, y: c.y + 6 * ls),
                          control2: CGPoint(x: c.x - 16 * ls, y: c.y - 3 * ls))
            body.addCurve(to: CGPoint(x: c.x + 13 * ls, y: c.y - 11 * ls),
                          control1: CGPoint(x: c.x - 10 * ls, y: c.y - 18 * ls),
                          control2: CGPoint(x: c.x + 10 * ls, y: c.y - 18 * ls))
            body.addCurve(to: CGPoint(x: c.x + 8 * ls, y: c.y + 14 * ls),
                          control1: CGPoint(x: c.x + 16 * ls, y: c.y - 3 * ls),
                          control2: CGPoint(x: c.x + 13 * ls, y: c.y + 6 * ls))
            body.closeSubpath()
            context.fill(body, with: .linearGradient(paperGrad, startPoint: CGPoint(x: c.x, y: c.y - 17 * ls), endPoint: CGPoint(x: c.x, y: c.y + 14 * ls)))

            // Horizontal & vertical bamboo ribs
            var ribs = Path()
            ribs.move(to: CGPoint(x: c.x - 12.5 * ls, y: c.y - 4 * ls))
            ribs.addQuadCurve(to: CGPoint(x: c.x + 12.5 * ls, y: c.y - 4 * ls), control: CGPoint(x: c.x, y: c.y - 1 * ls))
            ribs.move(to: CGPoint(x: c.x - 10.5 * ls, y: c.y + 5 * ls))
            ribs.addQuadCurve(to: CGPoint(x: c.x + 10.5 * ls, y: c.y + 5 * ls), control: CGPoint(x: c.x, y: c.y + 8 * ls))
            ribs.move(to: CGPoint(x: c.x - 5.5 * ls, y: c.y + 13.5 * ls))
            ribs.addCurve(to: CGPoint(x: c.x - 3 * ls, y: c.y - 14 * ls),
                          control1: CGPoint(x: c.x - 7 * ls, y: c.y + 5 * ls),
                          control2: CGPoint(x: c.x - 7 * ls, y: c.y - 6 * ls))
            ribs.move(to: CGPoint(x: c.x + 5.5 * ls, y: c.y + 13.5 * ls))
            ribs.addCurve(to: CGPoint(x: c.x + 3 * ls, y: c.y - 14 * ls),
                          control1: CGPoint(x: c.x + 7 * ls, y: c.y + 5 * ls),
                          control2: CGPoint(x: c.x + 7 * ls, y: c.y - 6 * ls))
            context.stroke(ribs, with: .color(rgb(0x9B3C14, 0.25)), lineWidth: max(0.6, 0.85 * ls))

            // Ember core, burner collar & spark
            let emberCenter = CGPoint(x: c.x, y: c.y + 8.5 * ls)
            context.fill(
                Path(ellipseIn: CGRect(x: emberCenter.x - 6.5 * ls, y: emberCenter.y - 7.5 * ls, width: 13 * ls, height: 15 * ls)),
                with: .radialGradient(Gradient(colors: [rgb(0xFFFBE0, 0.98), rgb(0xFFD478, 0.45), .clear]), center: emberCenter, startRadius: 0, endRadius: 7.5 * ls)
            )
            context.fill(Path(ellipseIn: CGRect(x: c.x - 8 * ls, y: c.y + 12.2 * ls, width: 16 * ls, height: 3.6 * ls)), with: .color(rgb(0x4A2112, 0.72)))
            context.fill(Path(ellipseIn: CGRect(x: c.x - 2.2 * ls, y: c.y + 10.3 * ls, width: 4.4 * ls, height: 4.4 * ls)), with: .color(rgb(0xFFF8DC)))
        }

        // Distant silhouetted shore + horizon sheen
        var shore = Path()
        shore.move(to: CGPoint(x: 0, y: h * 0.70))
        shore.addQuadCurve(to: CGPoint(x: w * 0.53, y: h * 0.685), control: CGPoint(x: w * 0.26, y: h * 0.655))
        shore.addQuadCurve(to: CGPoint(x: w, y: h * 0.665), control: CGPoint(x: w * 0.79, y: h * 0.705))
        shore.addLine(to: CGPoint(x: w, y: h * 0.72))
        shore.addLine(to: CGPoint(x: 0, y: h * 0.72))
        shore.closeSubpath()
        context.fill(shore, with: .color(rgb(dark ? 0x1D142C : 0x766087, 0.88)))

        var horizon = Path()
        horizon.move(to: CGPoint(x: 0, y: h * 0.72))
        horizon.addLine(to: CGPoint(x: w, y: h * 0.72))
        context.stroke(horizon, with: .color(rgb(dark ? 0xFFC385 : 0xFFF2D1, 0.28)), lineWidth: 1.0)

        // Shimmering lake reflections below main lanterns
        let reflectionXs: [(CGFloat, CGFloat)] = [(0.21, 0.9), (0.30, 0.85), (0.47, 0.9), (0.62, 0.85), (0.73, 1.2), (0.84, 0.8)]
        for (idx, item) in reflectionXs.enumerated() {
            for k in 0..<6 {
                let ry = h * 0.74 + CGFloat(k) * (h * 0.036) + (idx.isMultiple(of: 2) ? 0 : h * 0.012)
                let rw = max(6, (22 - CGFloat(k) * 2) * item.1) * (w / 344)
                let rh = (1.8 + CGFloat(k) * 0.22) * (w / 344)
                let rx = item.0 * w + CGFloat(sin(Double(k * 2 + idx))) * 4
                let alpha = max(0.06, 0.40 - Double(k) * 0.055)
                context.fill(
                    Path(ellipseIn: CGRect(x: rx - rw, y: ry - rh, width: rw * 2, height: rh * 2)),
                    with: .color(rgb(dark ? 0xFFAD5B : 0xFFE2A8, alpha))
                )
            }
        }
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

    private static func drawStarField(in context: inout GraphicsContext, size: CGSize, color: Color, count: Int) {
        var path = Path()
        for i in 0..<count {
            let x = CGFloat((i * 67 + 29) % 332 + 12) / 360 * size.width
            let y = CGFloat((i * 43 + 17) % 270 + 14) / 720 * size.height
            let r: CGFloat = i.isMultiple(of: 7) ? 1.85 : (i.isMultiple(of: 3) ? 1.25 : 0.85)
            path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        context.fill(path, with: .color(color))
    }
}
