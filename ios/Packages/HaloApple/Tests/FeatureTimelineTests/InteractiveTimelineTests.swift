import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFX
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// Dice and effects in the open room (M23-4, ADR-0028, ARCHITECTURE §7): cards instead of text, sending from the More tab, and
/// effects that play once and only for live arrivals.
@MainActor @Suite("Interactive timeline (M23-4)", .serialized)
struct InteractiveTimelineTests {
    let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    let ann = try! UserID("@ann:x.org")  // swiftlint:disable:this force_try
    nonisolated static let now = Date(timeIntervalSince1970: 1_000_000)

    init() { TimelineInteractiveModel.resetHandledForTesting() }

    func effect(_ id: String, _ effect: EffectID = .fireworkBurst, secondsAgo: TimeInterval = 5) throws -> TimelineItem {
        let data = try JSONEncoder().encode(EffectModule.Root(effect: effect))
        return TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-secondsAgo), isOwn: false,
            kind: .text("🎆 sent fireworks", isEdited: false),
            interactive: InteractiveEnvelope(role: .root, kind: .effect, version: 1, op: nil, opID: nil, data: data, relatesTo: nil))))
    }

    func text(_ id: String, secondsAgo: TimeInterval = 5) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-secondsAgo), isOwn: false,
            kind: .text(id, isEdited: false))))
    }

    func open(_ port: FakeTimelinePort, until last: String) async -> TimelineViewModel {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), now: { Self.now })
        await model.start()
        for _ in 0..<200_000 where model.lastRowID != last { await Task.yield() }
        return model
    }

    @Test("an effect plays by itself once per device: live arrivals, or the first time its card is seen within a day (D157)")
    func effectsAutoplay() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try effect("history"), try text("t1")], older: [[try effect("older", secondsAgo: 3)]])
        let model = await open(port, until: "t1")
        #expect(model.interactive.playing == nil, "the first load waits for its cards to be seen")

        await model.loadEarlier()
        for _ in 0..<200_000 { if case .live(let rows, false, _, _) = model.content, rows.contains(where: { $0.id == "older" }) { break }; await Task.yield() }
        #expect(model.interactive.playing == nil, "an older page waits for its cards too")

        try port.emit(.append([try effect("live", .celebrationBurst), try effect("stale", secondsAgo: 180)]), in: room)
        for _ in 0..<200_000 where model.lastRowID != "stale" { await Task.yield() }
        let playing = try #require(model.interactive.playing)
        #expect(playing.id.rawValue == "$live" && playing.effect == .celebrationBurst)
        #expect(playing.seed == EffectModule.seed(of: .init(effect: .celebrationBurst), eventID: playing.id), "no seed in the root: the event ID's")
        model.interactive.finished(playing)
        #expect(model.interactive.playing == nil, "a stale live arrival doesn't play by itself")

        let history = EffectModule.Root(effect: .fireworkBurst, seed: 42)
        model.interactive.cardAppeared(id: try EventID("$history"), root: history, sent: Self.now.addingTimeInterval(-3600))
        let seen = try #require(model.interactive.playing)
        #expect(seen.id.rawValue == "$history" && seen.seed == 42, "a card seen for the first time plays, with the sender's seed")
        model.interactive.finished(seen)
        model.interactive.cardAppeared(id: try EventID("$history"), root: history, sent: Self.now.addingTimeInterval(-3600))
        model.interactive.cardAppeared(id: try EventID("$live"), root: .init(effect: .celebrationBurst), sent: Self.now)
        model.interactive.cardAppeared(id: try EventID("$old"), root: history, sent: Self.now.addingTimeInterval(-2 * 86_400))
        model.interactive.cardAppeared(id: try EventID("$undated"), root: history, sent: nil)
        #expect(model.interactive.playing == nil, "never twice, never over a day old")

        model.interactive.replay(id: playing.id, root: .init(effect: .celebrationBurst))
        #expect(model.interactive.playing == playing, "a tap on the card plays it again")
        await model.stop()

        let again = await open(port, until: "stale")
        again.interactive.cardAppeared(id: try EventID("$live"), root: .init(effect: .celebrationBurst), sent: Self.now)
        #expect(again.interactive.playing == nil, "reopening the room doesn't replay")
        await again.stop()
    }

    func request(_ id: String, _ effect: EffectID = .fireworkBurst, seed: UInt32 = 1) throws -> EffectRequest {
        try #require(EffectResolver.resolve(.init(effect: effect, seed: seed), eventID: try EventID("$" + id)))
    }

    @Test("per-send seed: what Halo sends, halo-emoji reads as the same seed, variation and intensity (halo-emoji ADR-0031)")
    func perSendSeedWire() throws {
        #expect(EffectModule.currentVariation == HaloEmojiMessageEffect.currentVariation, "Halo names the engine's newest version")
        let event = try EventID("$Qx7b2KfT9mLwZ0aR:example.org")
        for (seed, intensity) in [(UInt32(0), HaloDomain.EffectIntensity.subtle), (2_718_281_828, .normal), (.max, .epic)] {
            let outgoing = try EffectModule.outgoing(.heartExplosion, text: "Halo", intensity: intensity, seed: seed)
            let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
            let data = try #require(object["data"] as? [String: Any])
            let engine = try #require(HaloEmojiMessageEffect(content: data, eventID: event.rawValue))
            let root = try JSONDecoder().decode(EffectModule.Root.self, from: JSONSerialization.data(withJSONObject: data))
            let request = try #require(EffectResolver.resolve(root, eventID: event))
            #expect(engine.seed.value == request.seed && engine.variation == request.variation && engine.intensity == request.intensity.player)
            #expect(engine.effect == request.effect.rawValue && engine.text == request.message)
        }
        // A root from before seeds and variations: both sides fall back to the event ID and version 1.
        let old: [String: Any] = ["effect": "heart_explosion"]
        let engine = try #require(HaloEmojiMessageEffect(content: old, eventID: event.rawValue))
        let request = try #require(EffectResolver.resolve(EffectModule.Root(effect: .heartExplosion), eventID: event))
        #expect(engine.seed.value == request.seed && engine.variation == 1 && request.variation == 1)
    }

    @Test("effects engine: every catalog effect has a Schema 5 recipe in HaloFX, and nothing else does (ADR-0034)")
    func catalogMatchesRegistry() {
        #expect(Set(EffectCatalog.all.map(\.id.rawValue)) == Set(EffectLibrary.haloEmoji.ids))
        for descriptor in EffectCatalog.all { #expect(EffectText.name(descriptor.id) != EffectText.name(EffectID("unknown")), "\(descriptor.id) has a name") }
    }

    @Test("Express search finds effects by name, description, category and wire name, ignoring case; every effect is described (D159)")
    func expressSearch() {
        for descriptor in EffectCatalog.all { #expect(!EffectText.summary(descriptor.id).isEmpty, "\(descriptor.id) has a summary") }
        #expect(EffectText.search("diamond") == [.diamondGlory])
        #expect(EffectText.search("BOLT").contains(.lightningStrike), "by description")
        #expect(EffectText.search("rage burst").contains(.rageBurst), "by name and by wire name")
        #expect(Set(EffectText.search("magic")).isSuperset(of: [.lightningStrike, .meteorImpact, .diamondGlory]), "by category")
        #expect(EffectText.search("champ").isEmpty, "only offered effects are found")
        #expect(EffectText.search("  ").isEmpty && EffectText.search("zzqx").isEmpty)
        for collection in EffectCatalog.offeredCollections { #expect(EffectText.collection(collection) != collection.id, "\(collection.id) has a name") }
    }

    @Test("playback: full-screen effects queue one at a time (at most three waiting); a tap stops a playing one (D158)")
    func playbackQueue() throws {
        let effects = EffectPlaybackCoordinator(log: PlayedEffectsLog(defaults: try #require(UserDefaults(suiteName: "effects.\(UUID())"))),
                                                now: { Self.now })
        let shows = try (0..<5).map { try request("q\($0)") }
        for show in shows { effects.toggle(show) }
        #expect(effects.playing == shows[0])
        effects.toggle(shows[0])
        #expect(effects.playing == shows[1], "a tap on the playing effect's card stops it; the next starts")
        effects.finished(shows[1])
        #expect(effects.playing == shows[2])
        effects.finished(shows[2])
        #expect(effects.playing == shows[3])
        effects.finished(shows[3])
        #expect(effects.playing == nil, "the fifth didn't fit in the queue")
        effects.finished(shows[3])
        #expect(effects.playing == nil, "finishing twice is harmless")
    }

    @Test("playback: inline effects play in their card, several at once, only once seen; cancelAll ends everything (D158)")
    func playbackInline() throws {
        let log = PlayedEffectsLog(defaults: try #require(UserDefaults(suiteName: "effects.\(UUID())")))
        let effects = EffectPlaybackCoordinator(log: log, now: { Self.now })
        let sparkle = EffectRequest(id: try EventID("$s1"), effect: .fireworkBurst, seed: 1, intensity: .normal, presentation: .inline)
        let other = EffectRequest(id: try EventID("$s2"), effect: .fireworkBurst, seed: 1, intensity: .normal, presentation: .inline)
        let full = try request("f1", .frostExplosion)
        #expect(sparkle.presentation == .inline && full.presentation == .fullScreen)
        effects.arrived(sparkle, sent: Self.now)
        #expect(effects.playingInline.isEmpty, "an inline effect waits for its card")
        effects.cardAppeared(sparkle, sent: Self.now)
        effects.cardAppeared(other, sent: Self.now)
        effects.arrived(full, sent: Self.now)
        #expect(effects.playingInline.count == 2 && effects.playing == full, "inline ones don't wait for the full-screen one")
        #expect(effects.isPlaying(sparkle.id) && log.contains(sparkle.id))
        effects.finished(sparkle)
        #expect(!effects.isPlaying(sparkle.id) && effects.isPlaying(other.id))
        effects.toggle(full)
        effects.toggle(try request("f2"))
        effects.cancelAll()
        #expect(effects.playing == nil && effects.playingInline.isEmpty)
        effects.cardAppeared(sparkle, sent: Self.now)
        #expect(effects.playingInline.isEmpty, "a show that played (or was cancelled) never plays by itself again")
    }

    @Test("sending an effect with an intensity: it travels in the root and becomes the most recent (D158)")
    func sendingIntensity() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try text("t1")])
        let model = await open(port, until: "t1")
        let preferences = PreferencesStore(port: FakePreferencesPort(initial: PreferencesSnapshot()))
        model.preferences = preferences
        #expect(await model.interactive.sendEffect(.warmHug, text: nil, intensity: .epic))
        let sent = try #require(port.sentInteractive(in: room).last)
        #expect(sent.body == "🤗 sent a warm hug")
        #expect(String(data: sent.payload, encoding: .utf8)?.contains("\"intensity\":3") == true)
        #expect(preferences.recentEffects == ["warm_hug"])
        await model.stop()
    }

    @Test("dice and effect roots draw a card instead of their text")
    func cardsReplaceText() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([try effect("e"), try text("t")])
        #expect(rows[0].showsInteractiveCard && !rows[0].showsText)
        #expect(!rows[1].showsInteractiveCard && rows[1].showsText)
    }

    @Test("Roll and an effect send roots; a failure keeps its reason for the panel")
    func sending() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try text("t1")])
        let model = await open(port, until: "t1")
        #expect(await model.interactive.rollDice(count: 2, sides: 20))
        #expect(await model.interactive.sendEffect(.heartExplosion))
        #expect(await model.interactive.sendEffect(.celebrationBurst, text: "  Well done  "))
        let sent = port.sentInteractive(in: room)
        #expect(sent.map(\.role) == [.root, .root, .root])
        #expect(sent[2].body == "🎉 Well done", "a message replaces the default sentence, trimmed (M23-5)")
        #expect(sent[0].body.hasPrefix("🎲 rolled ") && sent[0].body.hasSuffix("(2 dice, d20)"))
        #expect(sent[1].body == "❤️ sent an explosion of love")

        port.failNextInteractive(in: room, with: .network(retryable: true))
        #expect(await model.interactive.sendEffect(.fireworkBurst) == false)
        #expect(model.interactive.sendError == "Can't reach the server. It wasn't sent.")
        #expect(await model.interactive.rollDice(count: 9, sides: 6) == false)
        #expect(model.interactive.sendError == "Roll 1 to 5 dice with 4 to 100 sides.")
        #expect(await model.interactive.sendEffect(.heartExplosion, text: String(repeating: "a", count: 201)) == false)
        #expect(model.interactive.sendError == "The text is too long (200 characters at most).")
        await model.stop()
    }

    // MARK: Lists (M23-7)

    func list(_ id: String) throws -> TimelineItem {
        let root = ListModule.Root(title: "Trip", mode: .todo, items: [.init(id: "a1", text: "Tickets"), .init(id: "b2", text: "Hotel")])
        return TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-60), isOwn: false,
            kind: .text("📋 Trip", isEdited: false),
            interactive: InteractiveEnvelope(role: .root, kind: .list, version: 1, op: nil, opID: nil, data: try JSONEncoder().encode(root), relatesTo: nil))))
    }

    func checkUpdate(_ id: String, opID: String, root: String, item: String) throws -> TimelineItem {
        let data = try JSONSerialization.data(withJSONObject: ["item": item, "checked": true])
        return TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: try UserID("@me:x.org"), senderName: "Me", timestamp: Self.now, isOwn: true,
            kind: .unsupported,
            interactive: InteractiveEnvelope(role: .update, kind: .list, version: 1, op: "item.check", opID: opID, data: data,
                                             relatesTo: try EventID("$" + root)))))
    }

    func listState(_ model: TimelineViewModel, _ root: String) -> ListModule.State? {
        guard case .live(let rows, _, _, _) = model.content,
              case .list(let state) = rows.first(where: { $0.eventID?.rawValue == "$" + root })?.interactive else { return nil }
        return state
    }

    @Test("a tick shows as pending until its update is in the timeline; a failed one keeps its reason and can be sent again")
    func listTicks() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try list("L"), try text("t1")])
        let model = await open(port, until: "t1")
        let rootID = try EventID("$L")
        let state = try #require(listState(model, "L"))
        #expect(state.items.map(\.text) == ["Tickets", "Hotel"] && state.checkedCount == 0)
        #expect(model.buildRows([try list("L")])[0].showsInteractiveCard, "a list draws its card")

        await model.interactive.check(state.items[0], checked: true, in: rootID)
        let pending = try #require(model.interactive.pending[rootID]?.first)
        #expect(pending.listOp == .check && pending.checked == true && pending.failure == nil, "sent, not yet in the timeline")
        #expect(port.sentInteractive(in: room).last?.role == .update)

        try port.emit(.append([try checkUpdate("u1", opID: pending.opID, root: "L", item: "a1")]), in: room)
        for _ in 0..<200_000 where model.interactive.pending[rootID] != nil { await Task.yield() }
        #expect(model.interactive.pending[rootID] == nil, "its update arrived")
        #expect(listState(model, "L")?.checkedCount == 1)

        port.failNextInteractive(in: room, with: .network(retryable: true))
        await model.interactive.check(state.items[1], checked: true, in: rootID)
        let failed = try #require(model.interactive.pending[rootID]?.first)
        #expect(failed.failure != nil)
        #expect(model.interactive.listError[rootID] == "Can't reach the server. It wasn't sent.")
        let sentBefore = port.sentInteractive(in: room).count
        await model.interactive.retry(failed)
        #expect(port.sentInteractive(in: room).count == sentBefore + 1, "Retry sends it again")
        #expect(model.interactive.pending[rootID]?.contains { $0.failure != nil } != true)
        #expect(model.interactive.listError[rootID] == nil)
        await model.stop()
    }

    @Test("a new list sends a root; assigning someone else notifies them, taking an item is silent")
    func listCreateAndAssign() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try list("L"), try text("t1")])
        let model = await open(port, until: "t1")
        let me = try UserID("@me:x.org")
        model.interactive.ownUserID = me
        #expect(await model.interactive.createList(title: "Groceries", mode: .checklist, items: [.init(text: "Milk"), .init(text: "Eggs")]))
        #expect(port.sentInteractive(in: room).last?.role == .root)

        let item = try #require(listState(model, "L")?.items.first)
        await model.interactive.assign(item, to: ann, name: "Ann", in: try EventID("$L"))
        #expect(port.sentInteractive(in: room).last?.mentions == [ann], "assigning Ann mentions her")
        await model.interactive.assign(item, to: me, name: "", in: try EventID("$L"))
        #expect(port.sentInteractive(in: room).last?.mentions.isEmpty == true, "taking it is silent")
        await model.stop()
    }

    // MARK: Ledgers (M23-8)

    @Test("money: minor units by the currency's digits, never a fraction of a minor unit")
    func ledgerMoney() {
        #expect(LedgerMoney.minor(Decimal(string: "12.34")!, "EUR") == 1234)  // swiftlint:disable:this force_unwrapping
        #expect(LedgerMoney.minor(Decimal(string: "12.345")!, "EUR") == nil)  // swiftlint:disable:this force_unwrapping
        #expect(LedgerMoney.minor(1500, "JPY") == 1500)
        #expect(LedgerMoney.minor(Decimal(string: "1.5")!, "JPY") == nil)  // swiftlint:disable:this force_unwrapping
        #expect(LedgerMoney.minor(Decimal(string: "1.234")!, "BHD") == 1234)  // swiftlint:disable:this force_unwrapping
        #expect(LedgerMoney.minor(0, "EUR") == nil && LedgerMoney.minor(-1, "EUR") == nil)
        #expect(LedgerMoney.decimal(1234, "EUR") == Decimal(string: "12.34"))
    }

    @Test("a ledger root draws its card; expenses and settlements go out as updates")
    func ledgerSends() async throws {
        let ledger = TimelineItem(id: TimelineItemID("G"), content: .event(TimelineEvent(
            eventID: try EventID("$G"), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-60), isOwn: false,
            kind: .text("💰 Shared expenses: Trip (EUR)", isEdited: false),
            interactive: InteractiveEnvelope(role: .root, kind: .ledger, version: 1, data: try JSONEncoder().encode(LedgerModule.Root(title: "Trip", currency: "EUR"))))))
        let port = FakeTimelinePort()
        port.addRoom(room, items: [ledger, try text("t1")])
        let model = await open(port, until: "t1")
        let me = try UserID("@me:x.org")
        model.interactive.ownUserID = me
        #expect(model.buildRows([ledger])[0].showsInteractiveCard)
        let root = try EventID("$G")
        #expect(await model.interactive.addExpense(payer: me, amountMinor: 4200, description: "Dinner",
                                                   split: .equal(between: [me.rawValue, ann.rawValue]), to: root))
        #expect(await model.interactive.settle(from: me, to: ann, amountMinor: 100, in: root))
        #expect(port.sentInteractive(in: room).map(\.role) == [.update, .update])
        #expect(model.interactive.pending[root]?.map(\.op) == ["expense.add", "settle.add"])
        #expect(await model.interactive.createLedger(title: "Flat", currency: "eur"))
        #expect(port.sentInteractive(in: room).last?.body == "💰 Shared expenses: Flat (EUR)")
        await model.stop()
    }

    @Test("open detail sheets live on the interactive model so timeline updates never dismiss them")
    func detailSheetSurvivesTimelineUpdates() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try list("L"), try text("t1")])
        let model = await open(port, until: "t1")
        let root = try EventID("$L")
        model.interactive.activeSheet = .list(root)
        #expect(model.interactive.activeSheet?.id == "list:$L")

        await model.interactive.addItem("Passports", to: root)
        try port.emit(.append([try text("t2")]), in: room)
        for _ in 0..<200_000 where model.lastRowID != "t2" { await Task.yield() }

        #expect(model.interactive.activeSheet == .list(root))
        model.interactive.activeSheet = .ledger(root)
        #expect(model.interactive.activeSheet?.id == "ledger:$L")
        await model.stop()
    }

    @Test("a due date shows at once as being saved; one that couldn't be sent goes back and offers Retry")
    func dueDatePending() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try list("L"), try text("t1")])
        let model = await open(port, until: "t1")
        let root = try EventID("$L"), day = try #require(DueDay(wire: "2027-01-02"))
        guard case .list(let state) = model.interactiveObject(root), let item = state.items.first else { Issue.record("no list"); return }
        #expect(model.interactive.shownDue(item, in: root).day == nil)

        await model.interactive.setDue(day, of: item, in: root)
        #expect(model.interactive.shownDue(item, in: root) == (day, true))

        port.failNextInteractive(in: room, with: .network(retryable: true))
        let other = state.items[1]
        await model.interactive.setDue(day, of: other, in: root)
        #expect(model.interactive.shownDue(other, in: root) == (nil, false))
        let failed = try #require(model.interactive.pending[root]?.first { $0.failure != nil })
        await model.interactive.retry(failed)
        #expect(model.interactive.shownDue(other, in: root) == (day, true))
        await model.stop()
    }

    @Test("an own sending Halo Emoji shows its effect emblem instead of fallback text and keeps it once confirmed")
    func pendingEffectLocalEchoShowsCard() async throws {
        let root = EffectModule.Root(effect: .fireworkBurst, seed: 77)
        let envelope = InteractiveEnvelope(
            role: .root,
            kind: .effect,
            version: 1,
            data: try JSONEncoder().encode(root)
        )
        let me = try UserID("@me:x.org")
        let sendingItem = TimelineItem(id: TimelineItemID("local-effect"), content: .event(TimelineEvent(
            eventID: nil,
            sender: me,
            senderName: "Me",
            timestamp: Self.now,
            isOwn: true,
            kind: .text("🎆 sent fireworks", isEdited: false),
            sendState: .sending,
            localID: "txn-1",
            interactive: envelope
        )))
        let confirmedItem = TimelineItem(id: TimelineItemID("local-effect"), content: .event(TimelineEvent(
            eventID: try EventID("$confirmed"),
            sender: me,
            senderName: "Me",
            timestamp: Self.now,
            isOwn: true,
            kind: .text("🎆 sent fireworks", isEdited: false),
            sendState: .sent,
            localID: nil,
            interactive: envelope
        )))

        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room), now: { Self.now })
        let sendingRow = try #require(model.buildRows([sendingItem]).first)
        #expect(sendingRow.interactive == .effect(root))
        #expect(sendingRow.showsInteractiveCard)
        #expect(!sendingRow.showsText)
        #expect(sendingRow.delivery == .sending)

        let confirmedRow = try #require(model.buildRows([confirmedItem]).first)
        #expect(confirmedRow.interactive == .effect(root))
        #expect(confirmedRow.showsInteractiveCard)
        #expect(!confirmedRow.showsText)
        #expect(confirmedRow.delivery == .sent)
        #expect(confirmedRow.status == nil)
    }
}
