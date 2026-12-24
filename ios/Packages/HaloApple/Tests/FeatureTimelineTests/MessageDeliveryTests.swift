import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif
@testable import FeatureTimeline

/// One state model for every kind of own message (TIMELINE FR-6): sending → sent (check) → read (readers' avatars).
@MainActor
@Suite("Message delivery state")
struct MessageDeliveryTests {
    private func model() throws -> TimelineViewModel {
        TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org")),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    }

    private func own(_ kind: TimelineEventKind, _ state: SendState, readers: Int = 0, confirmed: Bool = false) throws -> TimelineItem {
        let users = try (0..<readers).map { try UserID("@u\($0):x.org") }
        return TimelineItem(id: TimelineItemID("o"), content: .event(TimelineEvent(
            eventID: confirmed ? try EventID("$e") : nil, sender: try UserID("@me:x.org"), senderName: "Me", timestamp: Date(timeIntervalSince1970: 0),
            isOwn: true, kind: kind, sendState: state, localID: confirmed ? nil : "txn", readBy: users)))
    }

    private var kinds: [(String, TimelineEventKind)] {
        let source = MediaRef(token: "t")
        return [
            ("text", .text("hi", isEdited: false)),
            ("image", .media(MediaAttachment(kind: .image, body: "a.png", source: source, width: 4, height: 3))),
            ("video", .media(MediaAttachment(kind: .video, body: "a.mp4", source: source))),
            ("file", .media(MediaAttachment(kind: .file, body: "a.pdf", source: source))),
            ("audio", .media(MediaAttachment(kind: .audio, body: "a.m4a", source: source))),
            ("sticker", .sticker(body: "s", source: source)),
            ("location", .location(body: "here", geoURI: "geo:1,2")),
        ]
    }

    @Test("Sent shows once, under the last message of a group; anything else keeps its mark in the middle")
    func oneTickPerGroup() throws {
        let model = try model()
        var sent = model.row(try own(.text("hi", isEdited: false), .sent, confirmed: true))
        sent.endsRun = false
        #expect(sent.shownDelivery == nil)
        sent.endsRun = true
        #expect(sent.shownDelivery == .sent)
        for state in [SendState.sending, .failed(recoverable: false)] {
            var row = model.row(try own(.text("hi", isEdited: false), state))
            row.endsRun = false
            #expect(row.shownDelivery == row.delivery && row.shownDelivery != nil)
        }
    }

    @Test("sending, sent and read look the same for text, photos, videos, files, audio, stickers and locations")
    func sameForEveryKind() throws {
        let model = try model()
        for (name, kind) in kinds {
            #expect(model.row(try own(kind, .sending)).delivery == .sending, "\(name) sending")
            #expect(model.row(try own(kind, .sending)).status == "Sending…", "\(name) sending text")
            #expect(model.row(try own(kind, .sent, confirmed: true)).delivery == .sent, "\(name) sent")
            #expect(model.row(try own(kind, .sent, confirmed: true)).status == nil, "\(name) sent has no status text")
            let read = model.row(try own(kind, .sent, readers: 2, confirmed: true))
            #expect(read.delivery == .read && read.readers.count == 2, "\(name) read")
            #expect(model.row(try own(kind, .failed(recoverable: false))).delivery == .failed(recoverable: false), "\(name) failed")
        }
    }

    @Test("a failed message of any kind can be retried or deleted (its local ID is kept)")
    func failedKeepsLocalID() throws {
        let model = try model()
        for (name, kind) in kinds {
            #expect(model.row(try own(kind, .failed(recoverable: false))).failedLocalID == "txn", "\(name)")
        }
        #expect(model.row(try own(kinds[0].1, .sending)).failedLocalID == nil)
    }

    @Test("receipts don't show before the server confirms, and other people's messages carry no state")
    func noReceiptsBeforeConfirmation() throws {
        let model = try model()
        let sending = model.row(try own(kinds[1].1, .sending, readers: 2))
        #expect(sending.delivery == .sending && sending.seenBy == 0 && sending.readers.isEmpty)
        let theirs = TimelineItem(id: TimelineItemID("t"), content: .event(TimelineEvent(
            eventID: nil, sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0),
            isOwn: false, kind: .media(MediaAttachment(kind: .image, body: "a.png", source: MediaRef(token: "t"))), sendState: .sent)))
        #expect(model.row(theirs).delivery == nil)
    }

    @Test("the mapping is exhaustive over the send states")
    func deliveryMapping() {
        #expect(TimelineRow.Delivery(sendState: .sending, readCount: 3) == .sending)
        #expect(TimelineRow.Delivery(sendState: .sent, readCount: 0) == .sent)
        #expect(TimelineRow.Delivery(sendState: .sent, readCount: 1) == .read)
        #expect(TimelineRow.Delivery(sendState: .failed(recoverable: true), readCount: 0) == .failed(recoverable: true))
    }

    @Test("sending shows a dotted circle matching the sent check-circle size while staying visually distinct")
    func sendingCircleMatchesSentSize() throws {
        #expect(DeliveryIndicator.symbolName(for: .sending) == "circle.dotted")
        #expect(DeliveryIndicator.symbolName(for: .sent) == "checkmark.circle")
        #expect(DeliveryIndicator.symbolName(for: .failed(recoverable: false)) == "exclamationmark.circle.fill")
        #expect(DeliveryIndicator.symbolName(for: .read) == nil)

        #if canImport(UIKit)
        let vm = try model()
        let sendingRow = vm.row(try own(.text("hi", isEdited: false), .sending))
        let sentRow = vm.row(try own(.text("hi", isEdited: false), .sent, confirmed: true))

        func render(_ delivery: TimelineRow.Delivery, row: TimelineRow) throws -> CGImage {
            let renderer = ImageRenderer(content: DeliveryIndicator(delivery: delivery, row: row, model: vm, showReaders: {}))
            renderer.scale = 2
            return try #require(renderer.cgImage)
        }

        let sendingImage = try render(.sending, row: sendingRow)
        let sentImage = try render(.sent, row: sentRow)
        #expect(sendingImage.width == sentImage.width)
        #expect(sendingImage.height == sentImage.height)

        let sendingPNG = try #require(UIImage(cgImage: sendingImage).pngData())
        let sentPNG = try #require(UIImage(cgImage: sentImage).pngData())
        #expect(sendingPNG != sentPNG)
        #endif
    }
}
