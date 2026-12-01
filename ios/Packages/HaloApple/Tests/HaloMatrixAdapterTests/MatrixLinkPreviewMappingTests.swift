import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("Link preview mapping (M20-17)")
struct MatrixLinkPreviewMappingTests {
    private let page = URL(string: "https://example.org/post")!

    @Test("the homeserver's OpenGraph answer becomes a card; its picture is the media reference every other picture uses")
    func mapsAnswer() throws {
        let json = """
        {"og:title":"A title","og:description":"About it","og:site_name":"Example","og:image":"mxc://hs.example/abc123","og:image:width":600,"og:image:height":400}
        """
        let preview = try #require(MatrixLinkPreviewPort.map(json: json, for: page))
        #expect(preview.title == "A title" && preview.summary == "About it" && preview.siteName == "Example")
        let image = try #require(preview.image)
        let source = try MediaSource.fromJson(json: image.token)
        #expect(source.url() == "mxc://hs.example/abc123")
        #expect(preview.imageWidth == 600 && preview.imageHeight == 400)
    }

    @Test("a picture that isn't the homeserver's own mxc copy is dropped; an empty answer is no card")
    func ignoresForeignPictures() {
        let foreign = MatrixLinkPreviewPort.map(json: "{\"og:title\":\"T\",\"og:image\":\"https://tracker.example/p.png\"}", for: page)
        #expect(foreign?.title == "T" && foreign?.image == nil)
        #expect(MatrixLinkPreviewPort.map(json: "{}", for: page) == nil)
    }
}
