import Foundation
import HaloDesignSystem
import Testing

@Suite("SaveToPhotosAction (audit F-07)")
struct SaveToPhotosActionTests {
    @Test("Without a photo library every save fails, and each outcome has its own toast")
    func outcomesAndMessages() async {
        let url = URL(fileURLWithPath: "/tmp/photo.jpg")
        #expect(await SaveToPhotosAction.unavailable(url, kind: .photo) == .failed)

        let saved = SaveToPhotosAction.message(for: .saved, kind: .photo)
        let denied = SaveToPhotosAction.message(for: .notAllowed, kind: .video)
        let photoFailed = SaveToPhotosAction.message(for: .failed, kind: .photo)
        let videoFailed = SaveToPhotosAction.message(for: .failed, kind: .video)
        #expect(Set([saved, denied, photoFailed, videoFailed]).count == 4)
        #expect(saved == SaveToPhotosAction.message(for: .saved, kind: .video))
    }

    @Test("The action passes the file and kind through to the library it was given")
    func passesThrough() async {
        let action = SaveToPhotosAction { url, kind in
            url.lastPathComponent == "clip.mov" && kind == .video ? .saved : .failed
        }
        #expect(await action(URL(fileURLWithPath: "/tmp/clip.mov"), kind: .video) == .saved)
        #expect(await action(URL(fileURLWithPath: "/tmp/clip.mov"), kind: .photo) == .failed)
    }
}
