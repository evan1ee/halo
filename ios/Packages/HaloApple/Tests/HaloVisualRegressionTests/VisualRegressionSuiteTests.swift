#if canImport(SwiftUI) && canImport(UIKit)
@testable import FeatureOnboarding
@testable import FeatureRoomDetails
@testable import FeatureTimeline
import Foundation
import HaloApplication
@testable import HaloBotRendering
import HaloDesignSystem
@testable import HaloDomain
import HaloFoundation
import HaloTestSupport
import SwiftUI
import Testing
import UIKit

@Suite("Visual Regression Harness Self-Tests (M21-4)")
@MainActor
struct VisualRegressionHarnessTests {
    @Test("Identical renders pass with zero delta; color, height, and RTL regressions fail")
    func harnessCatchesRealRegressions() throws {
        let baselineImg = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.accent, extraLines: false), mode: .light)
        let sameImg = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.accent, extraLines: false), mode: .light)
        let wrongTintImg = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.danger, extraLines: false), mode: .light)
        let tallerImg = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.accent, extraLines: true), mode: .light)
        let rtlImg = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.accent, extraLines: false), mode: .rtl)

        let baselineFP = try VisualFingerprint.compute(from: baselineImg)
        let sameFP = try VisualFingerprint.compute(from: sameImg)
        let wrongTintFP = try VisualFingerprint.compute(from: wrongTintImg)
        let tallerFP = try VisualFingerprint.compute(from: tallerImg)
        let rtlFP = try VisualFingerprint.compute(from: rtlImg)

        let sameDiff = VisualRegressionHarness.compare(actual: sameFP, expected: baselineFP)
        #expect(sameDiff.matches)
        #expect(sameDiff.lumaGridMAE == 0)
        #expect(sameDiff.chromaGridMAE == 0)

        let tintDiff = VisualRegressionHarness.compare(actual: wrongTintFP, expected: baselineFP)
        #expect(!tintDiff.matches, "Color regression must fail baseline comparison")

        let heightDiff = VisualRegressionHarness.compare(actual: tallerFP, expected: baselineFP)
        #expect(!heightDiff.matches, "Layout height regression must fail baseline comparison")

        let rtlDiff = VisualRegressionHarness.compare(actual: rtlFP, expected: baselineFP)
        #expect(!rtlDiff.matches, "RTL mirroring must differ from LTR baseline")
    }

    @Test("Baselines store each fingerprint compactly, round-trip it exactly, and reject damaged grids")
    func baselinesAreCompactAndLossless() throws {
        let image = try VisualRegressionHarness.render(sampleCard(tint: HaloColor.accent, extraLines: false), mode: .light)
        let fingerprint = try VisualFingerprint.compute(from: image)
        var store = VisualBaselineStore(environment: "iOS test")
        store.scenarios["sample"] = ["light": fingerprint]

        let data = try store.encoded()
        let text = try #require(String(data: data, encoding: .utf8))

        #expect(text.split(separator: "\n").count <= 14, "one fingerprint must stay a handful of lines, not one per grid cell")
        #expect(try JSONDecoder().decode(VisualBaselineStore.self, from: data) == store)

        let damaged = text.replacingOccurrences(of: "\"luma\" : \"", with: "\"luma\" : \"zz")
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(VisualBaselineStore.self, from: Data(damaged.utf8))
        }
    }

    private func sampleCard(tint: Color, extraLines: Bool) -> some View {
        HStack(spacing: HaloSpacing.m) {
            Circle()
                .fill(tint)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Project Halo")
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                Text(extraLines
                    ? "Line one of a longer preview message that wraps onto multiple lines to force a taller container height."
                    : "Short preview line")
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgPrimary)
    }
}

@Suite("Visual Regression Suite — Components & Key Screens (M21-4)")
@MainActor
struct VisualRegressionSuiteTests {
    @Test("All components and key screens match baselines across Light, Dark, Contrast, AX5, RTL, and iPad")
    func componentsAndKeyScreensAcrossAllSixModes() async throws {
        var recorded = VisualBaselineStore(environment: VisualRegressionHarness.currentEnvironment)

        // 1. Component: RoomRow + AvatarCircle + UnreadIndicator
        recorded.scenarios["component-room-rows"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-room-rows"
        ) {
            roomRowsShowcase()
        })

        // 2. Component: States & Banners (HaloBanner, ErrorState, EmptyState, LoadingState, UnreadIndicator)
        recorded.scenarios["component-states-banners"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-states-banners"
        ) {
            statesAndBannersShowcase()
        })

        // 3. Component: BotCardView (HaloBotRendering)
        recorded.scenarios["component-bot-card"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-bot-card"
        ) {
            botCardShowcase()
        })

        // 4. Key Screen: SignInView (S1 onboarding, including 520 pt iPad column)
        let auth = makeSignInViewModel()
        recorded.scenarios["screen-sign-in"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "screen-sign-in",
            invariants: .centred
        ) {
            SignInContent(model: auth)
                .background(HaloColor.bgPrimary)
        })

        // 5. Key Screen: NotificationPrimingView (S14 onboarding)
        recorded.scenarios["screen-notification-priming"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "screen-notification-priming",
            invariants: .centred
        ) {
            NotificationPrimingContent(onTurnOn: {}, onNotNow: {})
                .background(HaloColor.bgPrimary)
        })

        // 6. Key Screen: RoomSearchInput (M20-11 in-room search, in the composer's place)
        let (roomSearch, finishSearch) = try await makeRoomSearchViewModel()
        defer { finishSearch() }
        recorded.scenarios["screen-room-search-bar"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "screen-room-search-bar"
        ) {
            RoomSearchInput(model: roomSearch, onOpenThreadMessage: { _, _ in })
                .padding(HaloSpacing.s)
                .background(HaloColor.bgPrimary)
        })

        // 7. Key Screen: Timeline Rich Messages (RichTextMessageView + PollCardView + RoomLifecycleBanner)
        let timeline = try makeTimelineViewModel()
        let richShowcase = try timelineRichShowcase(timeline: timeline)
        recorded.scenarios["screen-timeline-rich-messages"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "screen-timeline-rich-messages"
        ) {
            richShowcase
        })

        // 7b. Component: replies quote their original inside their own bubble (TIMELINE FR-8)
        let replies = try replyBubblesShowcase(timeline: timeline)
        recorded.scenarios["component-reply-bubbles"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-reply-bubbles"
        ) {
            replies
        })

        // 7c. Component: interactive message cards (dice, an effect with text; ADR-0028, M23-4)
        recorded.scenarios["component-interactive-cards"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-interactive-cards"
        ) {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                DiceCardView(roll: DiceModule.Roll(sides: 6, values: [3, 5]), isFresh: false, isOwn: false)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.bubble)
                DiceCardView(roll: DiceModule.Roll(sides: 20, values: [17]), isFresh: false, isOwn: true)
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bubbleOwn, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.bubble)
                EffectCardView(root: EffectModule.Root(effect: .celebrationBurst, text: "We shipped it!"), replay: {})
                    .padding(HaloSpacing.m)
                    .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                    .haloContrastBorder(cornerRadius: HaloRadius.bubble)
            }
            .padding(HaloSpacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HaloColor.bgPrimary)
        })

        // 7d. Component: a to-do list card: one item done, one assigned to the reader (highlighted, IMV-7), one to someone else (M23-7)
        let me = try UserID("@me:example.org"), ann = try UserID("@ann:example.org")
        let listRoot = ListModule.Root(title: "Weekend trip", mode: .todo, items: [
            .init(id: "a1", text: "Book the train"), .init(id: "b2", text: "Pack the tent", assignee: me.rawValue),
            .init(id: "c3", text: "Buy snacks", assignee: ann.rawValue)])
        let tick = InteractiveEvent(eventID: try EventID("$tick"), sender: ann, timestamp: 2, envelope: InteractiveEnvelope(
            role: .update, kind: .list, version: 1, op: "item.check", opID: "op1",
            data: try JSONSerialization.data(withJSONObject: ["item": "a1", "checked": true]), relatesTo: try EventID("$list")))
        let listState = ListModule.reduce(listRoot, creator: ann, operations: [tick])
        timeline.interactive.ownUserID = me
        recorded.scenarios["component-list-card"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-list-card"
        ) {
            ListCardView(root: try! EventID("$list"), state: listState, model: timeline)  // swiftlint:disable:this force_try
                .padding(HaloSpacing.m)
                .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                .haloContrastBorder(cornerRadius: HaloRadius.bubble)
                .padding(HaloSpacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HaloColor.bgPrimary)
        })

        // 7e. Component: a ledger card: the reader is owed money; the first settle-up payments (M23-8)
        let cy = try UserID("@cy:example.org")
        func ledgerOp(_ number: Int, _ expense: LedgerModule.Expense, by sender: UserID) throws -> InteractiveEvent {
            struct Data: Encodable { let expense: LedgerModule.Expense }
            return InteractiveEvent(eventID: try EventID("$l\(number)"), sender: sender, timestamp: Int64(number), envelope: InteractiveEnvelope(
                role: .update, kind: .ledger, version: 1, op: "expense.add", opID: "l\(number)", data: try JSONEncoder().encode(Data(expense: expense)),
                relatesTo: try EventID("$ledger")))
        }
        let ledgerState = LedgerModule.reduce(LedgerModule.Root(title: "Lisbon trip", currency: "EUR"), creator: me, operations: [
            try ledgerOp(1, .init(id: "e1", payer: me.rawValue, amountMinor: 12_000, description: "Apartment",
                                  split: .equal(between: [me.rawValue, ann.rawValue, cy.rawValue])), by: me),
            try ledgerOp(2, .init(id: "e2", payer: ann.rawValue, amountMinor: 4_500, description: "Dinner",
                                  split: .equal(between: [me.rawValue, ann.rawValue, cy.rawValue])), by: ann),
        ])
        recorded.scenarios["component-ledger-card"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "component-ledger-card"
        ) {
            LedgerCardView(root: try! EventID("$ledger"), state: ledgerState, model: timeline)  // swiftlint:disable:this force_try
                .padding(HaloSpacing.m)
                .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                .haloContrastBorder(cornerRadius: HaloRadius.bubble)
                .padding(HaloSpacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HaloColor.bgPrimary)
                .environment(\.locale, Locale(identifier: "en_US"))
        })

        // 8. Key Screen: RoomPreviewCardContent (FeatureRoomDetails lifecycle preview)
        let designRoomID = try RoomID("!design:example.org")
        recorded.scenarios["screen-room-preview"] = encode(try VisualRegressionHarness.verifyAllModes(
            scenario: "screen-room-preview",
            invariants: .centred
        ) {
            RoomPreviewCardContent(
                preview: RoomLifecyclePreview(
                    roomID: designRoomID,
                    address: "#design:example.org",
                    name: "Design Critiques",
                    topic: "Weekly Apple-native UI reviews, accessibility audits, and visual polish.",
                    avatar: nil,
                    memberCount: 42,
                    membership: .none,
                    joinAccess: .knock
                ),
                knockReason: .constant("Hi! Joining for the M21 visual polish review."),
                isActing: false,
                actionError: nil,
                onOpen: { _ in },
                onJoin: {},
                onAccept: { _ in },
                onDecline: { _ in },
                onKnock: {},
                onCancelKnock: { _ in },
                onForget: { _ in },
                onClose: {}
            )
            .padding(HaloSpacing.m)
            .background(HaloColor.bgPrimary)
        })

        if let outPath = ProcessInfo.processInfo.environment["HALO_WRITE_VISUAL_BASELINES"], !outPath.isEmpty {
            let data = try recorded.encoded()
            let url = URL(fileURLWithPath: outPath)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
    }

    @Test(
        "Notification priming: the icon column holds its symbol, so it never overlaps the titles",
        arguments: [VisualMode.light, .ax5]
    )
    func primingIconColumnFitsItsSymbol(mode: VisualMode) throws {
        for symbol in NotificationPrimingContent.benefitSymbols {
            let natural = try intrinsicWidth(
                Image(systemName: symbol).font(.title3).symbolRenderingMode(.hierarchical),
                mode: mode
            )
            let column = try intrinsicWidth(PrimingBenefitIcon(symbol: symbol), mode: mode)
            #expect(column >= natural, "\(symbol) [\(mode.rawValue)] needs \(natural) px, column is \(column) px")
        }
    }

    // MARK: - Fixtures

    private func intrinsicWidth<V: View>(_ view: V, mode: VisualMode) throws -> Int {
        let renderer = ImageRenderer(content: view.fixedSize().environment(\.dynamicTypeSize, mode.dynamicTypeSize))
        renderer.scale = 2
        return try #require(renderer.cgImage).width
    }

    private func encode(_ map: [VisualMode: VisualFingerprint]) -> [String: VisualFingerprint] {
        Dictionary(uniqueKeysWithValues: map.map { ($0.key.rawValue, $0.value) })
    }

    @ViewBuilder
    private func roomRowsShowcase() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RoomRow(
                name: "Engineering",
                preview: "Maya: Pushed the visual regression harness for M21-4.",
                timestamp: "10:42",
                hasUnread: true,
                isMuted: false,
                isFavourite: true,
                indicator: .mentions(2)
            ) {
                AvatarCircle(name: "Engineering", imageData: nil, size: 48)
            }
            Divider()
            RoomRow(
                name: "Alex Rivera",
                preview: "Can we verify RTL and Increase Contrast before lunch?",
                timestamp: "09:15",
                hasUnread: true,
                isMuted: false,
                isFavourite: false,
                indicator: .count(7)
            ) {
                AvatarCircle(name: "Alex Rivera", imageData: nil, size: 48)
            }
            Divider()
            RoomRow(
                name: "Release Alerts",
                preview: "CI build #418 passed on all targets.",
                timestamp: "Yesterday",
                hasUnread: false,
                isMuted: true,
                isFavourite: false,
                indicator: .dot
            ) {
                AvatarCircle(name: "Release Alerts", imageData: nil, size: 48)
            }
            Divider()
            RoomRow(
                name: "Saved Messages",
                preview: "You: Remember to check AX5 on iPad Split View.",
                timestamp: "Mon",
                hasUnread: false,
                isMuted: false,
                isFavourite: false,
                indicator: .none
            ) {
                AvatarCircle(name: "Saved Messages", imageData: nil, size: 48)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s)
        .background(HaloColor.bgPrimary)
    }

    @ViewBuilder
    private func statesAndBannersShowcase() -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            HaloBanner(
                tone: .warning,
                icon: "wifi.slash",
                message: "Offline — messages will send when you reconnect.",
                actionTitle: "Retry",
                onAction: {},
                onDismiss: {}
            )
            ErrorState(
                layout: .inline,
                title: "Couldn't load earlier messages",
                message: "Check your connection and try again.",
                onRetry: {}
            )
            HStack(spacing: HaloSpacing.l) {
                UnreadIndicator(.dot)
                UnreadIndicator(.approximate)
                UnreadIndicator(.count(12))
                UnreadIndicator(.mentions(3))
            }
            .padding(HaloSpacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)

            EmptyState(
                icon: "bubble.left.and.bubble.right",
                title: "No messages yet",
                message: "Say hello to start this conversation."
            )
            .frame(maxWidth: .infinity)
            .padding(HaloSpacing.m)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)

            LoadingState(.rows(count: 2))
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgPrimary)
    }

    @ViewBuilder
    private func botCardShowcase() -> some View {
        let card = BotCard.todoList(
            title: "Release Checklist",
            rows: [
                .init(id: "1", text: "Verify Light & Dark tokens", isDone: true),
                .init(id: "2", text: "Run visual regression suite", isDone: false),
                .init(id: "3", text: "Check RTL layout mirroring", isDone: false),
                .init(id: "4", text: "Confirm bot heartbeat", isDone: false),
            ]
        )
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            BotCardView(
                card: card,
                state: { id in
                    switch id {
                    case "2": .pending
                    case "4": .noResponse
                    default: .open
                    }
                },
                tick: { _ in }
            )
            .padding(HaloSpacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.bubble)
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgPrimary)
    }

    private func makeSignInViewModel() -> AuthViewModel {
        let coordinator = SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain())
        let model = AuthViewModel(coordinator: coordinator)
        model.server = "matrix.example.org"
        model.apply(.signedOut(failure: .network(retryable: true)))
        return model
    }

    private func makeRoomSearchViewModel() async throws -> (RoomSearchViewModel, @MainActor () -> Void) {
        let room = try RoomID("!room:example.org")
        let rootID = try EventID("$root1")
        let searchPort = FakeSearchPort(corpus: [
            MessageSearchHit(
                roomID: room,
                eventID: try EventID("$h1"),
                threadRoot: rootID,
                senderID: "@alex:example.org",
                senderName: "Alex",
                body: "Visual regression check in thread",
                timestamp: Date(timeIntervalSince1970: 1_763_000_200)
            ),
            MessageSearchHit(
                roomID: room,
                eventID: try EventID("$h2"),
                threadRoot: nil,
                senderID: "@maya:example.org",
                senderName: "Maya",
                body: "Visual regression check passed",
                timestamp: Date(timeIntervalSince1970: 1_763_000_100)
            ),
        ])
        let coordinator = SearchCoordinator(port: searchPort, sleep: { _ in })
        let (statusStream, statusCont) = AsyncStream<SearchIndexStatus>.makeStream()
        let model = RoomSearchViewModel(
            room: room,
            coordinator: coordinator,
            statuses: { statusStream },
            roomCoverage: {
                RoomSearchCoverage(room: room, state: .partial, anchor: nil, oldest: Date(timeIntervalSince1970: 1_763_000_000))
            },
            jumpToEvent: { _ in true },
            locale: Locale(identifier: "en_US")
        )
        model.open()
        statusCont.yield(SearchIndexStatus(phase: .indexing, completeRooms: 1, totalRooms: 4))
        model.query = "regression"
        // Snapshot only the settled bar: a jump or load still in flight draws a spinner, which depends on timing.
        func settled() -> Bool {
            model.positionText == "1 of 2" && model.indexNotice != nil
                && !model.isLoading && !model.isLoadingMore && !model.isJumping
        }
        for _ in 0..<10_000 where !settled() {
            await Task.yield()
        }
        try #require(settled(), "in-room search never settled")
        return (model, {
            statusCont.finish()
            model.close()
        })
    }

    private func makeTimelineViewModel() throws -> TimelineViewModel {
        let room = try RoomID("!room:example.org")
        let coordinator = TimelineCoordinator(port: FakeTimelinePort(), room: room)
        return TimelineViewModel(coordinator: coordinator, room: room)
    }

    private func replyBubblesShowcase(timeline: TimelineViewModel) throws -> some View {
        var incoming = TimelineRow(
            id: "reply-1", style: .message, sender: "Maya", text: "Done, it's on the shelf by the door.", eventID: try EventID("$reply1"),
            reply: .init(eventID: try EventID("$orig1"), sender: "evan", snippet: "Remind me to set up the camera the day after tomorrow at 8.30 pm")
        )
        incoming.time = "10:01 PM"
        var own = TimelineRow(
            id: "reply-2", style: .ownMessage, sender: nil, text: "test", eventID: try EventID("$reply2"), isOwn: true,
            reply: .init(eventID: try EventID("$orig2"), sender: "Maya", snippet: "Done, it's on the shelf by the door.")
        )
        own.time = "10:02 PM"
        var missing = TimelineRow(
            id: "reply-3", style: .message, sender: "Alex", text: "Which one?", eventID: try EventID("$reply3"),
            reply: .init(eventID: nil, sender: nil, snippet: nil)
        )
        missing.time = "10:03 PM"
        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            ForEach([incoming, own, missing]) { row in
                RowView(row: row, model: timeline, onOpenThread: nil, onOpenPhoto: nil, onSaveAsSticker: nil)
            }
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgPrimary)
    }

    private func timelineRichShowcase(timeline: TimelineViewModel) throws -> some View {
        let html = """
        <h3>Release Notes</h3>
        <p>Verified <span data-mx-spoiler="metrics">48 visual checks</span> across all modes.</p>
        <pre><code class="language-swift">let rtl = 1
        print(rtl)</code></pre>
        <ul><li>Light &amp; Dark</li><li>Increase Contrast &amp; AX5</li></ul>
        <table><thead><tr><th>Mode</th><th>Width</th></tr></thead><tbody><tr><td>iPhone</td><td>390 pt</td></tr><tr><td>iPad</td><td>820 pt</td></tr></tbody></table>
        """
        let doc = RichTextParser.parse(html)
        let poll = PollDetails(
            question: "Which simulator width should we audit next?",
            options: [
                .init(id: "a", text: "iPhone SE (375 pt)", votes: 3, selectedByMe: false),
                .init(id: "b", text: "iPad Split View (820 pt)", votes: 7, selectedByMe: true),
            ],
            visibility: .disclosed,
            maxSelections: 1,
            totalVoters: 10,
            ended: false
        )
        let pollRow = TimelineRow(
            id: "poll-1",
            style: .message,
            sender: "Maya",
            text: poll.question,
            eventID: try EventID("$poll1"),
            poll: poll
        )
        let successor = RoomSuccessor(
            roomID: try RoomID("!v2:example.org"),
            reason: "Upgraded to room version 12 for creator moderation."
        )

        return VStack(alignment: .leading, spacing: HaloSpacing.m) {
            RichTextMessageView(document: doc, isOwn: false)
                .padding(HaloSpacing.m)
                .background(HaloColor.bubbleOther, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
                .haloContrastBorder(cornerRadius: HaloRadius.bubble)
            PollCardView(row: pollRow, poll: poll, model: timeline, isOwn: false)
                .haloContrastBorder(cornerRadius: HaloRadius.bubble)
            RoomLifecycleBanner(
                state: .upgraded(successor),
                isWorking: false,
                errorMessage: nil,
                onOpenSuccessor: { _ in },
                onLeaveAndForget: {},
                onForget: {},
                onCancelKnock: {}
            )
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.bgPrimary)
    }
}
#endif
