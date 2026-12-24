#if canImport(UIKit)
import Foundation
import HaloDesignSystem
import Testing
import UIKit

/// WCAG contrast over the catalogue's colours, for the backdrop and message colour tests.
enum ColorMath {
    typealias RGB = FeatureIconTone.RGB

    static func token(_ name: String, dark: Bool) throws -> RGB {
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        let asset = try #require(UIColor(named: name, in: HaloColor.assetBundle, compatibleWith: traits))
        let color = asset.resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #expect(color.getRed(&r, green: &g, blue: &b, alpha: &a))
        return RGB(r: r, g: g, b: b)
    }

    static func mix(_ top: RGB, _ opacity: Double, over below: RGB) -> RGB {
        RGB(r: top.r * opacity + below.r * (1 - opacity), g: top.g * opacity + below.g * (1 - opacity),
            b: top.b * opacity + below.b * (1 - opacity))
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        func luminance(_ c: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
#endif
