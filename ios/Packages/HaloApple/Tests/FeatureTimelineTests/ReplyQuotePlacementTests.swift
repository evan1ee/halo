import Foundation
import HaloDomain
import Testing
@testable import FeatureTimeline

@Suite("Reply quote placement (TIMELINE FR-8)")
struct ReplyQuotePlacementTests {
    private let quote = TimelineRow.Reply(eventID: nil, sender: "evan", snippet: "Remind me to set up the camera")

    private func placesInBubble(_ row: TimelineRow, showingOriginal: Bool = false, klipy: Bool = true) -> Bool {
        row.quotesReplyInTextBubble(showingOriginal: showingOriginal, showsKlipyMedia: klipy)
    }

    @Test("a text reply, other's or own, quotes inside its bubble")
    func textReplyQuotesInsideBubble() {
        #expect(placesInBubble(TimelineRow(id: "1", style: .message, sender: "a", text: "test", reply: quote)))
        #expect(placesInBubble(TimelineRow(id: "2", style: .ownMessage, sender: nil, text: "test", isOwn: true, reply: quote)))
    }

    @Test("a message that isn't a reply has no quote")
    func noReplyNoQuote() {
        #expect(!placesInBubble(TimelineRow(id: "1", style: .message, sender: "a", text: "test")))
    }

    @Test("a reply without a text bubble of its own quotes above its content")
    func repliesWithoutTextBubbleQuoteAbove() {
        let image = TimelineRow.Image(ref: MediaRef(token: "m1"), aspectRatio: 1)
        #expect(!placesInBubble(TimelineRow(id: "1", style: .message, sender: "a", text: "a caption", image: image, reply: quote)))
        #expect(!placesInBubble(TimelineRow(id: "2", style: .message, sender: "a", text: "🙂", reply: quote)))
        #expect(!placesInBubble(TimelineRow(id: "3", style: .message, sender: "a", text: "Sticker", image: image, reply: quote, isSticker: true)))
    }

    @Test("a KLIPY link reply quotes above the GIF, but inside the bubble when the GIF is shown as a link")
    func klipyReplyFollowsTheDisplayChoice() {
        let row = TimelineRow(id: "1", style: .message, sender: "a", text: "https://static.klipy.com/ii/abc/md.gif", reply: quote)
        #expect(!placesInBubble(row, klipy: true))
        #expect(placesInBubble(row, klipy: false))
    }
}
