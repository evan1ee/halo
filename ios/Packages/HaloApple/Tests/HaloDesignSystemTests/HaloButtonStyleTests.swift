import Foundation
import Testing
@testable import HaloDesignSystem

@Suite("HaloGlassButtonStyle")
struct HaloButtonStyleTests {
    private struct RGB {
        let r: Double
        let g: Double
        let b: Double

        func blended(over bg: RGB, alpha: Double) -> RGB {
            RGB(
                r: r * alpha + bg.r * (1 - alpha),
                g: g * alpha + bg.g * (1 - alpha),
                b: b * alpha + bg.b * (1 - alpha)
            )
        }
    }

    private func luminance(_ c: RGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    @Test("secondary button ink meets WCAG AA (>= 4.5:1) over BgPrimary, BgSecondary, and BubbleOwn in Light and Dark")
    func secondaryContrast() {
        let lightInk = RGB(r: 17 / 255, g: 19 / 255, b: 23 / 255)
        let darkInk = RGB(r: 242 / 255, g: 243 / 255, b: 245 / 255)

        let lightSurfaces: [(String, RGB)] = [
            ("BgPrimary", RGB(r: 1, g: 1, b: 1)),
            ("BgSecondary", RGB(r: 244 / 255, g: 245 / 255, b: 247 / 255)),
            ("BubbleOwn", RGB(r: 0.3569, g: 0.2941, b: 0.8588).blended(over: RGB(r: 1, g: 1, b: 1), alpha: 0.14)),
        ]
        let darkSurfaces: [(String, RGB)] = [
            ("BgPrimary", RGB(r: 14 / 255, g: 15 / 255, b: 18 / 255)),
            ("BgSecondary", RGB(r: 23 / 255, g: 25 / 255, b: 30 / 255)),
            ("BubbleOwn", RGB(r: 0.5490, g: 0.4980, b: 0.9412).blended(over: RGB(r: 14 / 255, g: 15 / 255, b: 18 / 255), alpha: 0.28)),
        ]

        for (dark, ink, surfaces) in [(false, lightInk, lightSurfaces), (true, darkInk, darkSurfaces)] {
            let fillAlpha = HaloButtonMetrics.secondaryFillOpacity(dark: dark)
            for highContrast in [false, true] {
                let fgAlpha = HaloButtonMetrics.secondaryForegroundOpacity(highContrast: highContrast)
                for (name, base) in surfaces {
                    let surface = ink.blended(over: base, alpha: fillAlpha)
                    let foreground = ink.blended(over: surface, alpha: fgAlpha)
                    let ratio = contrast(foreground, surface)
                    #expect(ratio >= 4.5, "\(name) dark=\(dark) highContrast=\(highContrast): \(ratio):1")
                }
            }
        }
    }

    @Test("regular and compact button presets meet 44pt minimum hit target height")
    func sizingAndBorders() {
        #expect(HaloButtonSize.regular.minHeight >= 44)
        #expect(HaloButtonSize.compact.minHeight >= 44)
        #expect(HaloButtonSize.small.minHeight >= 34)
        #expect(HaloButtonSize.regular.horizontalPadding > HaloButtonSize.compact.horizontalPadding)

        for dark in [false, true] {
            #expect(HaloButtonMetrics.borderOpacity(role: .primary, dark: dark, highContrast: true)
                    > HaloButtonMetrics.borderOpacity(role: .primary, dark: dark, highContrast: false))
            #expect(HaloButtonMetrics.borderOpacity(role: .secondary, dark: dark, highContrast: true)
                    > HaloButtonMetrics.borderOpacity(role: .secondary, dark: dark, highContrast: false))
            #expect(HaloButtonMetrics.borderOpacity(role: .destructive, dark: dark, highContrast: true) > 0)
        }
    }
}
