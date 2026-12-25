import Foundation
import Testing
@testable import HaloDesignSystem

@Suite("avatarInitial")
struct AvatarTests {
    @Test("first letter, upper-cased; Matrix sigils skipped; a fallback for nothing")
    func initials() {
        #expect(avatarInitial(for: "ann") == "A")
        #expect(avatarInitial(for: "@bob:x.org") == "B")
        #expect(avatarInitial(for: "#room") == "R")
        #expect(avatarInitial(for: "123") == "1")
        #expect(avatarInitial(for: "") == "?")
    }

    @Test("avatar colour index is deterministic, in range, and spreads across the palette")
    func colorIndex() {
        let count = 8
        let first = avatarColorIndex(for: "Timeline fixture", count: count)
        #expect((0..<count).contains(first))
        #expect(avatarColorIndex(for: "Timeline fixture", count: count) == first)
        let spread = Set(["Timeline fixture", "Sticker pack: cats", "Unread fixture", "Encrypted evidence", "Ann", "Bob", "Carol", "Dave"].map {
            avatarColorIndex(for: $0, count: count)
        })
        #expect(spread.count >= 3)
        #expect(avatarColorIndex(for: "Ann", count: 0) == 0)
    }

    private func luminance(_ c: AvatarTint.RGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func contrast(_ a: AvatarTint.RGB, _ b: AvatarTint.RGB) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    @Test("every avatar letter meets WCAG AA (>= 4.5:1) on its circle, light and dark (accessibility audit on the chat list)")
    func letterContrast() {
        for hue in AvatarTint.hues + [AvatarTint.neutral] {
            for dark in [false, true] {
                let ratio = contrast(AvatarTint.letter(hue, dark: dark), AvatarTint.background(hue, dark: dark))
                #expect(ratio >= 4.5, "hue \(hue) dark=\(dark): \(ratio)")
            }
        }
    }

    @Test("every deterministic sender-name ink meets WCAG AA (>= 4.5:1) on every received bubble fill, light and dark")
    func senderNameContrastAcrossAllBubbles() {
        func toAvatarRGB(_ rgb: FeatureIconTone.RGB) -> AvatarTint.RGB {
            AvatarTint.RGB(r: rgb.r, g: rgb.g, b: rgb.b)
        }
        let sampleNames = ["shirdn", "evan", "Alice", "Bob", "Carol", "Dave", "Sam", "?", "  "]
        let lightBubbles: [AvatarTint.RGB] = [
            AvatarTint.RGB(r: 0.9569, g: 0.9608, b: 0.9686),
            AvatarTint.RGB(r: 1, g: 1, b: 1),
        ] + HaloBubbleTheme.allCases.compactMap { $0.fills(dark: false).map { toAvatarRGB($0.received) } }
        let darkBubbles: [AvatarTint.RGB] = [
            AvatarTint.RGB(r: 0.0902, g: 0.0980, b: 0.1176),
        ] + HaloBubbleTheme.allCases.compactMap { $0.fills(dark: true).map { toAvatarRGB($0.received) } }

        for name in sampleNames {
            let lightInk = AvatarTint.senderNameColor(for: name, dark: false)
            for bubble in lightBubbles {
                #expect(contrast(lightInk, bubble) >= 4.5, "light \(name)")
            }
            let darkInk = AvatarTint.senderNameColor(for: name, dark: true)
            for bubble in darkBubbles {
                #expect(contrast(darkInk, bubble) >= 4.5, "dark \(name)")
            }
        }
    }

    @Test("a name with no letter is grey; the same name always gets the same hue")
    func hueChoice() {
        #expect(AvatarTint.hue(for: "  ") == AvatarTint.neutral)
        #expect(AvatarTint.hue(for: "?") == AvatarTint.neutral)
        #expect(AvatarTint.hue(for: "S10") == AvatarTint.hue(for: "S10"))
        #expect(AvatarTint.hues.contains(AvatarTint.hue(for: "S10")))
    }

    #if canImport(SwiftUI)
    @Test("circular outer frame geometry leaves a proportional ring and positive inner diameter")
    func circularFrameGeometry() {
        #expect(AvatarCircle.ringInset(for: 52) == 5)
        #expect(AvatarCircle.innerDiameter(for: 52) == 42)
        #expect(AvatarCircle.ringInset(for: 80) == 8)
        #expect(AvatarCircle.innerDiameter(for: 80) == 64)
        #expect(AvatarCircle.ringInset(for: 14) == 1.5)
        #expect(AvatarCircle.innerDiameter(for: 14) == 11)
        #expect(AvatarCircle.borderWidth(for: 52) >= 0.75)
        #expect(AvatarCircle.borderWidth(for: 80) <= 1.5)
    }

    @Test("a small letter avatar has no ring, so its letter fills more of the circle; pictures and larger avatars keep it")
    func smallLetterAvatarHasNoRing() {
        #expect(!AvatarCircle.showsRing(size: 28, hasImage: false))
        #expect(AvatarCircle.showsRing(size: 28, hasImage: true))
        #expect(AvatarCircle.showsRing(size: 48, hasImage: false))
    }
    #endif
}
