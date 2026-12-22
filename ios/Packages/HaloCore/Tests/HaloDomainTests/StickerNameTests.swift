import HaloDomain
import Testing

@Suite("Sticker names")
struct StickerNameTests {
    @Test("words stay, a file extension goes, and a generated ID is no name")
    func readable() {
        #expect(StickerName.readable("Happy cat") == "Happy cat")
        #expect(StickerName.readable("wave.PNG") == "wave")
        #expect(StickerName.readable("v1.5") == "v1.5")
        #expect(StickerName.readable("feedface") == "feedface")
        #expect(StickerName.readable("3F2504E0-4F89-41D3-9A0C-0305E82C3301") == nil)
        #expect(StickerName.readable("9e107d9d372bb6826bd81d3542a419d6.webp") == nil)
        #expect(StickerName.readable(" ") == nil)
    }
}
