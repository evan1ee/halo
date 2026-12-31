import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
#if canImport(UIKit)
import HaloDesignSystem
import UIKit
#endif
@testable import FeatureRoomList

@MainActor
private func makeReadState(
    rooms: RoomListCoordinator, records: FakeNotificationRecords = FakeNotificationRecords(),
    badge: FakeBadgePort = FakeBadgePort(), receipts: ReadReceiptCoordinator? = nil
) async -> ReadStateCoordinator {
    let readState = ReadStateCoordinator(rooms: rooms, records: records, port: badge, receipts: receipts)
    await readState.begin()
    return readState
}

private func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<200_000 {
        if await condition() { return true }
        await Task.yield()
    }
    return false
}

@MainActor
@Suite("RoomListViewModel")
struct RoomListViewModelTests {
    private func summary(_ id: String, _ name: String?) throws -> RoomSummary {
        RoomSummary(id: try RoomID(id), name: name, isDirect: false, isEncrypted: false, membership: .joined)
    }

    @Test("shows the room count and names once the list is loaded, and unnamed rooms get a label")
    func loaded() async throws {
        let port = FakeRoomListPort(rooms: [try summary("!a:x.org", "General"), try summary("!b:x.org", nil)])
        let coordinator = RoomListCoordinator(port: port)
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status {
                await model.listChanged(status)
                break
            }
        }
        #expect(model.content == .loaded(count: 2, rows: [
            .init(id: try RoomID("!a:x.org"), name: "General"), .init(id: try RoomID("!b:x.org"), name: "Unnamed room"),
        ]))
    }

    @Test("a failed list shows a message, retry restarts the coordinator, and an idle list shows nothing")
    func failures() async {
        let rooms = RoomListCoordinator(port: FakeRoomListPort())
        let readState = await makeReadState(rooms: rooms)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: rooms, readState: readState)
        await model.listChanged(.failed(.internal(code: "X")))
        #expect(model.content == .failed("The room list couldn't be loaded."))
        await model.retry()
        #expect(await rooms.status != .idle)
        await model.listChanged(.idle)
        #expect(model.content == .idle)
    }

    @Test("unread rooms show their count, and reading one here clears it")
    func unreadIndicator() async throws {
        let id = try RoomID("!a:x.org")
        let unread = RoomSummary(
            id: id, name: "A", isDirect: false, isEncrypted: false, membership: .joined,
            read: RoomReadCounts(mode: .allMessages, server: ServerCounts(notification: 2, highlight: 0), sdk: .zero, isMarkedUnread: false),
            latestEvent: LatestEventRef(timestamp: Date(timeIntervalSince1970: 100), senderIsSelf: false))
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [unread]))
        let receipts = ReadReceiptCoordinator(port: FakeReadMarkerPort())
        let readState = await makeReadState(rooms: coordinator, receipts: receipts)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, receipts: receipts)
        await coordinator.start()
        #expect(await eventually { await readState.roomStates[id]?.display == .count(2) })
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.content == .loaded(count: 1, rows: [.init(id: id, name: "A", display: .count(2), hasUnread: true, lastActivity: Date(timeIntervalSince1970: 100))]))
        await receipts.reportSeen(room: id, event: try EventID("$e"), timestamp: Date(timeIntervalSince1970: 100))
        #expect(await eventually { await readState.roomStates[id]?.display == DisplayCount.none })
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.content == .loaded(count: 1, rows: [.init(id: id, name: "A", lastActivity: Date(timeIntervalSince1970: 100))]))
    }

    @Test("a change of unread counts with the same number of rooms refreshes the rows (sync updates arrive as .set)")
    func countsChangeRefreshesRows() async throws {
        let id = try RoomID("!a:x.org")
        func room(_ n: Int) -> RoomSummary {
            RoomSummary(
                id: id, name: "A", isDirect: false, isEncrypted: false, membership: .joined,
                read: RoomReadCounts(mode: .allMessages, server: ServerCounts(notification: n, highlight: 0), sdk: .zero, isMarkedUnread: false),
                latestEvent: LatestEventRef(timestamp: Date(timeIntervalSince1970: 100), senderIsSelf: false))
        }
        let port = FakeRoomListPort(rooms: [room(0)])
        let coordinator = RoomListCoordinator(port: port)
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState)
        await model.start()
        for _ in 0..<50_000 { await Task.yield() }  // the signed-out fake session has stopped the (idle) list by now
        await coordinator.start()
        for _ in 0..<200_000 { if case .loaded = model.content { break }; await Task.yield() }
        try port.emit(.set(index: 0, room(3)))
        for _ in 0..<200_000 { if model.content == .loaded(count: 1, rows: [.init(id: id, name: "A", display: .count(3), hasUnread: true, lastActivity: Date(timeIntervalSince1970: 100))]) { break }; await Task.yield() }
        #expect(model.content == .loaded(count: 1, rows: [.init(id: id, name: "A", display: .count(3), hasUnread: true, lastActivity: Date(timeIntervalSince1970: 100))]))
    }

    @Test("PS31 (R-05): room list and badge always agree across generated inputs, including push-only notification records")
    func roomListAndBadgeAlwaysAgree() async throws {
        var rng = SeededRandomNumberGenerator(seed: 31)
        let modes: [NotificationMode] = [.allMessages, .mentionsAndKeywords, .mute]
        let port = FakeRoomListPort()
        let coordinator = RoomListCoordinator(port: port)
        let records = FakeNotificationRecords()
        let badgePort = FakeBadgePort()
        let receipts = ReadReceiptCoordinator(port: FakeReadMarkerPort())
        let readState = await makeReadState(rooms: coordinator, records: records, badge: badgePort, receipts: receipts)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, receipts: receipts)
        await coordinator.start()

        for trial in 0..<100 {
            records.clearAll()
            let count = Int.random(in: 1...6, using: &rng)
            var summaries: [RoomSummary] = []
            for i in 0..<count {
                let id = try RoomID("!r\(trial)_\(i):x.org")
                let encrypted = Bool.random(using: &rng)
                let mode = modes.randomElement(using: &rng)!
                let membership: Membership = Int.random(in: 0..<6, using: &rng) == 0 ? .invited : .joined
                let serverNotify = Int.random(in: 0...2, using: &rng)
                let serverHighlight = Int.random(in: 0...serverNotify, using: &rng)
                let sdkMsg = Int.random(in: 0...2, using: &rng)
                let sdkNotify = Int.random(in: 0...sdkMsg, using: &rng)
                let sdkMention = Int.random(in: 0...sdkNotify, using: &rng)
                let latest: LatestEventRef? = Bool.random(using: &rng)
                    ? LatestEventRef(timestamp: Date(timeIntervalSince1970: Double(Int.random(in: 10...100, using: &rng))), senderIsSelf: Bool.random(using: &rng))
                    : nil
                summaries.append(RoomSummary(
                    id: id, name: "R\(i)", isDirect: false, isEncrypted: encrypted, membership: membership,
                    read: RoomReadCounts(
                        mode: mode,
                        server: ServerCounts(notification: serverNotify, highlight: serverHighlight),
                        sdk: SDKCounts(unreadMessages: sdkMsg, unreadNotifications: sdkNotify, unreadMentions: sdkMention),
                        isMarkedUnread: Int.random(in: 0..<5, using: &rng) == 0),
                    latestEvent: latest))
                if Bool.random(using: &rng) {
                    records.add(NotificationRecord(
                        roomID: id, eventID: try EventID("$p\(trial)_\(i)"),
                        timestamp: Date(timeIntervalSince1970: Double(Int.random(in: 50...150, using: &rng))),
                        isMention: Bool.random(using: &rng)))
                }
            }
            try port.emit(.reset(summaries))
            port.emitSyncComplete(present: Set(summaries.map(\.id)))
            let expectedIDs = Set(summaries.map(\.id))
            #expect(await eventually { Set(await readState.roomStates.keys) == expectedIDs })
            await model.listChanged(.loaded(roomCount: summaries.count))

            guard case .loaded(_, let rows) = model.content else {
                Issue.record("trial \(trial): not loaded")
                return
            }
            let badgeCount = await readState.badge
            let states = await readState.roomStates
            let attentionRooms = await readState.attentionRooms
            let rowsWithIndicator = rows.filter { $0.display != .none }
            #expect(badgeCount == BadgeCalculator.badge(Array(states.values)), "seed 31 trial \(trial): badge \(badgeCount) disagrees with BadgeCalculator")
            #expect(attentionRooms == Set(rowsWithIndicator.map(\.id)), "seed 31 trial \(trial): attention rooms disagree with list rows")
        }
    }
}

@MainActor
@Suite("RoomListViewModel invitations")
struct RoomListInviteTests {
    @Test("an invited room is marked as an invitation; accepting and declining go to the port, a failure is shown")
    func invites() async throws {
        let id = try RoomID("!inv:x.org")
        let invited = RoomSummary(id: id, name: "Book club", isDirect: false, isEncrypted: false, membership: .invited, inviter: "Ann")
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [invited]))
        let readState = await makeReadState(rooms: coordinator)
        let port = FakeRoomPort(details: RoomDetails(id: id, name: nil, topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 0, notificationMode: .allMessages))
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, actions: port)
        await coordinator.start()
        #expect(await eventually { await readState.roomStates[id]?.display == .dot })
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.content == .loaded(count: 1, rows: [.init(id: id, name: "Book club", display: .dot, hasUnread: true, isInvite: true, inviter: "Ann")]))
        await model.previewInvite(id)
        #expect(model.invitePreviews[id]?.memberCount == 3 && model.actionError == nil)
        port.fail(with: .notFound)
        await model.previewInvite(id)
        #expect(model.actionError == "The invitation's details couldn't be loaded.")
        port.fail(with: nil)
        await model.acceptInvite(id)
        #expect(port.acceptedInvites == [id] && model.actionError == nil)
        await model.declineInvite(id)
        #expect(port.declinedInvites == [id])
        // A double tap on the same action does it once (AC-REL-4).
        async let one: Void = model.acceptInvite(id)
        async let two: Void = model.acceptInvite(id)
        _ = await (one, two)
        #expect(port.acceptedInvites == [id, id], "two taps, one more accept")
        port.fail(with: .notFound)
        await model.acceptInvite(id)
        #expect(model.actionError != nil)
        model.dismissActionError()
        #expect(model.actionError == nil)
    }
}

@MainActor
@Suite("RoomListViewModel filters and swipes")
struct RoomListFilterTests {
    private func summary(_ id: String, name: String, direct: Bool = false, membership: Membership = .joined, favourite: Bool = false, muted: Bool = false) throws -> RoomSummary {
        let counts = RoomReadCounts(mode: muted ? .mute : .allMessages, server: .zero, sdk: .zero, isMarkedUnread: false)
        return RoomSummary(id: try RoomID(id), name: name, isDirect: direct, isEncrypted: false, membership: membership, read: counts, isFavourite: favourite)
    }

    private func loaded(_ rooms: [RoomSummary], actions: FakeRoomPort? = nil) async throws -> RoomListViewModel {
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: rooms))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, actions: actions)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        return model
    }

    private func names(_ model: RoomListViewModel) -> [String] {
        guard case .loaded(_, let rows) = model.content else { return [] }
        return rows.map(\.name)
    }

    @Test("each filter keeps its rooms: people, rooms, favourites, invites")
    func filters() async throws {
        let model = try await loaded([
            try summary("!a:x.org", name: "Ann", direct: true), try summary("!b:x.org", name: "Book club", favourite: true),
            try summary("!c:x.org", name: "Invite", membership: .invited), try summary("!d:x.org", name: "Dev", favourite: true, muted: true),
        ])
        #expect(names(model).count == 4)
        model.filter = .people
        await model.listChanged(.loaded(roomCount: 4))
        #expect(names(model) == ["Ann"])
        model.filter = .rooms
        await model.listChanged(.loaded(roomCount: 4))
        #expect(names(model) == ["Book club", "Dev"])
        model.filter = .favourites
        await model.listChanged(.loaded(roomCount: 4))
        #expect(names(model) == ["Book club", "Dev"])
        model.filter = .invites
        await model.listChanged(.loaded(roomCount: 4))
        #expect(names(model) == ["Invite"])
        guard case .loaded(let count, _) = model.content else { Issue.record("not loaded"); return }
        #expect(count == 1)
    }

    @Test("favourite and mute swipes go to the port; a muted room is unmuted by the second swipe")
    func swipes() async throws {
        let id = try RoomID("!d:x.org")
        let port = FakeRoomPort(details: RoomDetails(id: id, name: nil, topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 0, notificationMode: .allMessages))
        let model = try await loaded([try summary("!d:x.org", name: "Dev", favourite: true, muted: true)], actions: port)
        guard case .loaded(_, let rows) = model.content, let row = rows.first else { Issue.record("no row"); return }
        #expect(row.isFavourite && row.isMuted)
        await model.toggleFavourite(row)
        await model.toggleMute(row)
        #expect(port.favouriteChanges.map(\.on) == [false])
        #expect(port.modeChanges == [.allMessages])
    }
}

@MainActor
@Suite("RoomListViewModel unsent status")
struct RoomListUnsentStatusTests {
    private let ann = try! UserID("@ann:x.org")
    private let bob = try! UserID("@bob:x.org")
    private let room = try! RoomID("!a:x.org")

    private func makeModel(rooms: [RoomSummary] = [], drafts: DraftCoordinator? = nil) async -> RoomListViewModel {
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: rooms))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, drafts: drafts)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        return model
    }

    private func summary(_ id: String, at time: Double, _ state: SendState = .sent, unread: Int = 0) throws -> RoomSummary {
        RoomSummary(
            id: try RoomID(id), name: id, isDirect: true, isEncrypted: false, membership: .joined,
            read: RoomReadCounts(mode: .allMessages, server: ServerCounts(notification: unread, highlight: 0), sdk: .zero, isMarkedUnread: false),
            latestEvent: LatestEventRef(timestamp: Date(timeIntervalSince1970: time), senderIsSelf: unread == 0),
            preview: LatestMessagePreview(text: "see you", senderName: nil, isOwn: true, sendState: state))
    }

    private func rows(_ model: RoomListViewModel) -> [RoomListViewModel.Row] {
        guard case .loaded(_, let rows) = model.content else { return [] }
        return rows
    }

    @Test("a queued message says Sending…, and Waiting to send while offline; a permanent failure says Not sent either way")
    func sendStates() async throws {
        let model = await makeModel(rooms: [try summary("!a:x.org", at: 3, .sending), try summary("!b:x.org", at: 2, .failed(recoverable: false)), try summary("!c:x.org", at: 1)])
        let rows = rows(model)
        #expect(rows.map { model.status($0)?.status } == [.sending, .notSent, nil])
        #expect(model.status(rows[0])?.text == "see you", "without \"You:\", which the status already says")
        for offline in [ConnectionState.offline(.noNetwork), .offline(.serverUnreachable)] {
            model.connectionChanged(offline)
            #expect(rows.map { model.status($0)?.status } == [.waitingToSend, .notSent, nil])
        }
        model.connectionChanged(.connected)
        #expect(model.status(rows[0])?.status == .sending)
    }

    @Test("a draft shows only in a chat with nothing unread, and changes neither order, counts nor unread state")
    func draftLeavesTheListAlone() async throws {
        let model = await makeModel(rooms: [try summary("!a:x.org", at: 3), try summary("!b:x.org", at: 2, unread: 2), try summary("!c:x.org", at: 1)])
        model.sessionStateObserved(.ready(ann))
        let before = model.content, hadUnread = model.hasUnreadChats
        let ids = try ["!b:x.org", "!c:x.org"].map { try RoomID($0) }
        model.draftsChanged(.init(account: ann, drafts: [ids[0]: "to unread", ids[1]: "to last"]))
        #expect(model.content == before && model.hasUnreadChats == hadUnread)
        let rows = rows(model)
        #expect(rows.map(\.id.rawValue) == ["!a:x.org", "!b:x.org", "!c:x.org"])
        #expect(rows.map { model.status($0)?.status } == [nil, nil, .draft("to last")])
        #expect(model.status(rows[2])?.text == "to last")
    }

    @Test("one account's drafts never show in another's rows, also when their snapshot arrives late")
    func draftsStayInTheirAccount() async throws {
        let model = await makeModel(rooms: [try summary("!a:x.org", at: 1)])
        let row = try #require(rows(model).first)
        let annsDrafts = DraftCoordinator.Snapshot(account: ann, drafts: [room: "Ann's"])
        model.draftsChanged(annsDrafts)
        #expect(model.status(row)?.status == nil, "no account is signed in")
        model.sessionStateObserved(.ready(ann))
        #expect(model.status(row)?.status == .draft("Ann's"))
        model.sessionStateObserved(.signedOut(failure: nil))
        #expect(model.status(row)?.status == nil)
        model.sessionStateObserved(.ready(bob))
        model.draftsChanged(annsDrafts)
        #expect(model.status(row)?.status == nil)
        model.draftsChanged(.init(account: bob, drafts: [room: "Bob's"]))
        #expect(model.status(row)?.status == .draft("Bob's"))
    }

    @Test("typing in a chat reaches its row while the list is open")
    func followsTheCoordinator() async throws {
        let drafts = DraftCoordinator()
        await drafts.attach(FakeDrafts([room: "stored"]), account: ann)
        let model = await makeModel(rooms: [try summary("!a:x.org", at: 1)], drafts: drafts)
        let row = try #require(rows(model).first)
        await model.start()
        for _ in 0..<50_000 { await Task.yield() }  // the signed-out fake session has been observed by now
        model.sessionStateObserved(.ready(ann))
        #expect(model.status(row)?.status == .draft("stored"))
        await drafts.save("stored and more", for: room)
        for _ in 0..<200_000 where model.status(row)?.status != .draft("stored and more") { await Task.yield() }
        #expect(model.status(row)?.status == .draft("stored and more"))
        await drafts.save("", for: room)
        for _ in 0..<200_000 where model.status(row)?.status != nil { await Task.yield() }
        #expect(model.status(row)?.status == nil)
    }
}

@MainActor
@Suite("RoomListViewModel previews")
struct RoomListPreviewTests {
    @Test("a voice message's row shows its words once they are known, marked as spoken")
    func voicePreview() async throws {
        let coordinator = RoomListCoordinator(port: FakeRoomListPort())
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: await makeReadState(rooms: coordinator))
        let preview = LatestMessagePreview(text: "Voice message", senderName: nil, isOwn: true, voice: VoiceAudioKey(size: 9, duration: 2))
        let row = RoomListViewModel.Row(id: try RoomID("!a:x.org"), name: "Ann", preview: preview.line(isDirect: true), voicePreview: preview, isDirect: true)
        #expect(model.previewLine(row) == "You: Voice message")
        model.spokenWords = { audio, room in audio.size == 9 && room == row.id ? "Dinner on Friday?" : nil }
        #expect(model.previewLine(row) == "You: 🎤 Dinner on Friday?")
    }

    @Test("a row shows the newest message as one line: the bare text in a direct chat, the sender's name in a group")
    func previewLines() async throws {
        let ann = RoomSummary(id: try RoomID("!a:x.org"), name: "Ann", isDirect: true, isEncrypted: false, membership: .joined, preview: LatestMessagePreview(text: "see you", senderName: "Ann", isOwn: false))
        let club = RoomSummary(id: try RoomID("!b:x.org"), name: "Club", isDirect: false, isEncrypted: false, membership: .joined, preview: LatestMessagePreview(text: "Photo", senderName: "Bob", isOwn: false))
        let quiet = RoomSummary(id: try RoomID("!c:x.org"), name: "Quiet", isDirect: false, isEncrypted: false, membership: .joined)
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [ann, club, quiet]))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        guard case .loaded(_, let rows) = model.content else { Issue.record("not loaded"); return }
        #expect(rows.map(\.preview) == ["see you", "Bob: Photo", nil])
    }

    @Test
    func avatarRowsAndData() async throws {
        let ref = MediaRef(token: "avatar-token")
        let ann = RoomSummary(id: try RoomID("!a:x.org"), name: "Ann", isDirect: true, isEncrypted: false, membership: .joined, avatar: ref)
        let quiet = RoomSummary(id: try RoomID("!c:x.org"), name: "Quiet", isDirect: false, isEncrypted: false, membership: .joined)
        let port = FakeMediaPort()
        port.add(ref, data: Data([1, 2, 3]))
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [ann, quiet]))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, media: MediaLoader(port: port))
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        guard case .loaded(_, let rows) = model.content else { Issue.record("not loaded"); return }
        #expect(rows.map(\.avatar) == [ref, nil])
        #expect(rows.map(\.inviter) == [nil, nil])
        #expect(await model.avatarData(ref) == Data([1, 2, 3]))
        #expect(await model.avatarData(MediaRef(token: "missing")) == nil)
    }
}

@MainActor
@Suite("RoomListViewModel warm-up and invitation previews")
struct RoomListWarmTests {
    private actor Calls {
        var requests: [[RoomID]] = []
        func add(_ rooms: [RoomID]) { requests.append(rooms) }
    }

    @Test("the top rooms are handed to warm once per change of the top, never invitations")
    func warmsTopOnce() async throws {
        let a = RoomSummary(id: try RoomID("!a:x.org"), name: "A", isDirect: false, isEncrypted: false, membership: .joined)
        let inv = RoomSummary(id: try RoomID("!i:x.org"), name: "I", isDirect: false, isEncrypted: false, membership: .invited)
        let port = FakeRoomListPort(rooms: [inv, a])
        let coordinator = RoomListCoordinator(port: port)
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState)
        let calls = Calls()
        model.warm = { await calls.add($0) }
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        await model.listChanged(.loaded(roomCount: 2))  // same top: no second request
        for _ in 0..<10_000 { if await !calls.requests.isEmpty { break }; await Task.yield() }
        for _ in 0..<1_000 { await Task.yield() }
        #expect(await calls.requests == [[a.id]])
    }

    @Test("a preview disappears once its room is no longer an invitation")
    func previewsPruned() async throws {
        let id = try RoomID("!inv:x.org")
        func summary(_ membership: Membership) -> RoomSummary {
            RoomSummary(id: id, name: "Club", isDirect: false, isEncrypted: false, membership: membership)
        }
        let listPort = FakeRoomListPort(rooms: [summary(.invited)])
        let coordinator = RoomListCoordinator(port: listPort)
        let readState = await makeReadState(rooms: coordinator)
        let actions = FakeRoomPort(details: RoomDetails(id: id, name: nil, topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 0, notificationMode: .allMessages))
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, actions: actions)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        await model.previewInvite(id)
        #expect(model.invitePreviews[id] != nil)
        try listPort.emit(.set(index: 0, summary(.joined)))
        for _ in 0..<200_000 {
            if await coordinator.rooms.first?.membership == .joined { break }
            await Task.yield()
        }
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.invitePreviews[id] == nil)
    }

    @Test("the sync notice follows the connection state: none while launching, connecting or connected (ROOM_LIST FR-7)")
    func syncNoticeMapping() {
        for quiet in [ConnectionState.initializing, .connecting, .connected] {
            #expect(RoomListViewModel.syncNotice(for: quiet) == nil)
        }
        #expect(RoomListViewModel.syncNotice(for: .reconnecting) == .init(title: "Reconnecting…", text: "Reconnecting…", icon: "arrow.triangle.2.circlepath", isWarning: false))
        #expect(
            RoomListViewModel.syncNotice(for: .offline(.noNetwork))
                == .init(title: "Offline", text: "Offline — waiting for network", icon: "wifi.slash", isWarning: true))
        #expect(
            RoomListViewModel.syncNotice(for: .offline(.serverUnreachable))
                == .init(title: "Can't reach server", text: "Can't reach the server — retrying", icon: "exclamationmark.icloud", isWarning: true))
    }

    @Test("the sync indicator appears with trouble that outlasted the grace and clears once connected")
    func syncIndicator() async {
        let session = SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain())
        let rooms = RoomListCoordinator(port: FakeRoomListPort())
        let readState = await makeReadState(rooms: rooms)
        let model = RoomListViewModel(session: session, rooms: rooms, readState: readState)
        #expect(model.syncNotice == nil)
        model.connectionChanged(.reconnecting)
        #expect(model.syncNotice?.text == "Reconnecting…")
        model.connectionChanged(.connected)
        #expect(model.syncNotice == nil)
    }

    @Test("room list pages large accounts in slices of pageSize and resets visibleLimit on filter change")
    func roomListPaging() async throws {
        var summaries: [RoomSummary] = []
        for i in 0..<5 {
            summaries.append(RoomSummary(
                id: try RoomID("!r\(i):x.org"), name: "Room \(i)",
                isDirect: i == 0, isEncrypted: false, membership: .joined))
        }
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: summaries))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, pageSize: 2)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        if case .loaded(let count, let rows) = model.content {
            #expect(count == 5 && rows.count == 2 && model.canShowMore)
        } else {
            Issue.record("expected loaded room list")
        }

        await model.showMore()
        if case .loaded(let count, let rows) = model.content {
            #expect(count == 5 && rows.count == 4 && model.canShowMore)
        }

        await model.showMore()
        if case .loaded(let count, let rows) = model.content {
            #expect(count == 5 && rows.count == 5 && !model.canShowMore)
        }

        model.filter = .rooms
        await model.listChanged(.loaded(roomCount: 5))
        if case .loaded(let count, let rows) = model.content {
            #expect(count == 4 && rows.count == 2 && model.canShowMore && model.visibleLimit == 2)
        }
        // Even with visibleLimit == 2 and filter == .rooms, roomName(for:) resolves all rooms in O(1) and matchingRows searches beyond the first page!
        #expect(model.roomName(for: try RoomID("!r4:x.org")) != nil)
        let beyondFirstPage = model.matchingRows(for: model.roomName(for: try RoomID("!r4:x.org")) ?? "")
        #expect(beyondFirstPage.contains { $0.id.rawValue == "!r4:x.org" })
    }
}

@Suite("RoomListViewModel Focus filter")
struct RoomListFocusTests {
    private func summary(_ id: String, name: String, direct: Bool = false, favourite: Bool = false) throws -> RoomSummary {
        RoomSummary(id: try RoomID(id), name: name, isDirect: direct, isEncrypted: false, membership: .joined, isFavourite: favourite)
    }

    @MainActor
    private func loaded() async throws -> RoomListViewModel {
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [
            try summary("!a:x.org", name: "Ann", direct: true), try summary("!b:x.org", name: "Book club", favourite: true),
        ]))
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()), rooms: coordinator, readState: readState)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        return model
    }

    @MainActor
    private func names(_ model: RoomListViewModel) -> [String] {
        guard case .loaded(_, let rows) = model.content else { return [] }
        return rows.map(\.name)
    }

    @Test("a Focus narrows the list without touching the person's own filter, and ending it restores the list")
    @MainActor
    func narrowsAndRestores() async throws {
        let model = try await loaded()
        model.filter = .favourites
        model.setFocus(.people)
        await model.listChanged(.loaded(roomCount: 2))
        #expect(model.effectiveFilter == .people && model.filter == .favourites)
        #expect(names(model) == ["Ann"])
        model.setFocus(nil)
        await model.listChanged(.loaded(roomCount: 2))
        #expect(model.effectiveFilter == .favourites)
        #expect(names(model) == ["Book club"])
    }

    @Test("Show all chats sets the Focus aside until the Focus changes")
    @MainActor
    func suspend() async throws {
        let model = try await loaded()
        model.setFocus(.people)
        #expect(model.isFocusFiltering)
        model.suspendFocusFilter()
        await model.listChanged(.loaded(roomCount: 2))
        #expect(!model.isFocusFiltering)
        #expect(names(model).count == 2)
        model.setFocus(.rooms)
        #expect(model.isFocusFiltering)
    }
}

@MainActor
@Suite("RoomListViewModel first paint")
struct RoomListFirstPaintTests {
    private func room(_ id: String, avatar: MediaRef? = nil) throws -> RoomSummary {
        RoomSummary(id: try RoomID(id), name: "Room", isDirect: false, isEncrypted: false, membership: .joined, avatar: avatar)
    }

    private struct Fixture {
        let model: RoomListViewModel
        let coordinator: RoomListCoordinator
        let port: FakeRoomListPort
    }

    private func fixture(
        rooms: [RoomSummary] = [], media: FakeMediaPort? = nil,
        launchCoverLimit: Duration = .seconds(60), avatarPrefetchLimit: Duration = .seconds(60)
    ) async -> Fixture {
        let port = FakeRoomListPort(rooms: rooms)
        let coordinator = RoomListCoordinator(port: port)
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState, media: media.map { MediaLoader(port: $0) },
            launchCoverLimit: launchCoverLimit, avatarPrefetchLimit: avatarPrefetchLimit)
        return Fixture(model: model, coordinator: coordinator, port: port)
    }

    private func loadedStatus(_ f: Fixture) async -> RoomListCoordinator.Status? {
        await f.coordinator.start()
        for await status in await f.coordinator.statuses() {
            if case .loaded = status { return status }
        }
        return nil
    }

    @Test("a direct chat without its own picture shows the other person's, and a new photo of theirs replaces it")
    func directChatShowsPersonPhoto() async throws {
        let own = MediaRef(token: "room-picture"), old = MediaRef(token: "old-photo"), new = MediaRef(token: "new-photo")
        func chat(_ id: String, _ membership: Membership = .joined, avatar: MediaRef? = nil, photo: MediaRef?) throws -> RoomSummary {
            RoomSummary(id: try RoomID(id), name: id, isDirect: true, isEncrypted: false, membership: membership, avatar: avatar, personPhoto: photo)
        }
        #expect(try chat("!own:x.org", avatar: own, photo: old).listAvatar == own)
        #expect(try chat("!invite:x.org", .invited, photo: old).listAvatar == nil, "a stranger's photo isn't loaded before the user accepts")
        #expect(try chat("!none:x.org", photo: nil).listAvatar == nil)

        let id = try RoomID("!dm:x.org")
        let f = await fixture(rooms: [try chat("!dm:x.org", photo: old)], media: nil)
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        #expect(f.model.allJoinedRows.map(\.avatar) == [old])
        #expect(f.model.roomAvatar(for: id) == old)

        // The same room with only the photo changed: the list follows it.
        let changes = await f.coordinator.summaryChanges()
        try f.port.emit(.set(index: 0, try chat("!dm:x.org", photo: new)))
        for await rooms in changes where rooms.first?.personPhoto == new { break }
        await f.model.summariesChanged()
        #expect(f.model.allJoinedRows.map(\.avatar) == [new])
    }

    @Test("rows that are shown stay while the list resubscribes")
    func loadedRowsSurviveLoading() async throws {
        let f = await fixture(rooms: [try room("!a:x.org")])
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        let shown = f.model.content
        guard case .loaded = shown else { Issue.record("not loaded"); return }
        await f.model.listChanged(.loading)
        #expect(f.model.content == shown)
    }

    @Test("an idle list (sign-out, account switch) clears the rows and the loader's cached bytes")
    func idleClears() async throws {
        let ref = MediaRef(token: "a")
        let media = FakeMediaPort()
        media.add(ref, data: Data([9]))
        let f = await fixture(rooms: [try room("!a:x.org", avatar: ref)], media: media)
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        #expect(f.model.cachedAvatar(ref) == Data([9]))
        #expect(f.model.hasFirstContent)
        await f.model.listChanged(.idle)
        #expect(f.model.content == .idle)
        #expect(f.model.cachedAvatar(ref) == nil)
        #expect(!f.model.hasFirstContent)
    }

    @Test("a fresh sign-in keeps loading, not 'no rooms', until the first sync response arrives")
    func freshSignInWaitsForSync() async throws {
        let f = await fixture()
        f.model.sessionStateObserved(.launching)
        f.model.sessionStateObserved(.signedOut(failure: nil))
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        #expect(f.model.content == .loading)
        #expect(!f.model.hasFirstContent)
        f.port.emitSyncComplete()
        for await snapshot in await f.coordinator.readSnapshots() where snapshot.present != nil {
            await f.model.snapshotChanged(snapshot)
            break
        }
        #expect(f.model.content == .loaded(count: 0, rows: []))
        #expect(f.model.hasFirstContent)
    }

    @Test("a restored launch shows an empty list at once")
    func restoredEmptyListShowsAtOnce() async throws {
        let f = await fixture()
        f.model.sessionStateObserved(.launching)
        f.model.sessionStateObserved(.restoring)
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        #expect(f.model.content == .loaded(count: 0, rows: []))
    }

    @Test("the launch cover holds from a restore until the first rows, and never on a fresh sign-in")
    func launchCover() async throws {
        let user = try UserID("@me:x.org")
        let f = await fixture(rooms: [try room("!a:x.org")])
        f.model.sessionStateObserved(.launching)
        f.model.sessionStateObserved(.restoring)
        #expect(f.model.holdsLaunchCover)
        f.model.sessionStateObserved(.ready(user))
        #expect(f.model.holdsLaunchCover)
        await f.model.listChanged(try #require(await loadedStatus(f)))
        #expect(!f.model.holdsLaunchCover)

        let fresh = await fixture()
        fresh.model.sessionStateObserved(.launching)
        fresh.model.sessionStateObserved(.signedOut(failure: nil))
        fresh.model.sessionStateObserved(.ready(user))
        #expect(!fresh.model.holdsLaunchCover)
    }

    @Test("the launch cover only bounds the wait: it lets go after its limit")
    func launchCoverExpires() async throws {
        let f = await fixture(launchCoverLimit: .zero)
        f.model.sessionStateObserved(.launching)
        #expect(f.model.holdsLaunchCover)
        f.model.sessionStateObserved(.ready(try UserID("@me:x.org")))
        #expect(!f.model.holdsLaunchCover)
    }

    @Test("the avatars of the first ten rows are in the cache when the first rows appear, and no more")
    func prefetchesTopAvatars() async throws {
        let media = FakeMediaPort()
        var rooms: [RoomSummary] = []
        var refs: [MediaRef] = []
        for index in 0..<12 {
            let ref = MediaRef(token: "t\(index)")
            media.add(ref, data: Data([UInt8(index)]))
            refs.append(ref)
            rooms.append(try room("!r\(index):x.org", avatar: ref))
        }
        let f = await fixture(rooms: rooms, media: media)
        let status = try #require(await loadedStatus(f))
        await f.model.listChanged(status)
        guard case .loaded = f.model.content else { Issue.record("not loaded"); return }
        for index in 0..<10 { #expect(f.model.cachedAvatar(refs[index]) == Data([UInt8(index)])) }
        #expect(f.model.cachedAvatar(refs[10]) == nil)
        #expect(f.model.cachedAvatar(refs[11]) == nil)
        #expect(media.thumbnailCalls == 10)
    }

    #if canImport(UIKit)
    @Test("the first rows' avatars are decoded at row size before the rows appear, so no row draws initials first")
    func prefetchDecodesTopAvatars() async throws {
        let png = try #require(UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }.pngData())
        let media = FakeMediaPort()
        let ref = MediaRef(token: "decoded")
        media.add(ref, data: png)
        let f = await fixture(rooms: [try room("!pic:x.org", avatar: ref)], media: media)
        let status = try #require(await loadedStatus(f))
        let pixels = AvatarCircle.imagePixelSize(size: RoomListViewModel.rowAvatarSize, showsOuterFrame: false)
        ImagePipeline.evictAll()
        await f.model.listChanged(status)
        guard case .loaded = f.model.content else { Issue.record("not loaded"); return }
        #expect(ImagePipeline.cached(png, maxPixel: pixels) != nil)
    }
    #endif
}

@MainActor
@Suite("RoomListViewModel header status and failures")
struct RoomListHeaderStatusTests {
    private struct Rig {
        let model: RoomListViewModel
        let port: FakeRoomPort
        let invite: RoomID
        let chat: RoomID
    }

    private func makeRig() async throws -> Rig {
        let invite = try RoomID("!inv:x.org")
        let chat = try RoomID("!chat:x.org")
        let coordinator = RoomListCoordinator(port: FakeRoomListPort(rooms: [
            RoomSummary(id: chat, name: "General", isDirect: false, isEncrypted: false, membership: .joined),
            RoomSummary(id: invite, name: "Design", isDirect: false, isEncrypted: false, membership: .invited, inviter: "Ann"),
        ]))
        let port = FakeRoomPort(details: RoomDetails(id: invite, name: nil, topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 0, notificationMode: .allMessages))
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: await makeReadState(rooms: coordinator), actions: port)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        return Rig(model: model, port: port, invite: invite, chat: chat)
    }

    @Test("no status when healthy with no focus or invitations")
    func emptyWhenHealthy() async {
        let rooms = RoomListCoordinator(port: FakeRoomListPort())
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: rooms, readState: await makeReadState(rooms: rooms))
        model.connectionChanged(.connected)
        #expect(model.headerStatus == nil && !model.headerHasDetails)
        // A connection status alone opens nothing.
        model.connectionChanged(.offline(.noNetwork))
        #expect(model.headerStatus?.kind == .connection(isWarning: true) && !model.headerHasDetails)
        #expect(model.headerStatus?.title == "Offline" && model.headerStatus?.spoken == "Offline — waiting for network")
    }

    @Test("connection comes before focus, focus before invitations; hidden invitations are still counted and reachable")
    func priority() async throws {
        let model = try await makeRig().model
        model.setFocus(.people)
        model.connectionChanged(.offline(.serverUnreachable))
        #expect(model.headerStatus?.kind == .connection(isWarning: true))
        #expect(model.headerStatus?.otherInvitations == 1 && model.headerHasDetails)
        model.connectionChanged(.reconnecting)
        #expect(model.headerStatus?.kind == .connection(isWarning: false))
        model.connectionChanged(.connected)
        #expect(model.headerStatus?.kind == .focus && model.headerStatus?.otherInvitations == 1)
        model.suspendFocusFilter()
        #expect(model.headerStatus?.kind == .invitations && model.headerStatus?.otherInvitations == 0)
        #expect(model.headerStatus?.title == "1 invitation")
    }

    @Test("the person's own filter shows in the header, and clearing it shows every chat again; a Focus comes first")
    func filterCapsule() async throws {
        let model = try await makeRig().model
        model.connectionChanged(.connected)
        model.filter = .people
        #expect(model.headerStatus?.kind == .filter && model.headerStatus?.title == "People")
        #expect(model.headerStatus?.spoken == "Showing only People" && model.headerStatus?.otherInvitations == 1)
        model.setFocus(.unread)
        #expect(model.headerStatus?.kind == .focus)
        model.showAllChats()
        #expect(model.headerStatus?.kind == .filter, "ending the Focus leaves the person's own filter")
        model.showAllChats()
        #expect(model.filter == .all && model.headerStatus?.kind == .invitations)
    }

    @Test("beside the sidebar's filter chips the capsule doesn't repeat the filter, and still tells of the rest")
    func filterChipsReplaceTheCapsule() async throws {
        let model = try await makeRig().model
        model.connectionChanged(.connected)
        model.filter = .unread
        #expect(model.headerStatus(filterShownInList: true)?.kind == .invitations)
        model.filter = .invites
        #expect(model.headerStatus(filterShownInList: true) == nil, "the invitations are the list itself")
        model.setFocus(.people)
        #expect(model.headerStatus(filterShownInList: true)?.kind == .focus, "no chip tells of a Focus")
        model.connectionChanged(.offline(.serverUnreachable))
        #expect(model.headerStatus(filterShownInList: true)?.kind == .connection(isWarning: true))
    }

    @Test("a failure names the action and the chat, stays out of the header, and Try again repeats the same change")
    func failureAndRetry() async throws {
        let rig = try await makeRig()
        guard case .loaded(_, let rows) = rig.model.content, let row = rows.first(where: { $0.id == rig.chat }) else { Issue.record("no row"); return }
        rig.port.fail(with: .notFound)
        await rig.model.toggleMute(row)
        #expect(rig.model.actionError == "Couldn't mute General.")
        #expect(rig.model.headerStatus?.kind == .invitations)
        let first = rig.model.actionFailure?.id
        await rig.model.retryFailedAction()
        #expect(rig.model.actionError == "Couldn't mute General.")
        #expect(rig.model.actionFailure?.id != first, "failing again is a new failure, so it is announced again")

        await rig.model.acceptInvite(rig.invite)
        #expect(rig.model.actionError == "Couldn't join Design.")
        #expect(rig.model.answeringInvites.isEmpty)
        rig.port.fail(with: nil)
        await rig.model.retryFailedAction()
        #expect(rig.model.actionFailure == nil && rig.port.acceptedInvites == [rig.invite])
    }

    @Test("signing out drops a failure, so its retry can't act on the next account")
    func signOutDropsFailure() async throws {
        let rig = try await makeRig()
        rig.port.fail(with: .notFound)
        await rig.model.declineInvite(rig.invite)
        #expect(rig.model.actionError == "Couldn't decline the invitation to Design.")
        await rig.model.listChanged(.idle)
        #expect(rig.model.actionFailure == nil)
    }

    @Test("a search by name finds an invited room")
    func searchFindsInvitation() async throws {
        let rig = try await makeRig()
        #expect(rig.model.matchingRows(for: "desi").map(\.id) == [rig.invite])
    }

    @Test("the collections row shows in All Chats only and can be hidden; a search finds each collection either way")
    func collectionsRow() throws {
        let all = RoomCollection.allCases
        #expect(RoomCollection.listed(all, query: "", filter: .all, showsRow: true) == (true, []))
        #expect(RoomCollection.listed(all, query: "", filter: .all, showsRow: true, inSpace: true) == (false, []))
        #expect(RoomCollection.listed(all, query: "", filter: .all, showsRow: false) == (false, []))
        #expect(RoomCollection.listed(all, query: "", filter: .unread, showsRow: true) == (false, []))
        #expect(RoomCollection.listed([], query: "", filter: .all, showsRow: true) == (false, []))
        #expect(RoomCollection.listed(all, query: "card", filter: .all, showsRow: false, inSpace: true) == (false, [.cards]))
        #expect(RoomCollection.listed(all, query: "services", filter: .all, showsRow: false) == (false, all))

        let invite = RoomListViewModel.Row(id: try RoomID("!inv:x.org"), name: "Invite", isInvite: true, lastActivity: Date(timeIntervalSince1970: 500))
        let fav = RoomListViewModel.Row(id: try RoomID("!fav:x.org"), name: "Fav", isFavourite: true, lastActivity: Date(timeIntervalSince1970: 100))
        let newer = RoomListViewModel.Row(id: try RoomID("!new:x.org"), name: "Newer", lastActivity: Date(timeIntervalSince1970: 400))
        let older = RoomListViewModel.Row(id: try RoomID("!old:x.org"), name: "Older", lastActivity: Date(timeIntervalSince1970: 200))
        let rows = [invite, fav, newer, older]

        #expect(
            RoomCollection.entries(rows: rows, showServices: false, servicesActivity: Date(timeIntervalSince1970: 999))
                .map(\.id) == ["room:!inv:x.org", "room:!fav:x.org", "room:!new:x.org", "room:!old:x.org"]
        )
        #expect(
            RoomCollection.entries(rows: rows, showServices: true, servicesActivity: Date(timeIntervalSince1970: 999))
                .map(\.id) == ["room:!inv:x.org", "room:!fav:x.org", "services", "room:!new:x.org", "room:!old:x.org"]
        )
        #expect(
            RoomCollection.entries(rows: rows, showServices: true, servicesActivity: Date(timeIntervalSince1970: 300))
                .map(\.id) == ["room:!inv:x.org", "room:!fav:x.org", "room:!new:x.org", "services", "room:!old:x.org"]
        )
        #expect(
            RoomCollection.entries(rows: rows, showServices: true, servicesActivity: nil, hasMoreRooms: false)
                .map(\.id) == ["room:!inv:x.org", "room:!fav:x.org", "room:!new:x.org", "room:!old:x.org", "services"]
        )
        #expect(
            RoomCollection.entries(rows: rows, showServices: true, servicesActivity: Date(timeIntervalSince1970: 100), hasMoreRooms: true)
                .map(\.id) == ["room:!inv:x.org", "room:!fav:x.org", "room:!new:x.org", "room:!old:x.org"]
        )
    }

    @Test("the collections row says how many cards wait, and nothing when none does")
    func waitingCardsNotice() {
        #expect(RoomCollection.waitingNotice(0) == nil)
        #expect(RoomCollection.waitingNotice(1) == "1 card waiting for you")
        #expect(RoomCollection.waitingNotice(2) == "2 cards waiting for you")
        #expect(RoomCollection.rowNotice(waitingCards: 0, dueToday: 0) == nil)
        #expect(RoomCollection.rowNotice(waitingCards: 1, dueToday: 3) == "3 things for today · 1 card waiting for you")
        #expect(RoomCollection.today.notice(waitingCards: 2, dueToday: 1) == "1 thing for today")
        #expect(RoomCollection.cards.notice(waitingCards: 0, dueToday: 1) == nil)
    }

    @Test("inviteRows persists across filters and clears when joined or list goes idle")
    func inviteRowsPersistenceAndPruning() async throws {
        let inviteID = try RoomID("!inv:x.org")
        func inviteSummary(_ membership: Membership) -> RoomSummary {
            RoomSummary(id: inviteID, name: "Book club", isDirect: false, isEncrypted: false, membership: membership)
        }
        let listPort = FakeRoomListPort(rooms: [inviteSummary(.invited)])
        let coordinator = RoomListCoordinator(port: listPort)
        let readState = await makeReadState(rooms: coordinator)
        let model = RoomListViewModel(
            session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()),
            rooms: coordinator, readState: readState)
        await coordinator.start()
        for await status in await coordinator.statuses() {
            if case .loaded = status { await model.listChanged(status); break }
        }
        #expect(model.inviteRows.map(\.id) == [inviteID])

        model.filter = .people
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.inviteRows.map(\.id) == [inviteID])

        model.filter = .rooms
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.inviteRows.map(\.id) == [inviteID])

        try listPort.emit(.set(index: 0, inviteSummary(.joined)))
        for _ in 0..<200_000 {
            if await coordinator.rooms.first?.membership == .joined { break }
            await Task.yield()
        }
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.inviteRows.isEmpty)
        #expect(model.headerStatus?.kind == .filter, "only the filter is left to tell; no invitation is")

        // Going idle also clears inviteRows.
        try listPort.emit(.set(index: 0, inviteSummary(.invited)))
        for _ in 0..<200_000 {
            if await coordinator.rooms.first?.membership == .invited { break }
            await Task.yield()
        }
        await model.listChanged(.loaded(roomCount: 1))
        #expect(model.inviteRows.count == 1)
        await model.listChanged(.idle)
        #expect(model.inviteRows.isEmpty)
    }
}
