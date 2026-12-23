import Testing
@testable import HaloDesignSystem

@Suite("HaloPressStyle")
struct HaloPressStyleTests {
    @Test("A pressed tile shrinks; a row and a resting tile don't")
    func onlyPressedTilesShrink() {
        #expect(HaloPressStyle.scale(.tile, pressed: true, reduceMotion: false) < 1)
        #expect(HaloPressStyle.scale(.tile, pressed: false, reduceMotion: false) == 1)
        #expect(HaloPressStyle.scale(.row, pressed: true, reduceMotion: false) == 1)
    }

    @Test("Reduce Motion drops the shrink and keeps the dim")
    func reduceMotionDimsOnly() {
        #expect(HaloPressStyle.scale(.tile, pressed: true, reduceMotion: true) == 1)
        #expect(HaloPressStyle.opacity(pressed: true, enabled: true) < 1)
    }

    @Test("A disabled control is dimmed, as `.plain` showed it")
    func disabledIsDimmed() {
        #expect(HaloPressStyle.opacity(pressed: false, enabled: false) < 1)
        #expect(HaloPressStyle.opacity(pressed: false, enabled: true) == 1)
    }
}
