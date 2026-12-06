#if canImport(SwiftUI)
import HaloDomain
import SwiftUI

/// The outline of a medal. `inset` draws the same outline shrunk toward the centre (the field inside the rim), so every layer of a
/// medal shares one silhouette at any size.
public struct HaloBadgeOutline: InsettableShape {
    public let shape: HaloBadgeShape
    var inset: CGFloat = 0

    public init(_ shape: HaloBadgeShape) { self.shape = shape }

    public func inset(by amount: CGFloat) -> HaloBadgeOutline {
        var copy = self
        copy.inset += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        switch shape {
        case .medal: return Path(ellipseIn: rect)
        case .hexagon: return Self.roundedPolygon(sides: 6, in: rect, cornerFraction: 0.16, rotation: .pi / 2)
        case .shield: return Self.shield(in: rect)
        case .rosette: return Self.rosette(in: rect, lobes: 16)
        }
    }

    /// A regular polygon with softened corners: crisp enough to read as a hexagon at 24 pt, never sharp like an icon.
    static func roundedPolygon(sides: Int, in rect: CGRect, cornerFraction: CGFloat, rotation: CGFloat) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let points = (0..<sides).map { index -> CGPoint in
            let angle = rotation + CGFloat(index) * 2 * .pi / CGFloat(sides)
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        var path = Path()
        for index in 0..<sides {
            let previous = points[(index + sides - 1) % sides], current = points[index], next = points[(index + 1) % sides]
            let start = CGPoint(x: current.x + (previous.x - current.x) * cornerFraction, y: current.y + (previous.y - current.y) * cornerFraction)
            let end = CGPoint(x: current.x + (next.x - current.x) * cornerFraction, y: current.y + (next.y - current.y) * cornerFraction)
            if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }

    /// A heater shield: flat shoulders, gently curved sides meeting in a point.
    static func shield(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
        var path = Path()
        path.move(to: CGPoint(x: x + w * 0.5, y: y))
        path.addCurve(to: CGPoint(x: x + w, y: y + h * 0.14), control1: CGPoint(x: x + w * 0.68, y: y + h * 0.07),
                      control2: CGPoint(x: x + w * 0.86, y: y + h * 0.1))
        path.addCurve(to: CGPoint(x: x + w * 0.5, y: y + h), control1: CGPoint(x: x + w, y: y + h * 0.58),
                      control2: CGPoint(x: x + w * 0.8, y: y + h * 0.84))
        path.addCurve(to: CGPoint(x: x, y: y + h * 0.14), control1: CGPoint(x: x + w * 0.2, y: y + h * 0.84),
                      control2: CGPoint(x: x, y: y + h * 0.58))
        path.addCurve(to: CGPoint(x: x + w * 0.5, y: y), control1: CGPoint(x: x + w * 0.14, y: y + h * 0.1),
                      control2: CGPoint(x: x + w * 0.32, y: y + h * 0.07))
        path.closeSubpath()
        return path
    }

    /// A scalloped rosette: a circle whose edge undulates gently, like a pleated ribbon award.
    static func rosette(in rect: CGRect, lobes: Int) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let depth = outer * 0.06
        let steps = lobes * 12
        var path = Path()
        for step in 0...steps {
            let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
            let radius = outer - depth + depth * cos(angle * CGFloat(lobes))
            let point = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

extension HaloBadgeShape {
    /// Width ÷ height of the medal: the shield is a little taller than wide.
    public var aspectRatio: CGFloat { self == .shield ? 0.86 : 1 }
}
#endif
