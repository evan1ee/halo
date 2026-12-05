import Foundation
import Testing
@testable import HaloDesignSystem

@Suite("FeatureIconBadge")
struct FeatureIconBadgeTests {
    private func luminance(_ c: FeatureIconTone.RGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func contrast(_ a: FeatureIconTone.RGB, _ b: FeatureIconTone.RGB) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    @Test("every feature icon tone meets WCAG AA (>= 4.5:1) in Light and Dark, and >= 7.0:1 under Increase Contrast")
    func toneContrast() {
        for tone in FeatureIconTone.allCases {
            for dark in [false, true] {
                let bg = tone.background(dark: dark)
                let standard = contrast(tone.foreground(dark: dark, highContrast: false), bg)
                #expect(standard >= 4.5, "\(tone.rawValue) dark=\(dark) standard contrast is \(standard):1")

                let increased = contrast(tone.foreground(dark: dark, highContrast: true), bg)
                #expect(increased >= 7.0, "\(tone.rawValue) dark=\(dark) high-contrast is \(increased):1")
            }
        }
    }

    #if canImport(SwiftUI)
    @Test("squircle corner radius and symbol sizing stay proportional across standard badge sizes")
    func geometry() {
        #expect(FeatureIconBadge.cornerRadius(for: 52) == 14)
        #expect(FeatureIconBadge.cornerRadius(for: 36) == 10)
        #expect(FeatureIconBadge.cornerRadius(for: 28) == 8)

        #expect(FeatureIconBadge.symbolPointSize(for: 52) == 22)
        #expect(FeatureIconBadge.symbolPointSize(for: 36) == 15)
        #expect(FeatureIconBadge.symbolPointSize(for: 28) == 12)

        #expect(FeatureIconBadge.glyphBoxSize(for: 52) == 26)
        #expect(FeatureIconBadge.glyphBoxSize(for: 36) == 18)
        #expect(FeatureIconBadge.glyphBoxSize(for: 28) == 14)
    }
    #endif
}
