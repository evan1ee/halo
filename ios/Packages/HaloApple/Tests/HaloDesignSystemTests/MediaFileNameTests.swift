import Testing
@testable import HaloDesignSystem

@Suite("Media file names")
struct MediaFileNameTests {
    @Test("a name without a known extension gets the one of its type; a good or unknowable name stays", arguments: [
        ("clip.mp4", "video/mp4", "clip.mp4"),
        ("Our trip", "video/mp4", "Our trip.mp4"),
        ("Our trip vol. 2", "video/quicktime", "Our trip vol. 2.mov"),
        ("notes", "application/pdf; charset=binary", "notes.pdf"),
        ("notes", nil, "notes"),
    ] as [(String, String?, String)])
    func openable(name: String, mimeType: String?, expected: String) {
        #expect(MediaFileName.openable(name, mimeType: mimeType) == expected)
    }
}
