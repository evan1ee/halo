import SwiftUI

/// Bespoke clean-room vector motifs laid subtly over each `RoomBackdropScene`.
enum RoomBackdropMotif: Sendable {
    case sunbeams
    case tide
    case botanical
    case ripples
    case dunes
    case petals
    case linen
    case constellation
    case paper
    case aurora
    case doodles
    case arches
}

enum RoomBackdropPatterns {
    static func draw(_ motif: RoomBackdropMotif, in context: inout GraphicsContext, size: CGSize, color: Color) {
        switch motif {
        case .sunbeams: drawSunbeams(in: &context, size: size, color: color)
        case .tide: drawTide(in: &context, size: size, color: color)
        case .botanical: drawBotanical(in: &context, size: size, color: color)
        case .ripples: drawRipples(in: &context, size: size, color: color)
        case .dunes: drawDunes(in: &context, size: size, color: color)
        case .petals: drawPetals(in: &context, size: size, color: color)
        case .linen: drawLinen(in: &context, size: size, color: color)
        case .constellation: drawConstellation(in: &context, size: size, color: color)
        case .paper: drawPaper(in: &context, size: size, color: color)
        case .aurora: drawAurora(in: &context, size: size, color: color)
        case .doodles: drawDoodles(in: &context, size: size, color: color)
        case .arches: drawArches(in: &context, size: size, color: color)
        }
    }

    // MARK: Atmosphere Motifs

    private static let sunbeamStep: CGFloat = 220

    /// Each arc starts where it is: `addArc` alone would draw a straight line to it from the one before.
    static func sunbeamArcs(size: CGSize) -> (solid: Path, dashed: Path) {
        var solid = Path(), dashed = Path()
        for y in stride(from: CGFloat(0), to: size.height + sunbeamStep, by: sunbeamStep) {
            for x in stride(from: CGFloat(0), to: size.width + sunbeamStep, by: sunbeamStep) {
                for radius in [CGFloat(100), 140] {
                    solid.move(to: CGPoint(x: x, y: y - radius))
                    solid.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
                }
                dashed.move(to: CGPoint(x: x + 30 - 160, y: y + 20))
                dashed.addArc(center: CGPoint(x: x + 30, y: y + 20), radius: 160, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            }
        }
        return (solid, dashed)
    }

    private static func drawSunbeams(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step = sunbeamStep
        let (solid, dashed) = sunbeamArcs(size: size)
        var dots = Path()
        for y in stride(from: CGFloat(0), to: size.height + step, by: step) {
            for x in stride(from: CGFloat(0), to: size.width + step, by: step) {
                addDot(&dots, at: CGPoint(x: x + 44, y: y + 54), r: 1.8)
                addDot(&dots, at: CGPoint(x: x + 168, y: y + 112), r: 1.4)
                addDot(&dots, at: CGPoint(x: x + 120, y: y + 180), r: 1.6)
            }
        }
        context.stroke(solid, with: .color(color), lineWidth: 1.1)
        context.stroke(dashed, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: 0.9, dash: [3, 7]))
        context.fill(dots, with: .color(color))
    }

    private static func drawTide(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let tileW: CGFloat = 240, tileH: CGFloat = 140
        var primary = Path(), dashed = Path(), loops = Path()
        for row in stride(from: CGFloat(0), to: size.height + tileH, by: tileH) {
            for col in stride(from: CGFloat(0), to: size.width + tileW, by: tileW) {
                primary.move(to: CGPoint(x: col, y: row + 28))
                primary.addCurve(
                    to: CGPoint(x: col + 148, y: row + 24),
                    control1: CGPoint(x: col + 52, y: row + 8), control2: CGPoint(x: col + 92, y: row + 48))
                primary.addCurve(
                    to: CGPoint(x: col + tileW, y: row + 28),
                    control1: CGPoint(x: col + 188, y: row + 8), control2: CGPoint(x: col + 214, y: row + 32))

                primary.move(to: CGPoint(x: col, y: row + 68))
                primary.addCurve(
                    to: CGPoint(x: col + 158, y: row + 66),
                    control1: CGPoint(x: col + 44, y: row + 52), control2: CGPoint(x: col + 104, y: row + 88))
                primary.addCurve(
                    to: CGPoint(x: col + tileW, y: row + 68),
                    control1: CGPoint(x: col + 198, y: row + 50), control2: CGPoint(x: col + 220, y: row + 74))

                dashed.move(to: CGPoint(x: col, y: row + 108))
                dashed.addCurve(
                    to: CGPoint(x: col + 174, y: row + 102),
                    control1: CGPoint(x: col + 64, y: row + 90), control2: CGPoint(x: col + 112, y: row + 128))
                dashed.addCurve(
                    to: CGPoint(x: col + tileW, y: row + 108),
                    control1: CGPoint(x: col + 204, y: row + 90), control2: CGPoint(x: col + 224, y: row + 114))

                loops.addEllipse(in: CGRect(x: col + 102, y: row + 43, width: 36, height: 6))
            }
        }
        context.stroke(primary, with: .color(color), lineWidth: 1.2)
        context.stroke(dashed, with: .color(color.opacity(0.65)), style: StrokeStyle(lineWidth: 1.0, dash: [6, 5]))
        context.stroke(loops, with: .color(color.opacity(0.45)), lineWidth: 0.9)
    }

    private static func drawAurora(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let tileW: CGFloat = 260, tileH: CGFloat = 200
        var strong = Path(), soft = Path()
        for row in stride(from: CGFloat(0), to: size.height + tileH, by: tileH) {
            for col in stride(from: -tileW, to: size.width + tileW, by: tileW) {
                for (dy, target) in [(CGFloat(40), true), (56, false), (144, true), (160, false)] {
                    var p = Path()
                    p.move(to: CGPoint(x: col, y: row + dy))
                    p.addCurve(
                        to: CGPoint(x: col + 206, y: row + dy - 6),
                        control1: CGPoint(x: col + 68, y: row + dy - 32), control2: CGPoint(x: col + 128, y: row + dy + 48))
                    p.addCurve(
                        to: CGPoint(x: col + tileW, y: row + dy),
                        control1: CGPoint(x: col + 234, y: row + dy - 22), control2: CGPoint(x: col + 248, y: row + dy + 8))
                    if target { strong.addPath(p) } else { soft.addPath(p) }
                }
            }
        }
        context.stroke(strong, with: .color(color), lineWidth: 1.4)
        context.stroke(soft, with: .color(color.opacity(0.55)), lineWidth: 0.9)
    }

    private static func drawArches(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let tileW: CGFloat = 200, tileH: CGFloat = 160
        var strong = Path(), soft = Path(), dots = Path()
        for row in stride(from: CGFloat(0), to: size.height + tileH, by: tileH) {
            for col in stride(from: CGFloat(0), to: size.width + tileW, by: tileW) {
                addArch(&strong, x: col + 16, baseY: row + 110, width: 72, leg: 34)
                addArch(&soft, x: col + 28, baseY: row + 110, width: 48, leg: 34)
                addArch(&strong, x: col + 118, baseY: row + 160, width: 64, leg: 28)
                addDot(&dots, at: CGPoint(x: col + 52, y: row + 76), r: 2.3)
                addDot(&dots, at: CGPoint(x: col + 150, y: row + 130), r: 1.9)
            }
        }
        context.stroke(strong, with: .color(color), lineWidth: 1.2)
        context.stroke(soft, with: .color(color.opacity(0.55)), lineWidth: 0.9)
        context.fill(dots, with: .color(color.opacity(0.75)))
    }

    // MARK: Textured Motifs

    private static func drawBotanical(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 180
        var strokes = Path(), dots = Path()
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            for col in stride(from: CGFloat(0), to: size.width + step, by: step) {
                // Stem + pair of teardrop leaves
                strokes.move(to: CGPoint(x: col + 42, y: row + 150))
                strokes.addQuadCurve(to: CGPoint(x: col + 68, y: row + 78), control: CGPoint(x: col + 46, y: row + 110))
                strokes.move(to: CGPoint(x: col + 51, y: row + 124))
                strokes.addQuadCurve(to: CGPoint(x: col + 32, y: row + 102), control: CGPoint(x: col + 34, y: row + 116))
                strokes.addQuadCurve(to: CGPoint(x: col + 51, y: row + 124), control: CGPoint(x: col + 48, y: row + 104))
                strokes.move(to: CGPoint(x: col + 58, y: row + 102))
                strokes.addQuadCurve(to: CGPoint(x: col + 80, y: row + 84), control: CGPoint(x: col + 76, y: row + 98))
                strokes.addQuadCurve(to: CGPoint(x: col + 58, y: row + 102), control: CGPoint(x: col + 64, y: row + 86))
                // Small secondary sprig
                strokes.move(to: CGPoint(x: col + 132, y: row + 52))
                strokes.addQuadCurve(to: CGPoint(x: col + 146, y: row + 12), control: CGPoint(x: col + 128, y: row + 26))
                strokes.move(to: CGPoint(x: col + 132, y: row + 34))
                strokes.addQuadCurve(to: CGPoint(x: col + 118, y: row + 16), control: CGPoint(x: col + 118, y: row + 28))
                strokes.addQuadCurve(to: CGPoint(x: col + 132, y: row + 34), control: CGPoint(x: col + 130, y: row + 20))
                // Dew dots
                addDot(&dots, at: CGPoint(x: col + 128, y: row + 128), r: 2.0)
                addDot(&dots, at: CGPoint(x: col + 28, y: row + 42), r: 1.6)
            }
        }
        context.stroke(strokes, with: .color(color), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
        context.fill(dots, with: .color(color.opacity(0.8)))
    }

    private static func drawRipples(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 220
        var inner = Path(), outer = Path(), dots = Path()
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            for col in stride(from: CGFloat(0), to: size.width + step, by: step) {
                let c1 = CGPoint(x: col + 58, y: row + 62)
                for r in [CGFloat(14), 28] { addCircle(&inner, at: c1, r: r) }
                addCircle(&outer, at: c1, r: 44)
                addDot(&dots, at: c1, r: 2.8)

                let c2 = CGPoint(x: col + 168, y: row + 162)
                for r in [CGFloat(11), 24] { addCircle(&inner, at: c2, r: r) }
                addCircle(&outer, at: c2, r: 39)
                addDot(&dots, at: c2, r: 2.2)
            }
        }
        context.stroke(inner, with: .color(color), lineWidth: 1.15)
        context.stroke(outer, with: .color(color.opacity(0.5)), lineWidth: 0.85)
        context.fill(dots, with: .color(color.opacity(0.85)))
    }

    private static func drawDunes(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let tileW: CGFloat = 260, tileH: CGFloat = 150
        var ridge = Path(), echo = Path()
        for row in stride(from: CGFloat(0), to: size.height + tileH, by: tileH) {
            for col in stride(from: CGFloat(0), to: size.width + tileW, by: tileW) {
                let layers: [(CGFloat, CGFloat, CGFloat, Bool)] = [
                    (44, 28, -34, false), (54, 38, -32, true), (110, 92, -28, false), (120, 102, -26, true),
                ]
                for (y0, midY, amp, isEcho) in layers {
                    var p = Path()
                    p.move(to: CGPoint(x: col, y: row + y0))
                    p.addCurve(
                        to: CGPoint(x: col + 200, y: row + midY),
                        control1: CGPoint(x: col + 70, y: row + y0 + amp),
                        control2: CGPoint(x: col + 130, y: row + y0 + 18))
                    p.addCurve(
                        to: CGPoint(x: col + tileW, y: row + y0),
                        control1: CGPoint(x: col + 230, y: row + midY - 14),
                        control2: CGPoint(x: col + 248, y: row + y0 - 18))
                    if isEcho { echo.addPath(p) } else { ridge.addPath(p) }
                }
            }
        }
        context.stroke(ridge, with: .color(color), lineWidth: 1.2)
        context.stroke(echo, with: .color(color.opacity(0.5)), lineWidth: 0.9)
    }

    private static func drawLinen(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let tile: CGFloat = 64
        var warp = Path(), weft = Path()
        let hSegments: [(CGFloat, CGFloat, CGFloat)] = [
            (5, 0, 22), (5, 26, 64), (13, 0, 44), (13, 50, 64),
            (21, 0, 14), (21, 18, 56), (29, 0, 36), (29, 42, 64),
            (37, 0, 28), (37, 34, 64), (45, 0, 50), (45, 54, 64),
            (53, 0, 18), (53, 24, 64), (61, 0, 40), (61, 46, 64),
        ]
        let vSegments: [(CGFloat, CGFloat, CGFloat)] = [
            (7, 0, 30), (7, 36, 64), (19, 0, 18), (19, 24, 58),
            (31, 0, 44), (31, 48, 64), (43, 0, 26), (43, 32, 64),
            (55, 0, 40), (55, 46, 64),
        ]
        for row in stride(from: CGFloat(0), to: size.height + tile, by: tile) {
            for col in stride(from: CGFloat(0), to: size.width + tile, by: tile) {
                for (y, x0, x1) in hSegments {
                    warp.move(to: CGPoint(x: col + x0, y: row + y))
                    warp.addLine(to: CGPoint(x: col + x1, y: row + y))
                }
                for (x, y0, y1) in vSegments {
                    weft.move(to: CGPoint(x: col + x, y: row + y0))
                    weft.addLine(to: CGPoint(x: col + x, y: row + y1))
                }
            }
        }
        context.stroke(warp, with: .color(color.opacity(0.75)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
        context.stroke(weft, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
    }

    private static func drawPaper(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 96
        var specks = Path(), fibers = Path()
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            for col in stride(from: CGFloat(0), to: size.width + step, by: step) {
                for (dx, dy, r) in [(14, 20, 0.9), (58, 12, 0.8), (82, 38, 0.95), (34, 54, 1.0), (70, 76, 0.85), (20, 84, 0.9)] as [(CGFloat, CGFloat, CGFloat)] {
                    addDot(&specks, at: CGPoint(x: col + dx, y: row + dy), r: r)
                }
                fibers.move(to: CGPoint(x: col + 40, y: row + 24)); fibers.addLine(to: CGPoint(x: col + 46, y: row + 28))
                fibers.move(to: CGPoint(x: col + 76, y: row + 58)); fibers.addLine(to: CGPoint(x: col + 81, y: row + 54))
                fibers.move(to: CGPoint(x: col + 12, y: row + 52)); fibers.addLine(to: CGPoint(x: col + 17, y: row + 55))
                fibers.move(to: CGPoint(x: col + 56, y: row + 86)); fibers.addLine(to: CGPoint(x: col + 61, y: row + 88))
            }
        }
        context.fill(specks, with: .color(color))
        context.stroke(fibers, with: .color(color.opacity(0.75)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
    }

    // MARK: Illustrated Motifs

    private static func drawPetals(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 180
        var petals = Path(), sparkles = Path(), dots = Path()
        var rowIndex = 0
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            let xOffset = rowIndex.isMultiple(of: 2) ? CGFloat(0) : step / 2
            rowIndex += 1
            for col in stride(from: -step, to: size.width + step, by: step) {
                let x = col + xOffset
                addPetal(&petals, at: CGPoint(x: x + 48, y: row + 40), angle: -25)
                addPetal(&petals, at: CGPoint(x: x + 138, y: row + 82), angle: 35)
                addPetal(&petals, at: CGPoint(x: x + 82, y: row + 136), angle: -15)
                addSparkle(&sparkles, at: CGPoint(x: x + 120, y: row + 34), radius: 7)
                addSparkle(&sparkles, at: CGPoint(x: x + 26, y: row + 122), radius: 5)
                addDot(&dots, at: CGPoint(x: x + 148, y: row + 146), r: 2)
                addDot(&dots, at: CGPoint(x: x + 76, y: row + 68), r: 1.5)
            }
        }
        context.fill(petals, with: .color(color.opacity(0.6)))
        context.stroke(petals, with: .color(color), lineWidth: 0.85)
        context.fill(sparkles, with: .color(color))
        context.fill(dots, with: .color(color.opacity(0.8)))
    }

    private static func drawConstellation(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 200
        var lines = Path(), stars = Path(), sparkles = Path()
        var rowIndex = 0
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            let xOffset = rowIndex.isMultiple(of: 2) ? CGFloat(0) : step / 2
            rowIndex += 1
            for col in stride(from: -step, to: size.width + step, by: step) {
                let x = col + xOffset
                lines.move(to: CGPoint(x: x + 36, y: row + 48))
                lines.addLine(to: CGPoint(x: x + 78, y: row + 34))
                lines.addLine(to: CGPoint(x: x + 112, y: row + 64))
                lines.addLine(to: CGPoint(x: x + 96, y: row + 106))
                lines.move(to: CGPoint(x: x + 140, y: row + 132))
                lines.addLine(to: CGPoint(x: x + 172, y: row + 154))
                lines.addLine(to: CGPoint(x: x + 154, y: row + 184))

                addSparkle(&sparkles, at: CGPoint(x: x + 78, y: row + 34), radius: 7)
                addSparkle(&sparkles, at: CGPoint(x: x + 148, y: row + 62), radius: 5.5)
                addSparkle(&sparkles, at: CGPoint(x: x + 42, y: row + 160), radius: 5.5)

                for (dx, dy, r) in [(36, 48, 2.1), (112, 64, 1.7), (96, 106, 1.9), (140, 132, 1.8), (172, 154, 1.4), (154, 184, 2.0), (22, 104, 1.2), (176, 24, 1.3)] as [(CGFloat, CGFloat, CGFloat)] {
                    addDot(&stars, at: CGPoint(x: x + dx, y: row + dy), r: r)
                }
            }
        }
        context.stroke(lines, with: .color(color.opacity(0.6)), style: StrokeStyle(lineWidth: 0.85, dash: [2, 4]))
        context.fill(sparkles, with: .color(color))
        context.fill(stars, with: .color(color.opacity(0.9)))
    }

    /// Clean-room Halo-original minimal icons: chat bubble, Halo ripple mark, crescent moon, paper plane, sparkle, cup, star.
    private static func drawDoodles(in context: inout GraphicsContext, size: CGSize, color: Color) {
        let step: CGFloat = 192
        var lines = Path(), softLines = Path(), dots = Path()
        for row in stride(from: CGFloat(0), to: size.height + step, by: step) {
            for col in stride(from: CGFloat(0), to: size.width + step, by: step) {
                // Chat bubble
                let bubbleRect = CGRect(x: col + 14, y: row + 28, width: 34, height: 22)
                lines.addRoundedRect(in: bubbleRect, cornerSize: CGSize(width: 6, height: 6))
                softLines.move(to: CGPoint(x: col + 22, y: row + 37)); softLines.addLine(to: CGPoint(x: col + 40, y: row + 37))
                softLines.move(to: CGPoint(x: col + 22, y: row + 43)); softLines.addLine(to: CGPoint(x: col + 34, y: row + 43))
                // Halo ripple mark
                let ripple = CGPoint(x: col + 122, y: row + 40)
                addCircle(&lines, at: ripple, r: 5)
                addCircle(&softLines, at: ripple, r: 11)
                addCircle(&softLines, at: ripple, r: 17)
                // Crescent moon
                lines.addArc(center: CGPoint(x: col + 158, y: row + 90), radius: 11, startAngle: .degrees(-60), endAngle: .degrees(210), clockwise: false)
                // Paper plane
                lines.move(to: CGPoint(x: col + 68, y: row + 98))
                lines.addLine(to: CGPoint(x: col + 94, y: row + 86))
                lines.addLine(to: CGPoint(x: col + 82, y: row + 114))
                lines.addLine(to: CGPoint(x: col + 77, y: row + 103))
                lines.closeSubpath()
                softLines.move(to: CGPoint(x: col + 77, y: row + 103)); softLines.addLine(to: CGPoint(x: col + 94, y: row + 86))
                // Sparkle
                addSparkle(&lines, at: CGPoint(x: col + 30, y: row + 132), radius: 10)
                // Coffee cup
                lines.addRoundedRect(in: CGRect(x: col + 108, y: row + 136, width: 20, height: 17), cornerSize: CGSize(width: 4, height: 4))
                lines.addArc(center: CGPoint(x: col + 128, y: row + 144), radius: 4, startAngle: .degrees(-85), endAngle: .degrees(85), clockwise: false)
                // Small 5-point star
                addStar(&lines, at: CGPoint(x: col + 164, y: row + 160), outer: 10, inner: 4.5)
                // Spacer dots
                addDot(&dots, at: CGPoint(x: col + 78, y: row + 46), r: 1.8)
                addDot(&dots, at: CGPoint(x: col + 74, y: row + 162), r: 1.6)
                addDot(&dots, at: CGPoint(x: col + 164, y: row + 34), r: 1.8)
            }
        }
        let stroke = StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
        context.stroke(lines, with: .color(color), style: stroke)
        context.stroke(softLines, with: .color(color.opacity(0.6)), style: stroke)
        context.fill(dots, with: .color(color.opacity(0.75)))
    }

    // MARK: Geometry Helpers

    private static func addDot(_ path: inout Path, at center: CGPoint, r: CGFloat) {
        path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }

    private static func addCircle(_ path: inout Path, at center: CGPoint, r: CGFloat) {
        path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }

    private static func addArch(_ path: inout Path, x: CGFloat, baseY: CGFloat, width: CGFloat, leg: CGFloat) {
        let r = width / 2
        let topY = baseY - leg
        path.move(to: CGPoint(x: x, y: baseY))
        path.addLine(to: CGPoint(x: x, y: topY))
        path.addArc(center: CGPoint(x: x + r, y: topY), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: x + width, y: baseY))
    }

    private static func addPetal(_ path: inout Path, at center: CGPoint, angle: Double) {
        var petal = Path()
        petal.move(to: CGPoint(x: 0, y: -9))
        petal.addCurve(to: CGPoint(x: 0, y: 9), control1: CGPoint(x: 8, y: -5), control2: CGPoint(x: 7, y: 5))
        petal.addCurve(to: CGPoint(x: 0, y: -9), control1: CGPoint(x: -7, y: 5), control2: CGPoint(x: -8, y: -5))
        let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: CGFloat(angle * .pi / 180))
        path.addPath(petal.applying(transform))
    }

    private static func addSparkle(_ path: inout Path, at center: CGPoint, radius: CGFloat) {
        let inner = radius * 0.28
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addLine(to: CGPoint(x: center.x + inner, y: center.y - inner))
        path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x + inner, y: center.y + inner))
        path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        path.addLine(to: CGPoint(x: center.x - inner, y: center.y + inner))
        path.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x - inner, y: center.y - inner))
        path.closeSubpath()
    }

    private static func addStar(_ path: inout Path, at center: CGPoint, outer: CGFloat, inner: CGFloat) {
        for i in 0..<10 {
            let angle = (Double(i) * 36.0 - 90.0) * .pi / 180.0
            let r = i.isMultiple(of: 2) ? outer : inner
            let pt = CGPoint(x: center.x + CGFloat(cos(angle)) * r, y: center.y + CGFloat(sin(angle)) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
    }
}
