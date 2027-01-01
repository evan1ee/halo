#if canImport(UIKit)
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloTestSupport
import SwiftUI
import Testing
@testable import FeatureTimeline

/// Over a chat picture, a surface with its own outline or fill is one shape: no second one inside or around it.
@MainActor
@Suite("Surfaces over a chat picture")
struct BackdropSurfaceTests {
    /// The view over plain red, as rows of pixels at 2x.
    private struct Picture {
        let width: Int, height: Int
        private var pixels: [UInt8]

        @MainActor
        init(_ view: some View) throws {
            let renderer = ImageRenderer(content: view
                .environment(\.hasRoomBackdrop, true)
                .environment(\.roomBackdropKind, .photo)
                .environment(\.colorScheme, .light)
                .background(Color(red: 1, green: 0, blue: 0)))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            width = image.width
            height = image.height
            pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }

        func green(x: Int, y: Int) -> UInt8 { pixels[(y * width + x) * 4 + 1] }
    }

    @Test("a deleted message is filled up to its outline")
    func deletedMessage() throws {
        let row = TimelineRow(id: "d", style: .placeholder, sender: nil, text: "Message deleted", isOwn: true, placeholder: .deleted)
        let picture = try Picture(PlaceholderRowContent(row: row).frame(width: 300))
        for y in 3..<(picture.height - 3) {
            #expect(picture.green(x: picture.width - 40, y: y) > 60, "the picture shows inside the outline at \(y)")
        }
    }

    @Test("a reaction's surface ends where its chip ends, whoever reacted", arguments: [true, false])
    func reactionChip(mine: Bool) throws {
        let row = TimelineRow(
            id: "r", style: .message, sender: "Ann", text: "hi", isOwn: false, reactions: [.init(key: "👍", count: 2, reactedByMe: mine)])
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")))
        let picture = try Picture(
            MessageReactionBarView(row: row, model: model, onReactionHaptic: {}).fixedSize().padding(20))
        // The chip starts at 20 pt. Its soft shadow reaches a few points out, but only darkens the red.
        #expect(picture.green(x: 2 * 15, y: picture.height / 2) < 20, "nothing is drawn around the chip")
        #expect(picture.green(x: 2 * 23, y: picture.height / 2) > (mine ? 45 : 150), "the chip itself is filled")
    }

    @Test("an unreadable message's explanation wraps beside its button instead of being cut off")
    func unreadableWraps() throws {
        func height(_ text: String) throws -> Int {
            var row = TimelineRow(id: "u", style: .placeholder, sender: nil, text: text, isOwn: true, placeholder: .unreadable)
            row.unlockAction = .verifyDevice
            return try Picture(PlaceholderRowContent(row: row).environment(\.unlockMessages, { _ in }).frame(width: 300)).height
        }
        #expect(try height("Waiting for this message's key, which another device has to send first") > height("Locked") + 20)
    }

    @Test("the count on the jump button leaves the chevron free and the button its size")
    func jumpBadge() throws {
        let plain = try Picture(JumpToNewestLabel(count: 0).padding(20)), counted = try Picture(JumpToNewestLabel(count: 3).padding(20))
        #expect(plain.height == counted.height && plain.width == counted.width)
        #expect(plain.green(x: plain.width / 2 - 14, y: 2 * 12) == 0 && counted.green(x: plain.width / 2 - 14, y: 2 * 12) > 20, "the badge starts above the button")
        // The chevron and everything around it, from 12 pt into the button.
        #expect((2 * 32..<2 * 62).allSatisfy { plain.green(x: plain.width / 2, y: $0) == counted.green(x: plain.width / 2, y: $0) })
    }
}
#endif
