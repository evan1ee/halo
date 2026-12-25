#if canImport(UIKit)
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloTestSupport
import SwiftUI
import Testing
import UIKit
@testable import FeatureTimeline

@MainActor
@Suite("Proposal A media chrome, bare emoji, and card/badge sender suppression")
struct ProposalAMediaChromeTests {
    private let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeViewModel() throws -> TimelineViewModel {
        let room = try RoomID("!r:example.org")
        return TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room),
            locale: Locale(identifier: "en_US"),
            timeZone: TimeZone(identifier: "UTC") ?? .gmt
        )
    }

    private func measureHeight(_ row: TimelineRow, model: TimelineViewModel, width: CGFloat = 390) -> CGFloat {
        let host = UIHostingController(rootView: RowView(
            row: row, model: model, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil
        ))
        return host.sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
    }

    private func readers(_ count: Int) throws -> [TimelineRow.Reader] {
        try (0..<count).map { index in
            TimelineRow.Reader(id: "@r\(index):example.org", name: "Reader \(index)", avatar: nil, readAt: baseTime)
        }
    }

    @Test("Pure emoji and Halo Emoji stay bare without sender name, time, or read receipts")
    func pureEmojiAndHaloEmojiStayBare() throws {
        let vm = try makeViewModel()
        let eventID = try EventID("$emoji1")
        let effectID = try EventID("$fx1")
        let alice = try UserID("@alice:example.org")

        // Pure emoji: incoming with sender/time/receipts vs bare vs own sent/read
        var emojiBare = TimelineRow(id: "e-bare", style: .message, sender: nil, text: "🥲", eventID: eventID)
        emojiBare.time = nil
        emojiBare.endsRun = false

        var emojiFull = TimelineRow(id: "e-full", style: .message, sender: "shirdn", text: "🥲", eventID: eventID)
        emojiFull.time = "3:39 PM"
        emojiFull.endsRun = true
        emojiFull.seenBy = 5
        emojiFull.allReaders = try readers(5)

        var emojiMidRun = TimelineRow(id: "e-mid", style: .message, sender: "shirdn", text: "🥲", eventID: eventID)
        emojiMidRun.time = "3:39 PM"
        emojiMidRun.endsRun = false
        emojiMidRun.seenBy = 3
        emojiMidRun.allReaders = try readers(3)

        var emojiOwnSent = TimelineRow(id: "e-own-s", style: .ownMessage, sender: "me", text: "🎉🔥", eventID: eventID, isOwn: true)
        emojiOwnSent.time = "3:40 PM"
        emojiOwnSent.delivery = .sent

        var emojiOwnRead = TimelineRow(id: "e-own-r", style: .ownMessage, sender: "me", text: "🎉🔥", eventID: eventID, isOwn: true)
        emojiOwnRead.time = "3:40 PM"
        emojiOwnRead.delivery = .read
        emojiOwnRead.seenBy = 2
        emojiOwnRead.allReaders = try readers(2)

        let hBare = measureHeight(emojiBare, model: vm)
        let hFull = measureHeight(emojiFull, model: vm)
        let hMid = measureHeight(emojiMidRun, model: vm)
        let hOwnSent = measureHeight(emojiOwnSent, model: vm)
        let hOwnRead = measureHeight(emojiOwnRead, model: vm)
        #expect(abs(hBare - hFull) < 0.5, "pure emoji should omit sender, time, and receipts: \(hBare) vs \(hFull)")
        #expect(abs(hBare - hMid) < 0.5, "mid-run pure emoji should omit receipt overlay: \(hBare) vs \(hMid)")
        #expect(abs(hOwnSent - hOwnRead) < 0.5, "own pure emoji should omit delivery checkmarks and read receipts")

        // Compare against a normal text bubble with sender + time
        var textRow = TimelineRow(id: "txt", style: .message, sender: "shirdn", text: "你好", eventID: eventID)
        textRow.time = "3:39 PM"
        textRow.endsRun = true
        let hText = measureHeight(textRow, model: vm)
        #expect(hFull < hText, "bare pure emoji (\(hFull)) should be shorter than text bubble with sender+time (\(hText))")

        // Failed pure emoji keeps its retry chip (Honest UI invariant #3)
        var emojiFailed = emojiOwnSent
        emojiFailed.delivery = .failed(recoverable: true)
        emojiFailed.status = "Not sent"
        emojiFailed.failedLocalID = "local-1"
        let hFailed = measureHeight(emojiFailed, model: vm)
        #expect(hFailed > hOwnSent + 10, "failed pure emoji must keep retry pill: \(hFailed) vs \(hOwnSent)")

        // Halo Emoji (effect): incoming with sender/time/receipts vs bare
        let fxRoot = EffectModule.Root(effect: .fireworkBurst)
        var fxBare = TimelineRow(id: "fx-bare", style: .message, sender: nil, text: "🎆", eventID: effectID)
        fxBare.interactive = .effect(fxRoot)
        fxBare.endsRun = false

        var fxFull = TimelineRow(id: "fx-full", style: .message, sender: "evan", text: "🎆", eventID: effectID)
        fxFull.interactive = .effect(fxRoot)
        fxFull.time = "3:40 PM"
        fxFull.endsRun = true
        fxFull.seenBy = 4
        fxFull.allReaders = try readers(4)
        fxFull.senderID = alice.rawValue

        var fxFailed = TimelineRow(id: "fx-fail", style: .ownMessage, sender: "me", text: "🎆", isOwn: true, failedLocalID: "local-fx")
        fxFailed.interactive = .effect(fxRoot)
        fxFailed.delivery = .failed(recoverable: true)
        fxFailed.status = "Not sent"

        let hFxBare = measureHeight(fxBare, model: vm)
        let hFxFull = measureHeight(fxFull, model: vm)
        let hFxFailed = measureHeight(fxFailed, model: vm)
        #expect(abs(hFxBare - hFxFull) < 0.5, "Halo Emoji should omit sender, time, and receipts: \(hFxBare) vs \(hFxFull)")
        #expect(hFxFailed > hFxBare + 10, "failed Halo Emoji must keep retry pill: \(hFxFailed) vs \(hFxBare)")
    }

    @Test("Halo Card and Badge suppress sender username while keeping footer metadata")
    func cardAndBadgeSuppressSenderName() throws {
        let vm = try makeViewModel()
        let issuer = CardFixtures.alice
        let recipient = CardFixtures.bob
        let cardEventID = try EventID("$card1")
        let awardEventID = try EventID("$award1")

        let cardRootEvent = try CardFixtures.root(id: cardEventID.rawValue, at: 1_700_000_000_000)
        let cardState = try #require(CardModule.reduce(root: cardRootEvent, operations: []))

        var cardWithSender = TimelineRow(id: "c1", style: .message, sender: "evan", text: "Coffee Treat", eventID: cardEventID)
        cardWithSender.interactive = .card(cardState)
        cardWithSender.time = "3:45 PM"
        cardWithSender.endsRun = true
        cardWithSender.continuesRun = false

        var cardNoSender = cardWithSender
        cardNoSender.continuesRun = true

        let hCard1 = measureHeight(cardWithSender, model: vm)
        let hCard2 = measureHeight(cardNoSender, model: vm)
        #expect(abs(hCard1 - hCard2) < 0.5, "Halo Card should never add a sender username row: \(hCard1) vs \(hCard2)")

        // Badge notice also suppresses sender username row while keeping footer metadata
        let badgeRef = HaloBadgeNoticeRef(award: awardEventID, recipients: [recipient])
        var badgeWithSender = TimelineRow(id: "b1", style: .message, sender: "evan", text: "Awarded a badge", eventID: awardEventID)
        badgeWithSender.badgeNotice = badgeRef
        badgeWithSender.senderID = issuer.rawValue
        badgeWithSender.time = "4:00 PM"
        badgeWithSender.endsRun = true
        badgeWithSender.continuesRun = false

        var badgeNoSender = badgeWithSender
        badgeNoSender.continuesRun = true

        let hBadge1 = measureHeight(badgeWithSender, model: vm)
        let hBadge2 = measureHeight(badgeNoSender, model: vm)
        #expect(abs(hBadge1 - hBadge2) < 0.5, "Badge notice should never add a sender username row: \(hBadge1) vs \(hBadge2)")

        // Confirm footer metadata is still included (row with time is taller than row without footer)
        var badgeNoFooter = badgeNoSender
        badgeNoFooter.time = nil
        badgeNoFooter.endsRun = false
        let hBadgeNoFooter = measureHeight(badgeNoFooter, model: vm)
        #expect(hBadge2 > hBadgeNoFooter + 10, "Badge notice should keep its embedded footer metadata")
    }

    @Test("Only the latest message shows inline read status; older messages keep reader data for Message Info")
    func onlyLatestMessageShowsReadStatus() throws {
        let vm = try makeViewModel()
        let alice = try UserID("@alice:example.org")
        let me = try UserID("@me:example.org")
        let bob = try UserID("@bob:example.org")
        let t0 = baseTime

        let items: [TimelineItem] = [
            TimelineItem(id: TimelineItemID("m1"), content: .event(TimelineEvent(
                eventID: try EventID("$m1"), sender: me, senderName: "Me", timestamp: t0,
                isOwn: true, kind: .text("First", isEdited: false), sendState: .sent, readBy: [bob]
            ))),
            TimelineItem(id: TimelineItemID("m2"), content: .event(TimelineEvent(
                eventID: try EventID("$m2"), sender: me, senderName: "Me", timestamp: t0.addingTimeInterval(60),
                isOwn: true, kind: .text("Second", isEdited: false), sendState: .sent, readBy: [bob]
            ))),
            TimelineItem(id: TimelineItemID("m3"), content: .event(TimelineEvent(
                eventID: try EventID("$m3"), sender: alice, senderName: "Alice", timestamp: t0.addingTimeInterval(600),
                isOwn: false, kind: .text("Latest", isEdited: false), sendState: .sent, readBy: [bob]
            ))),
            TimelineItem(id: TimelineItemID("div"), content: .virtual(.dateDivider(t0.addingTimeInterval(900)))),
        ]

        let built = vm.buildRows(items)
        #expect(built.map(\.showsReadStatus) == [false, false, true, false])
        // Older own messages retain reader data for Message Info, and suppress both checkmark and read avatars inline.
        #expect(built[0].seenBy == 1 && built[0].allReaders.count == 1)
        #expect(built[0].delivery == .read && built[0].shownDelivery == nil)
        #expect(built[1].seenBy == 1 && built[1].allReaders.count == 1)
        #expect(built[1].delivery == .read && built[1].shownDelivery == nil)
        // Latest message keeps inline read status enabled.
        #expect(built[2].showsReadStatus && built[2].seenBy == 1)

        // Older sent own message hides its checkmark; latest sent/read own message shows its mark; sending stays visible.
        let ownSentItems: [TimelineItem] = [
            TimelineItem(id: TimelineItemID("s1"), content: .event(TimelineEvent(
                eventID: try EventID("$s1"), sender: me, senderName: "Me", timestamp: t0,
                isOwn: true, kind: .text("Older sent", isEdited: false), sendState: .sent
            ))),
            TimelineItem(id: TimelineItemID("s2"), content: .event(TimelineEvent(
                eventID: try EventID("$s2"), sender: me, senderName: "Me", timestamp: t0.addingTimeInterval(600),
                isOwn: true, kind: .text("Latest sent", isEdited: false), sendState: .sent
            ))),
        ]
        let ownSentBuilt = vm.buildRows(ownSentItems)
        #expect(ownSentBuilt[0].delivery == .sent && ownSentBuilt[0].shownDelivery == nil)
        #expect(ownSentBuilt[1].delivery == .sent && ownSentBuilt[1].shownDelivery == .sent)

        let ownReadItems: [TimelineItem] = [
            ownSentItems[0],
            TimelineItem(id: TimelineItemID("r2"), content: .event(TimelineEvent(
                eventID: try EventID("$r2"), sender: me, senderName: "Me", timestamp: t0.addingTimeInterval(600),
                isOwn: true, kind: .text("Latest read", isEdited: false), sendState: .sent, readBy: [bob]
            ))),
        ]
        let ownReadBuilt = vm.buildRows(ownReadItems)
        #expect(ownReadBuilt[0].shownDelivery == nil)
        #expect(ownReadBuilt[1].shownDelivery == .read)

        // When the latest message is still sending, it keeps its honest sending indicator.
        let ownSendingItems: [TimelineItem] = [
            items[0],
            TimelineItem(id: TimelineItemID("m4"), content: .event(TimelineEvent(
                eventID: try EventID("$m4"), sender: me, senderName: "Me", timestamp: t0.addingTimeInterval(900),
                isOwn: true, kind: .text("Newest own", isEdited: false), sendState: .sent, readBy: [bob]
            ))),
            TimelineItem(id: TimelineItemID("m5"), content: .event(TimelineEvent(
                eventID: try EventID("$m5"), sender: me, senderName: "Me", timestamp: t0.addingTimeInterval(930),
                isOwn: true, kind: .text("Still sending", isEdited: false), sendState: .sending
            ))),
        ]
        let ownSendingBuilt = vm.buildRows(ownSendingItems)
        #expect(ownSendingBuilt.map(\.showsReadStatus) == [false, false, true])
        #expect(ownSendingBuilt[1].shownDelivery == nil)
        #expect(ownSendingBuilt[2].shownDelivery == .sending)

        // Focused excerpt that hasn't reached the room tail shows no inline read status on any row.
        var focusedSnapshot = TimelineCoordinator.Snapshot(
            items: items, isPaginating: false, reachedStart: false, paginationError: nil
        )
        focusedSnapshot.focus = try EventID("$m2")
        focusedSnapshot.reachedEnd = false
        vm.navigation.noteFocus(of: focusedSnapshot)
        let focusedBuilt = vm.buildRows(items)
        #expect(focusedBuilt.allSatisfy { !$0.showsReadStatus })
    }

    @Test("Hidden-preview videos keep sender/footer chrome and newerVersion LifeShare rows avoid duplicate footers")
    func hiddenVideoChromeAndNewerLifeShareSingleFooter() throws {
        // Hidden-preview video retains sender and footer chrome on the placeholder surface with 0 pt receipt jump.
        let room = try RoomID("!hidden:example.org")
        let hiddenVM = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room),
            previewsAllowed: { false },
            locale: Locale(identifier: "en_US"),
            timeZone: TimeZone(identifier: "UTC") ?? .gmt
        )
        let eventID = try EventID("$hv1")
        let ref = MediaRef(token: "hv-ref")
        var v0 = TimelineRow(
            id: "hv", style: .message, sender: "evan", text: "clip.mp4", eventID: eventID,
            video: .init(ref: ref, filename: "clip.mp4", duration: 42, aspectRatio: 16.0 / 9.0)
        )
        v0.time = "3:15 PM"
        v0.endsRun = true
        var v1 = v0
        v1.seenBy = 1
        v1.allReaders = try readers(1)
        var v5 = v0
        v5.seenBy = 5
        v5.allReaders = try readers(5)

        let hv0 = measureHeight(v0, model: hiddenVM)
        let hv1 = measureHeight(v1, model: hiddenVM)
        let hv5 = measureHeight(v5, model: hiddenVM)
        #expect(hv0 > 0)
        #expect(abs(hv0 - hv1) < 0.5, "hidden-preview video jumped 0->1 readers: \(hv0) -> \(hv1)")
        #expect(abs(hv0 - hv5) < 0.5, "hidden-preview video jumped 0->5 readers: \(hv0) -> \(hv5)")

        let hiddenView = RowView(row: v1, model: hiddenVM, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil)
            .frame(width: 390)
            .environment(\.haloGlassFallback, true)
        let hiddenImg = try #require(ImageRenderer(content: hiddenView).uiImage)
        var vNoChrome = TimelineRow(
            id: "hv-plain", style: .message, sender: nil, text: "clip.mp4", eventID: eventID,
            video: .init(ref: ref, filename: "clip.mp4", duration: 42, aspectRatio: 16.0 / 9.0)
        )
        vNoChrome.time = nil
        vNoChrome.endsRun = false
        let plainView = RowView(row: vNoChrome, model: hiddenVM, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil)
            .frame(width: 390)
            .environment(\.haloGlassFallback, true)
        let plainImg = try #require(ImageRenderer(content: plainView).uiImage)
        #expect(hiddenImg.pngData() != plainImg.pngData(), "hidden-preview video must render sender and footer chrome overlays")

        // A `.newerVersion` LifeShare row keeps `showsText == true`; its footer must appear only once
        // (inside the text bubble), not duplicated inside `LifeCardView`.
        let vm = try makeViewModel()
        var lifeNoTime = TimelineRow(id: "ln0", style: .message, sender: "evan", text: "New card", eventID: eventID)
        lifeNoTime.life = .newerVersion
        lifeNoTime.time = nil
        lifeNoTime.endsRun = false

        var lifeWithTime = lifeNoTime
        lifeWithTime.time = "3:30 PM"
        lifeWithTime.endsRun = true

        // Short text ("New card") + inline timestamp inside MessageTextBubbleView adds ~0 pt height;
        // a duplicated footer inside LifeCardView would add >= 16 pt of vertical height.
        let hLifeNoTime = measureHeight(lifeNoTime, model: vm)
        let hLifeWithTime = measureHeight(lifeWithTime, model: vm)
        #expect(abs(hLifeWithTime - hLifeNoTime) < 6, "newerVersion LifeShare row should not duplicate its footer: \(hLifeNoTime) -> \(hLifeWithTime)")
    }

    @Test("Proposal A media and bubble objects keep constant height when read receipts grow")
    func mediaAndObjectsNoHeightJump() throws {
        let vm = try makeViewModel()
        let eventID = try EventID("$m1")
        let ref = MediaRef(token: "m1")

        let baseRows: [(String, TimelineRow)] = [
            ("photo", TimelineRow(
                id: "p", style: .message, sender: "evan", text: "photo.jpg",
                image: .init(ref: ref, aspectRatio: 4.0 / 3.0), eventID: eventID
            )),
            ("file", TimelineRow(
                id: "f", style: .message, sender: "evan", text: "Plan.pdf",
                eventID: eventID,
                file: .init(kind: .file, name: "Q4-Launch-Plan.pdf", detail: "PDF · 2.4 MB", ref: ref, size: 2_400_000, thumbnail: nil)
            )),
            ("audio", TimelineRow(
                id: "a", style: .message, sender: "evan", text: "[Voice message]",
                eventID: eventID,
                audio: .init(ref: ref, name: "voice.m4a", duration: 42, isVoice: true)
            )),
            ("poll", TimelineRow(
                id: "pl", style: .message, sender: "evan", text: "Lunch spot?",
                eventID: eventID,
                poll: PollDetails(
                    question: "Lunch spot today?",
                    options: [
                        PollOption(id: "1", text: "Ramen", votes: 4, selectedByMe: true),
                        PollOption(id: "2", text: "Sushi", votes: 2, selectedByMe: false),
                    ],
                    visibility: .disclosed,
                    maxSelections: 1,
                    totalVoters: 6,
                    ended: false
                )
            )),
        ]

        for (label, template) in baseRows {
            var r0 = template
            r0.time = "3:01 PM"
            r0.endsRun = true
            var r1 = r0
            r1.seenBy = 1
            r1.allReaders = try readers(1)
            var r5 = r0
            r5.seenBy = 5
            r5.allReaders = try readers(5)

            let h0 = measureHeight(r0, model: vm)
            let h1 = measureHeight(r1, model: vm)
            let h5 = measureHeight(r5, model: vm)
            #expect(abs(h0 - h1) < 0.5, "\(label) jumped 0->1 readers: \(h0) -> \(h1)")
            #expect(abs(h0 - h5) < 0.5, "\(label) jumped 0->5 readers: \(h0) -> \(h5)")
        }
    }

    @Test("All supported Proposal A message types render in Light, Dark, Graphic Doodle, and AX5")
    func renderAllTypesAcrossModes() throws {
        let vm = try makeViewModel()
        let eventID = try EventID("$all1")
        let issuer = try UserID("@evan:example.org")
        let recipient = try UserID("@me:example.org")
        let ref = MediaRef(token: "t1")

        let listState = ListModule.reduce(
            ListModule.Root(title: "Weekend Trip", mode: .todo, items: [
                .init(id: "1", text: "Book hotel"),
                .init(id: "2", text: "Pack charger"),
            ]),
            creator: issuer,
            operations: []
        )
        let wheelState = WheelModule.reduce(
            WheelModule.Root(title: "Dinner", items: [
                .init(id: "a", label: "Ramen"),
                .init(id: "b", label: "Sushi"),
            ]),
            wheel: eventID,
            creator: issuer,
            operations: []
        )
        let ledgerState = LedgerModule.reduce(
            LedgerModule.Root(title: "Tokyo Dinner", currency: "USD"),
            creator: issuer,
            operations: []
        )
        let cardRootEvent = try CardFixtures.root(id: eventID.rawValue, at: 1_700_000_000_000)
        let cardState = try #require(CardModule.reduce(root: cardRootEvent, operations: []))
        let coinNotice = CoinTransferModule.Notice(
            ledger: eventID, seq: 1, hash: "abc", from: issuer, to: recipient, amount: 5000, code: "PTS", decimals: 2
        )
        let day = try #require(LocalDay(year: 2026, month: 12, day: 25))
        let sleepSnapshot = LifeSnapshot(
            id: .day(.sleep, day), revision: 1, createdAt: baseTime, timeZoneID: "UTC", day: day,
            payload: .sleep(SleepSummary(start: baseTime.addingTimeInterval(-25_200), end: baseTime, asleepMinutes: 420))
        )

        func make(_ id: String, _ configure: (inout TimelineRow) -> Void = { _ in }, text: String = "x",
                  image: TimelineRow.Image? = nil, file: TimelineRow.FileTile? = nil, audio: TimelineRow.Audio? = nil,
                  video: TimelineRow.Video? = nil, location: TimelineRow.Location? = nil, poll: PollDetails? = nil,
                  isSticker: Bool = false) -> TimelineRow {
            var r = TimelineRow(
                id: id, style: .message, sender: "evan", text: text, image: image, eventID: eventID,
                isSticker: isSticker, file: file, audio: audio, video: video, location: location, poll: poll
            )
            r.time = "3:30 PM"
            r.endsRun = true
            r.senderID = issuer.rawValue
            configure(&r)
            return r
        }

        let rows: [TimelineRow] = [
            make("photo", text: "photo.jpg", image: .init(ref: ref, aspectRatio: 4.0 / 3.0)),
            make("video", video: .init(ref: ref, filename: "clip.mp4", caption: "Sunset", duration: 84, aspectRatio: 16.0 / 9.0)),
            make("gif", text: "https://static.klipy.com/ii/abc/md.gif"),
            make("sticker", text: "cat.png", image: .init(ref: ref, aspectRatio: 1), isSticker: true),
            make("file", file: .init(kind: .file, name: "Plan.pdf", detail: "PDF · 2 MB", ref: ref, size: 2_000_000, thumbnail: nil)),
            make("audio", audio: .init(ref: ref, name: "voice.m4a", duration: 42, isVoice: true)),
            make("emoji", text: "🥲"),
            make("fx", { $0.interactive = .effect(.init(effect: .fireworkBurst)) }, text: "🎆"),
            make("card", { $0.interactive = .card(cardState) }, text: "Coffee Treat"),
            make("todo", { $0.interactive = .list(listState) }, text: "Weekend Trip"),
            make("wheel", { $0.interactive = .wheel(wheelState) }, text: "Dinner"),
            make("badge", { $0.badgeNotice = HaloBadgeNoticeRef(award: eventID, recipients: [recipient]) }, text: "Badge"),
            make("points", { $0.interactive = .coinTransfer(coinNotice) }, text: "50 PTS"),
            make("ledger", { $0.interactive = .ledger(ledgerState) }, text: "Tokyo Dinner"),
            make("poll", poll: PollDetails(question: "Lunch?", options: [.init(id: "1", text: "Ramen", votes: 2, selectedByMe: true)], visibility: .disclosed, maxSelections: 1, totalVoters: 2, ended: false)),
            make("dice", { $0.interactive = .dice(.init(sides: 6, values: [5, 3])) }, text: "Rolled 8"),
            make("location", location: .init(latitude: 37.7764, longitude: -122.4233, title: "Blue Bottle", subtitle: "SF", mapsURL: nil)),
            make("life", { $0.life = .snapshot(sleepSnapshot) }, text: "Slept 7h"),
        ]

        let configs: [(ColorScheme, RoomBackdrop?, DynamicTypeSize)] = [
            (.light, nil, .large),
            (.dark, nil, .large),
            (.light, .graphic(.everyday), .large),
            (.light, .graphic(.everyday), .accessibility5),
        ]

        for (scheme, backdrop, typeSize) in configs {
            let stack = VStack(alignment: .leading, spacing: HaloSpacing.s) {
                ForEach(rows) { row in
                    RowView(row: row, model: vm, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil)
                }
            }
            .padding(HaloSpacing.m)
            .frame(width: 390)
            .haloRoomBackdropEnvironment(backdrop)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, typeSize)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: stack)
            renderer.scale = typeSize.isAccessibilitySize ? 1 : 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width >= 390 && image.size.height > 400)
        }
    }

    @Test("Capture iPhone 17 simulator screenshots for visual verification (env-gated)")
    func captureSimulatorVerificationScreenshots() async throws {
        let outDir = ProcessInfo.processInfo.environment["HALO_PROPOSAL_A_SNAPSHOT_DIR"]
        let room = try RoomID("!sim:example.org")
        let mediaPort = FakeMediaPort()
        let photoRef = MediaRef(token: "sim-photo")
        let videoRef = MediaRef(token: "sim-video")
        let stickerRef = MediaRef(token: "sim-sticker")

        let photoData = Self.makeSunsetPhotoPNG()
        let videoData = Self.makeTwilightVideoPNG()
        let stickerData = Self.makeStickerPNG()
        mediaPort.add(photoRef, data: photoData)
        mediaPort.add(videoRef, data: videoData)
        mediaPort.add(stickerRef, data: stickerData)

        let vm = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room),
            media: MediaLoader(port: mediaPort),
            locale: Locale(identifier: "en_US"),
            timeZone: TimeZone(identifier: "UTC") ?? .gmt
        )

        let photoImg = TimelineRow.Image(ref: photoRef, aspectRatio: 4.0 / 3.0)
        let videoImg = TimelineRow.Image(ref: videoRef, aspectRatio: 16.0 / 9.0)
        let stickerImg = TimelineRow.Image(ref: stickerRef, aspectRatio: 1.0)
        _ = await vm.mediaState.thumbnail(for: photoImg)
        _ = await vm.mediaState.thumbnail(for: videoImg)
        _ = await vm.mediaState.thumbnail(for: stickerImg)
        _ = await ImagePipeline.decode(photoData, maxPixel: ImagePipeline.Size.timeline)
        _ = await ImagePipeline.decode(videoData, maxPixel: ImagePipeline.Size.timeline)
        _ = await ImagePipeline.decode(stickerData, maxPixel: ImagePipeline.Size.sticker)

        let eventID = try EventID("$sim1")
        let issuer = try UserID("@evan:example.org")
        let recipient = try UserID("@me:example.org")
        let oneReader = [TimelineRow.Reader(id: "@s:example.org", name: "Sam", avatar: nil, readAt: baseTime)]
        let fileRef = MediaRef(token: "sim-file")
        let audioRef = MediaRef(token: "sim-audio")

        func makeRow(
            _ id: String,
            style: TimelineRow.Style = .message,
            sender: String? = "evan",
            text: String = "",
            time: String? = "2:54 PM",
            endsRun: Bool = true,
            continuesRun: Bool = false,
            delivery: TimelineRow.Delivery? = nil,
            readers: [TimelineRow.Reader] = [],
            image: TimelineRow.Image? = nil,
            file: TimelineRow.FileTile? = nil,
            audio: TimelineRow.Audio? = nil,
            video: TimelineRow.Video? = nil,
            location: TimelineRow.Location? = nil,
            poll: PollDetails? = nil,
            isSticker: Bool = false,
            configure: (inout TimelineRow) -> Void = { _ in }
        ) -> TimelineRow {
            var r = TimelineRow(
                id: id,
                style: style,
                sender: sender,
                text: text,
                image: image,
                eventID: eventID,
                isOwn: style == .ownMessage,
                isSticker: isSticker,
                file: file,
                audio: audio,
                video: video,
                location: location,
                poll: poll
            )
            r.time = time
            r.endsRun = endsRun
            r.continuesRun = continuesRun
            r.delivery = delivery
            r.seenBy = readers.count
            r.allReaders = readers
            r.senderID = style == .ownMessage ? recipient.rawValue : issuer.rawValue
            configure(&r)
            return r
        }

        let cardState = try #require(CardModule.reduce(
            root: try CardFixtures.root(id: "$simcard", at: 1_700_000_000_000),
            operations: []
        ))
        let listState = ListModule.reduce(
            ListModule.Root(title: "Weekend Trip", mode: .todo, items: [
                .init(id: "1", text: "Book hotel"),
                .init(id: "2", text: "Train tickets"),
                .init(id: "3", text: "Pack charger"),
            ]),
            creator: issuer,
            operations: []
        )
        let wheelState = WheelModule.reduce(
            WheelModule.Root(title: "Dinner Roulette", items: [
                .init(id: "a", label: "Ramen"),
                .init(id: "b", label: "Sushi"),
                .init(id: "c", label: "Tacos"),
            ]),
            wheel: eventID,
            creator: issuer,
            operations: []
        )
        let ledgerState = LedgerModule.reduce(
            LedgerModule.Root(title: "Tokyo Dinner", currency: "USD"),
            creator: issuer,
            operations: []
        )
        let coinNotice = CoinTransferModule.Notice(
            ledger: eventID, seq: 1, hash: "simhash", from: issuer, to: recipient, amount: 5000, code: "PTS", decimals: 2
        )
        let day = try #require(LocalDay(year: 2026, month: 12, day: 25))
        let sleepSnapshot = LifeSnapshot(
            id: .day(.sleep, day), revision: 1, createdAt: baseTime, timeZoneID: "UTC", day: day,
            payload: .sleep(SleepSummary(start: baseTime.addingTimeInterval(-27_720), end: baseTime, asleepMinutes: 462))
        )
        let pollSample = PollDetails(
            question: "Lunch spot today?",
            options: [
                .init(id: "1", text: "Ramen", votes: 4, selectedByMe: true),
                .init(id: "2", text: "Sushi", votes: 2, selectedByMe: false),
            ],
            visibility: .disclosed,
            maxSelections: 1,
            totalVoters: 6,
            ended: false
        )

        let scene1Rows: [TimelineRow] = [
            makeRow("s1-div1", style: .divider, sender: nil, text: "Fri, Dec 18", time: nil),
            makeRow("s1-1", sender: "shirdn", text: "优秀😀", time: "9:27 AM"),
            makeRow("s1-2", sender: "evan", text: "到公司，准备去吃饭", time: "11:25 AM"),
            makeRow("s1-3", sender: "shirdn", text: "OK", time: "6:27 PM"),
            makeRow("s1-4", sender: "evan", text: "手机好了吗", time: "7:59 AM"),
            makeRow("s1-5", sender: "shirdn", text: "好了", time: "8:07 AM", readers: oneReader),
            makeRow("s1-6", sender: "shirdn", text: "🥲", time: "3:39 PM", readers: oneReader),
            makeRow("s1-7", sender: "evan", text: "🎆", time: "3:40 PM", readers: oneReader) {
                $0.interactive = .effect(.init(effect: .fireworkBurst))
            },
            makeRow("s1-8", sender: "Christopher Alexander", text: "OK", time: "9:27 AM", readers: oneReader),
        ]

        let scene2Rows: [TimelineRow] = [
            makeRow("s2-div", style: .divider, sender: nil, text: "Tue, Dec 15", time: nil),
            makeRow("s2-txt", text: "Proposal A — Media & Attachments", time: "2:52 PM"),
            makeRow("s2-photo", text: "sunset.jpg", time: "2:54 PM", readers: oneReader, image: photoImg),
            makeRow("s2-video", text: "clip.mp4", time: "2:55 PM", readers: oneReader,
                    video: .init(ref: videoRef, filename: "clip.mp4", duration: 84, aspectRatio: 16.0 / 9.0, thumbnail: videoImg)),
            makeRow("s2-file", text: "Q4-Launch-Plan.pdf", time: "3:01 PM", readers: oneReader,
                    file: .init(kind: .file, name: "Q4-Launch-Plan.pdf", detail: "PDF · 2.4 MB", ref: fileRef, size: 2_400_000, thumbnail: nil)),
            makeRow("s2-audio", text: "[Voice message]", time: "3:04 PM", readers: oneReader,
                    audio: .init(ref: audioRef, name: "voice.m4a", duration: 42, isVoice: true)),
            makeRow("s2-sticker", text: "happy-cat.png", time: "3:08 PM", readers: oneReader, image: stickerImg, isSticker: true),
            makeRow("s2-emoji", sender: "evan", text: "🥲", time: "3:39 PM", readers: oneReader),
            makeRow("s2-fx", sender: "evan", text: "🎆", time: "3:40 PM", readers: oneReader) {
                $0.interactive = .effect(.init(effect: .fireworkBurst))
            },
        ]

        let scene3Rows: [TimelineRow] = [
            makeRow("s3-div", style: .divider, sender: nil, text: "Cards & Objects", time: nil),
            makeRow("s3-card", text: "Coffee Treat", time: "3:45 PM", readers: oneReader) {
                $0.interactive = .card(cardState)
            },
            makeRow("s3-badge", text: "Awarded a badge", time: "4:00 PM", readers: oneReader) {
                $0.badgeNotice = HaloBadgeNoticeRef(award: eventID, recipients: [recipient])
            },
            makeRow("s3-todo", text: "Weekend Trip", time: "3:50 PM", readers: oneReader) {
                $0.interactive = .list(listState)
            },
            makeRow("s3-wheel", text: "Dinner Roulette", time: "3:55 PM", readers: oneReader) {
                $0.interactive = .wheel(wheelState)
            },
            makeRow("s3-pts", text: "50 PTS", time: "4:02 PM", readers: oneReader) {
                $0.interactive = .coinTransfer(coinNotice)
            },
            makeRow("s3-ledger", text: "Tokyo Dinner", time: "4:06 PM", readers: oneReader) {
                $0.interactive = .ledger(ledgerState)
            },
            makeRow("s3-poll", text: "Lunch?", time: "4:10 PM", readers: oneReader, poll: pollSample),
            makeRow("s3-dice", text: "Rolled 8", time: "4:12 PM", readers: oneReader) {
                $0.interactive = .dice(.init(sides: 6, values: [5, 3]))
            },
            makeRow("s3-loc", text: "Blue Bottle", time: "4:15 PM", readers: oneReader,
                    location: .init(latitude: 37.7764, longitude: -122.4233, title: "Blue Bottle Coffee", subtitle: "315 Linden St, SF", mapsURL: nil)),
            makeRow("s3-life", text: "Slept 7h 42m", time: "4:18 PM", readers: oneReader) {
                $0.life = .snapshot(sleepSnapshot)
            },
        ]

        let scene4Rows: [TimelineRow] = [
            makeRow("s4-div", style: .divider, sender: nil, text: "Dark Mode · Own & Incoming", time: nil),
            makeRow("s4-txt", style: .ownMessage, sender: nil, text: "Shipping Proposal A today", time: "4:20 PM", delivery: .sent),
            makeRow("s4-photo", style: .ownMessage, sender: nil, text: "sunset.jpg", time: "4:21 PM", delivery: .read, readers: oneReader, image: photoImg),
            makeRow("s4-vid", style: .ownMessage, sender: nil, text: "clip.mp4", time: "4:22 PM", delivery: .sent,
                    video: .init(ref: videoRef, filename: "clip.mp4", caption: "Sunset clip", duration: 84, aspectRatio: 16.0 / 9.0, thumbnail: videoImg)),
            makeRow("s4-file", style: .ownMessage, sender: nil, text: "Q4-Launch-Plan.pdf", time: "4:23 PM", delivery: .sent,
                    file: .init(kind: .file, name: "Q4-Launch-Plan.pdf", detail: "PDF · 2.4 MB", ref: fileRef, size: 2_400_000, thumbnail: nil)),
            makeRow("s4-audio", style: .ownMessage, sender: nil, text: "[Voice message]", time: "4:24 PM", delivery: .read, readers: oneReader,
                    audio: .init(ref: audioRef, name: "voice.m4a", duration: 42, isVoice: true)),
            makeRow("s4-emoji", style: .ownMessage, sender: nil, text: "🥲", time: "4:25 PM", delivery: .read, readers: oneReader),
            makeRow("s4-fx", style: .ownMessage, sender: nil, text: "🎆", time: "4:26 PM", delivery: .read, readers: oneReader) {
                $0.interactive = .effect(.init(effect: .fireworkBurst))
            },
            makeRow("s4-badge", style: .ownMessage, sender: nil, text: "Badge", time: "4:27 PM", delivery: .sent) {
                $0.badgeNotice = HaloBadgeNoticeRef(award: eventID, recipients: [recipient])
            },
            makeRow("s4-poll", style: .ownMessage, sender: nil, text: "Lunch?", time: "4:28 PM", delivery: .sent, poll: pollSample),
            makeRow("s4-pts", style: .ownMessage, sender: nil, text: "50 PTS", time: "4:29 PM", delivery: .read, readers: oneReader) {
                $0.interactive = .coinTransfer(coinNotice)
            },
        ]

        let scenes: [(name: String, rows: [TimelineRow], scheme: ColorScheme, backdrop: RoomBackdrop?, theme: HaloBubbleTheme)] = [
            ("sim-01-text-fix-and-bare-emoji.png", scene1Rows, .light, nil, .halo),
            ("sim-02-media-doodle-light.png", scene2Rows, .light, .graphic(.everyday), .halo),
            ("sim-03-objects-doodle-light.png", scene3Rows, .light, .graphic(.everyday), .halo),
            ("sim-04-dark-own-and-incoming.png", scene4Rows, .dark, .graphic(.cosmos), .ocean),
        ]

        for scene in scenes {
            var markedRows = scene.rows
            let latestReceiptIndex = markedRows.lastIndex(where: { [.message, .ownMessage, .notice, .emote].contains($0.style) })
            for index in markedRows.indices {
                markedRows[index].showsReadStatus = (index == latestReceiptIndex)
            }
            let canvas = VStack(alignment: .leading, spacing: 10) {
                ForEach(markedRows) { row in
                    RowView(row: row, model: vm, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .frame(width: 393, alignment: .leading)
            .background {
                if let backdrop = scene.backdrop {
                    RoomBackdropView(backdrop)
                } else {
                    HaloColor.bgPrimary
                }
            }
            .haloRoomBackdropEnvironment(scene.backdrop)
            .environment(\.haloBubbleTheme, scene.theme)
            .environment(\.colorScheme, scene.scheme)
            .environment(\.haloGlassFallback, true)

            let renderer = ImageRenderer(content: canvas)
            renderer.scale = outDir == nil ? 1 : 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width >= 393 && image.size.height > 100)
            if let outDir {
                let png = try #require(image.pngData())
                let url = URL(fileURLWithPath: outDir).appendingPathComponent(scene.name)
                try png.write(to: url)
            }
        }
    }

    private static func makeSunsetPhotoPNG() -> Data {
        let size = CGSize(width: 600, height: 450)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.pngData { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.14, green: 0.25, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.91, green: 0.54, blue: 0.34, alpha: 1).cgColor,
                          UIColor(red: 0.96, green: 0.80, blue: 0.46, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.58, 1]) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            UIColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 0.92).setFill()
            cg.fillEllipse(in: CGRect(x: 380, y: 120, width: 96, height: 96))
            let back = UIBezierPath()
            back.move(to: CGPoint(x: 0, y: 310))
            back.addLine(to: CGPoint(x: 190, y: 215))
            back.addLine(to: CGPoint(x: 370, y: 295))
            back.addLine(to: CGPoint(x: 520, y: 225))
            back.addLine(to: CGPoint(x: 600, y: 265))
            back.addLine(to: CGPoint(x: 600, y: 450))
            back.addLine(to: CGPoint(x: 0, y: 450))
            back.close()
            UIColor(red: 0.16, green: 0.27, blue: 0.34, alpha: 0.9).setFill()
            back.fill()
            let front = UIBezierPath()
            front.move(to: CGPoint(x: 0, y: 355))
            front.addLine(to: CGPoint(x: 240, y: 290))
            front.addLine(to: CGPoint(x: 450, y: 345))
            front.addLine(to: CGPoint(x: 600, y: 300))
            front.addLine(to: CGPoint(x: 600, y: 450))
            front.addLine(to: CGPoint(x: 0, y: 450))
            front.close()
            UIColor(red: 0.08, green: 0.14, blue: 0.20, alpha: 0.96).setFill()
            front.fill()
        }
    }

    private static func makeTwilightVideoPNG() -> Data {
        let size = CGSize(width: 640, height: 360)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.pngData { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.06, green: 0.14, blue: 0.22, alpha: 1).cgColor,
                          UIColor(red: 0.14, green: 0.29, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.26, green: 0.20, blue: 0.38, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            UIColor(red: 0.24, green: 0.72, blue: 0.95, alpha: 0.22).setFill()
            cg.fillEllipse(in: CGRect(x: 40, y: 20, width: 220, height: 220))
            UIColor(red: 0.72, green: 0.36, blue: 0.92, alpha: 0.24).setFill()
            cg.fillEllipse(in: CGRect(x: 390, y: 120, width: 240, height: 240))
            let ridge = UIBezierPath()
            ridge.move(to: CGPoint(x: 0, y: 255))
            ridge.addLine(to: CGPoint(x: 165, y: 185))
            ridge.addLine(to: CGPoint(x: 325, y: 235))
            ridge.addLine(to: CGPoint(x: 495, y: 155))
            ridge.addLine(to: CGPoint(x: 640, y: 215))
            ridge.addLine(to: CGPoint(x: 640, y: 360))
            ridge.addLine(to: CGPoint(x: 0, y: 360))
            ridge.close()
            UIColor(red: 0.04, green: 0.09, blue: 0.14, alpha: 0.88).setFill()
            ridge.fill()
        }
    }

    private static func makeStickerPNG() -> Data {
        let size = CGSize(width: 240, height: 240)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.pngData { ctx in
            let rect = CGRect(x: 24, y: 24, width: 192, height: 192)
            let badge = UIBezierPath(roundedRect: rect, cornerRadius: 56)
            UIColor.white.setFill()
            badge.fill()
            let inner = rect.insetBy(dx: 12, dy: 12)
            let innerPath = UIBezierPath(roundedRect: inner, cornerRadius: 46)
            UIColor(red: 1.0, green: 0.88, blue: 0.56, alpha: 1).setFill()
            innerPath.fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 96)]
            let str = NSAttributedString(string: "🐱", attributes: attrs)
            let strSize = str.size()
            str.draw(at: CGPoint(x: (size.width - strSize.width) / 2, y: (size.height - strSize.height) / 2))
            _ = ctx
        }
    }
}
#endif
