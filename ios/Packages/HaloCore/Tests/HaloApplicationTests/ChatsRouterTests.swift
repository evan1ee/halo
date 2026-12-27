import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@Suite("ChatsRouter & PreferencesStore (M12, D85, TD-02)")
struct ChatsRouterTests {
    @Test("openRoom deduplicates consecutive pushes for the same room and updates focus when jumping to an event")
    func deduplicatesRoomsAndUpdatesFocus() throws {
        let roomA = try RoomID("!a:x.org")
        let roomB = try RoomID("!b:x.org")
        let ev1 = try EventID("$1")
        let ev2 = try EventID("$2")

        var router = ChatsRouter()
        router.openRoom(roomA)
        router.openRoom(roomA)
        #expect(router.path == [.room(roomA, focus: nil)])

        // Jumping to an event in the already-open room updates focus in place rather than pushing a duplicate.
        router.openRoom(roomA, focus: ev1)
        #expect(router.path == [.room(roomA, focus: ev1)])
        router.openRoom(roomA, focus: ev2)
        #expect(router.path == [.room(roomA, focus: ev2)])

        router.openRoom(roomB)
        #expect(router.path == [.room(roomA, focus: ev2), .room(roomB, focus: nil)])
    }

    @Test("push deduplicates Settings, Activity, StickerLibrary, and GlobalMediaGallery")
    func deduplicatesDestinations() {
        var router = ChatsRouter()
        router.push(.settings)
        router.push(.settings)
        #expect(router.path == [.settings])

        router.push(.stickerLibrary)
        router.push(.stickerLibrary)
        #expect(router.path == [.settings, .stickerLibrary])

        router.push(.globalMediaGallery)
        #expect(router.path == [.settings, .stickerLibrary, .globalMediaGallery])

        router.popToRoot()
        #expect(router.path.isEmpty)
    }

    @Test("the Today widget opens its page once, or goes back to it")
    func opensToday() throws {
        let room = ChatsRoute.room(try RoomID("!a:x.org"), focus: nil)
        var router = ChatsRouter()
        router.push(room)
        router.openToday()
        router.openToday()
        #expect(router.path == [room, .today])
        router.push(room)
        router.openToday()
        #expect(router.path == [room, .today])
    }

    @Test("State restoration round-trips through Data and prunes rooms no longer joined (NAVIGATION §4)")
    func stateRestorationAndPruning() throws {
        let joinedRoom = try RoomID("!joined:x.org")
        let leftRoom = try RoomID("!left:x.org")
        let rootEvent = try EventID("$root")

        var router = ChatsRouter()
        router.push(.settings)
        router.openRoom(leftRoom)
        router.openThread(room: leftRoom, rootEvent: rootEvent)
        router.openRoom(joinedRoom, focus: rootEvent)

        let data = try #require(router.encodePath())
        var restored = ChatsRouter()
        restored.restorePath(from: data)
        #expect(restored.path == router.path)

        restored.pruneInvalidRooms(joinedRoomIDs: [joinedRoom])
        #expect(restored.path == [.settings, .room(joinedRoom, focus: rootEvent)])

        restored.restorePath(from: Data("not-json".utf8))
        #expect(restored.path == [.settings, .room(joinedRoom, focus: rootEvent)])
    }

    @Test("PreferencesStore reads, persists, and updates live through PreferencesPort (TD-02)")
    @MainActor
    func preferencesStoreRoundTrip() {
        let fake = FakePreferencesPort(initial: PreferencesSnapshot(privateReceipts: true))
        let store = PreferencesStore(port: fake)

        #expect(store.privateReceipts == true)
        #expect(store.privacyBlur == true)

        store.appearance = .dark
        store.privacyBlur = false

        let saved = fake.load()
        #expect(saved.appearance == .dark)
        #expect(saved.privacyBlur == false)
    }

    @Test("Emoji recents: newest first, no duplicates, blanks ignored, at most 16, saved through the port (audit F-07)")
    @MainActor
    func recentEmoji() {
        let fake = FakePreferencesPort(initial: PreferencesSnapshot(recentEmoji: ["👍", "❤️"]))
        let store = PreferencesStore(port: fake)
        store.recordRecentEmoji(" ❤️ ")
        #expect(store.recentEmoji == ["❤️", "👍"])
        store.recordRecentEmoji("  ")
        #expect(store.recentEmoji == ["❤️", "👍"])
        for index in 0..<20 { store.recordRecentEmoji("e\(index)") }
        #expect(store.recentEmoji.count == PreferencesSnapshot.recentEmojiLimit)
        #expect(store.recentEmoji.first == "e19")
        #expect(fake.load().recentEmoji == store.recentEmoji)
    }

    @Test("Effect favourites and recents (D158): stars toggle, recents newest first and capped, sound and haptics on by default")
    @MainActor
    func effectPreferences() {
        let fake = FakePreferencesPort(initial: PreferencesSnapshot())
        let store = PreferencesStore(port: fake)
        #expect(store.effectSound && store.effectHaptics)
        store.setFavoriteEffect("snow", true)
        store.setFavoriteEffect("hug", true)
        store.setFavoriteEffect("snow", false)
        #expect(store.favoriteEffects == ["hug"])
        for index in 0..<10 { store.recordRecentEffect("e\(index)") }
        store.recordRecentEffect("e5")
        #expect(store.recentEffects.first == "e5" && store.recentEffects.count == PreferencesSnapshot.recentEffectLimit)
        #expect(Set(store.recentEffects).count == store.recentEffects.count)
        store.effectHaptics = false
        #expect(fake.load().effectHaptics == false && fake.load().favoriteEffects == ["hug"])
    }
}

@Suite("ChatsRouter on iPad (M16, D91)")
struct ChatsRouterSplitTests {
    private let roomA = try! RoomID("!a:x.org")
    private let roomB = try! RoomID("!b:x.org")

    @Test("opening another room replaces the detail instead of stacking, and a thread still stacks on its room")
    func roomsReplace() {
        var router = ChatsRouter(replacesDetail: true)
        router.openRoom(roomA)
        router.openRoom(roomB)
        #expect(router.path == [.room(roomB, focus: nil)])
        router.openThread(room: roomB, rootEvent: try! EventID("$t"))
        #expect(router.path.count == 2)
        router.openRoom(roomA)
        #expect(router.path == [.room(roomA, focus: nil)])
    }

    @Test("a top-level destination replaces a room; one opened from another destination stacks on it")
    func destinations() {
        var router = ChatsRouter(replacesDetail: true)
        router.openRoom(roomA)
        router.push(.settings)
        #expect(router.path == [.settings])
        router.push(.stickerLibrary)
        #expect(router.path == [.settings, .stickerLibrary])
        router.openRoom(roomB)
        #expect(router.path == [.room(roomB, focus: nil)])
    }

    @Test("the iPhone router still stacks")
    func phoneStacks() {
        var router = ChatsRouter()
        router.openRoom(roomA)
        router.openRoom(roomB)
        router.push(.settings)
        #expect(router.path.count == 3)
    }

    @Test("openRoomInfo pushes a deduplicated page, round-trips state restoration, and removeRoom/prune clear it")
    func roomInfoRouting() throws {
        let roomA = try RoomID("!a:x.org")
        let roomB = try RoomID("!b:x.org")

        var router = ChatsRouter()
        router.openRoom(roomA)
        router.openRoomInfo(roomA)
        router.openRoomInfo(roomA)
        #expect(router.path == [.room(roomA, focus: nil), .roomInfo(roomA)])

        let data = try #require(router.encodePath())
        var restored = ChatsRouter()
        restored.restorePath(from: data)
        #expect(restored.path == router.path)

        restored.pruneInvalidRooms(joinedRoomIDs: [roomB])
        #expect(restored.path.isEmpty)

        router.push(.settings)
        router.removeRoom(roomA)
        #expect(router.path == [.settings])
    }

    @Test("the thread list opens over Room info once, a thread over it, and both go with the room")
    func threadListRouting() throws {
        let room = try RoomID("!a:x.org"), thread = try EventID("$t")
        var router = ChatsRouter(path: [.room(room), .roomInfo(room)], replacesDetail: true)
        router.push(.roomThreads(room))
        router.push(.roomThreads(room))
        router.openThread(room: room, rootEvent: thread)
        #expect(router.path == [.room(room), .roomInfo(room), .roomThreads(room), .thread(room, rootEvent: thread)])

        var restored = ChatsRouter()
        restored.restorePath(from: router.encodePath())
        #expect(restored.path == router.path)
        restored.pruneInvalidRooms(joinedRoomIDs: [])
        #expect(restored.path.isEmpty)
        router.removeRoom(room)
        #expect(router.path.isEmpty)
    }

    @Test("room info docks as a third inspector column on regular-width iPad and pushes as a page elsewhere")
    func roomInfoPresentation() {
        #expect(RoomInfoPresentation.style(isPad: true, regularWidth: true) == .inspector)
        #expect(RoomInfoPresentation.style(isPad: true, regularWidth: false) == .page)
        #expect(RoomInfoPresentation.style(isPad: false, regularWidth: true) == .page)
        #expect(RoomInfoPresentation.style(isPad: false, regularWidth: false) == .page)
    }

    @Test("on iPad, openRoomInfo stacks over the same room and replaces a different room")
    func iPadRoomInfoRouting() {
        var router = ChatsRouter(replacesDetail: true)
        router.openRoom(roomA)
        router.openRoomInfo(roomA)
        #expect(router.path == [.room(roomA, focus: nil), .roomInfo(roomA)])
        router.openRoomInfo(roomB)
        #expect(router.path == [.roomInfo(roomB)])
    }

    @Test("Collections: a feature stacks on its page; on iPad the sidebar's row returns to the page instead of stacking a second")
    func collections() {
        var phone = ChatsRouter()
        phone.push(.collections)
        phone.push(.cards)
        #expect(phone.path == [.collections, .cards])
        var pad = ChatsRouter(path: [.collections, .cards], replacesDetail: true)
        pad.push(.collections)
        #expect(pad.path == [.collections])
    }

    @Test("DetailInspectorPolicy follows rooms for Room info, closes threads on room switch, and closes on non-room routes")
    func detailInspectorPolicy() throws {
        let rootEvent = try EventID("$root")
        #expect(DetailInspectorPolicy.updated(nil, for: [.room(roomA, focus: nil)]) == nil)
        #expect(DetailInspectorPolicy.updated(.roomInfo(roomA), for: [.room(roomB, focus: nil)]) == .roomInfo(roomB))
        #expect(DetailInspectorPolicy.updated(.roomInfo(roomA), for: [.settings]) == nil)
        #expect(DetailInspectorPolicy.updated(.roomInfo(roomA), for: []) == nil)

        let thread = DetailInspectorDestination.thread(room: roomA, rootEvent: rootEvent, focus: nil)
        #expect(DetailInspectorPolicy.updated(thread, for: [.room(roomA, focus: nil)]) == thread)
        #expect(DetailInspectorPolicy.updated(thread, for: [.room(roomB, focus: nil)]) == nil)
        #expect(DetailInspectorPolicy.updated(thread, for: [.collections]) == nil)
        #expect(thread.roomID == roomA)
    }

    @Test("RoomNavigationPolicy steps forward and backward and clamps cleanly at boundaries")
    func roomNavigationPolicy() {
        let ids = [roomA, roomB]
        #expect(RoomNavigationPolicy.adjacentRoom(in: [], current: nil, delta: 1) == nil)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: roomA, delta: 0) == nil)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: nil, delta: 1) == roomA)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: nil, delta: -1) == roomB)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: roomA, delta: 1) == roomB)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: roomB, delta: -1) == roomA)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: roomB, delta: 1) == nil)
        #expect(RoomNavigationPolicy.adjacentRoom(in: ids, current: roomA, delta: -1) == nil)
    }

    @Test("the dashboard is the info page on another tab: one page at a time, and it goes with its room")
    func dashboardTab() throws {
        let room = try RoomID("!a:x.org")
        var router = ChatsRouter(path: [.room(room)])
        router.openRoomInfo(room, dashboard: true)
        router.push(.roomDashboard(room))
        #expect(router.path == [.room(room), .roomDashboard(room)])
        router.openRoomInfo(room)
        #expect(router.path == [.room(room), .roomInfo(room)])
        router.closeRoomInfo(room)
        router.closeRoomInfo(room)
        #expect(router.path == [.room(room)])

        router.openRoomInfo(room, dashboard: true)
        let restored = router.encodePath()
        router.removeRoom(room)
        #expect(router.path.isEmpty)
        router.restorePath(from: restored)
        #expect(router.path == [.room(room), .roomDashboard(room)])
        router.pruneInvalidRooms(joinedRoomIDs: [])
        #expect(router.path.isEmpty)

        let other = try RoomID("!b:x.org")
        #expect(DetailInspectorPolicy.updated(.roomDashboard(room), for: [.room(other)]) == .roomDashboard(other))
    }
}
