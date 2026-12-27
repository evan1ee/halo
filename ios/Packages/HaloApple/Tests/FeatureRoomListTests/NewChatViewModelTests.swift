import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomList

@MainActor
@Suite("NewChatViewModel")
struct NewChatViewModelTests {
    private func user(_ id: String, _ name: String?) throws -> UserSummary { UserSummary(id: try UserID(id), displayName: name) }

    @Test("a fully typed Matrix ID is offered even when the directory doesn't list it")
    func typedID() async throws {
        let model = NewChatViewModel(port: FakeChatCreationPort(), onCreated: { _ in })
        model.query = "@zed:x.org"
        #expect(model.candidates.map(\.id.rawValue) == ["@zed:x.org"])
        model.query = "zed"
        #expect(model.typedUser == nil)
    }

    @Test("directory matches are listed; the typed ID is not repeated")
    func search() async throws {
        let ann = try user("@ann:x.org", "Ann")
        let model = NewChatViewModel(port: FakeChatCreationPort(directory: [ann, try user("@bob:x.org", "Bob")]), onCreated: { _ in })
        model.query = "@ann:x.org"
        await model.search()
        #expect(model.candidates == [ann])
    }

    @Test("'no one found' shows only once the search for the typed text has answered empty")
    func foundNobody() async throws {
        let model = NewChatViewModel(port: FakeChatCreationPort(directory: [try user("@ann:x.org", "Ann")]), onCreated: { _ in })
        #expect(!model.foundNobody && !model.isSearching)
        model.query = "nobody"
        #expect(model.isSearching && !model.foundNobody)
        await model.search()
        #expect(!model.isSearching && model.foundNobody)
        model.query = "@zed:x.org"
        await model.search()
        #expect(!model.foundNobody)
    }

    @Test("the signed-in user is never offered, whether found in the directory or typed in full")
    func ownUserHidden() async throws {
        let me = try user("@me:x.org", "Me")
        let model = NewChatViewModel(port: FakeChatCreationPort(directory: [me, try user("@meg:x.org", "Meg")]), ownUserID: me.id, onCreated: { _ in })
        model.query = "me"
        await model.search()
        #expect(model.candidates.map(\.id.rawValue) == ["@meg:x.org"])
        model.query = "@me:x.org"
        await model.search()
        #expect(model.candidates.isEmpty)
    }

    @Test("starting a chat opens the room; asking again for the same user gives the same room")
    func startChat() async throws {
        let ann = try user("@ann:x.org", "Ann")
        let port = FakeChatCreationPort()
        var opened: [RoomID] = []
        let model = NewChatViewModel(port: port, onCreated: { opened.append($0) })
        await model.startChat(with: ann)
        await model.startChat(with: ann)
        #expect(opened.count == 2 && opened[0] == opened[1])
    }

    @Test("a room needs a name; it invites the picked users; a failure is shown and nothing opens")
    func createRoom() async throws {
        let ann = try user("@ann:x.org", "Ann")
        let port = FakeChatCreationPort()
        var opened: [RoomID] = []
        let model = NewChatViewModel(port: port, onCreated: { opened.append($0) })
        #expect(!model.canCreateRoom)
        model.roomName = "  Book club "
        model.toggleInvite(ann)
        #expect(model.canCreateRoom)
        port.fail(with: .network(retryable: true))
        await model.createRoom()
        #expect(opened.isEmpty && model.errorText == "Can't reach the server. Check your connection and try again.")
        port.fail(with: nil)
        await model.createRoom()
        #expect(opened.count == 1 && model.errorText == nil)
        #expect(port.createdRooms.first?.name == "Book club" && port.createdRooms.first?.invite == [ann.id])
        model.toggleInvite(ann)
        #expect(model.invited.isEmpty)
    }

    @Test("a failed search shows the error without claiming nobody was found, and clearing the query resets state")
    func failedSearchAndClear() async throws {
        let port = FakeChatCreationPort(directory: [try user("@ann:x.org", "Ann")])
        let model = NewChatViewModel(port: port, onCreated: { _ in })
        model.query = "ann"
        await model.search()
        #expect(model.candidates.count == 1)

        port.fail(with: .network(retryable: true))
        model.query = "bob"
        await model.search()
        #expect(model.errorText == "Can't reach the server. Check your connection and try again.")
        #expect(!model.isSearching && !model.foundNobody && model.candidates.isEmpty)

        model.query = ""
        #expect(!model.isSearching && !model.foundNobody && model.candidates.isEmpty && model.errorText == nil)
    }

    @Test("openSavedMessages opens the same private saved room across repeated calls (M8)")
    func savedMessagesIdempotent() async {
        let port = FakeChatCreationPort()
        var opened: [RoomID] = []
        let model = NewChatViewModel(port: port, onCreated: { opened.append($0) })
        await model.openSavedMessages()
        await model.openSavedMessages()
        #expect(opened.count == 2 && opened[0] == opened[1] && model.errorText == nil)
    }

    @Test("joinRoom validates #alias:server and !id:server, opens the joined room, and reports failures (ROOM_MANAGEMENT FR-5)")
    func joinRoomByAliasOrID() async throws {
        let port = FakeChatCreationPort()
        var opened: [RoomID] = []
        let model = NewChatViewModel(port: port, onCreated: { opened.append($0) })

        // Invalid addresses are rejected before hitting the port.
        model.roomAddress = "general"
        #expect(!model.canJoinRoom)
        await model.joinRoom()
        #expect(opened.isEmpty && model.errorText != nil)

        model.roomAddress = " #halo:example.org "
        #expect(model.canJoinRoom)
        await model.joinRoom()
        #expect(opened.count == 1 && model.errorText == nil)
        #expect(port.joinedAddresses == ["#halo:example.org"])

        model.roomAddress = "!direct:example.org"
        await model.joinRoom()
        #expect(opened.last == (try RoomID("!direct:example.org")))

        port.fail(with: .forbidden)
        await model.joinRoom()
        #expect(model.errorText == "You can't do that on this server.")
    }
}

extension NewChatViewModelTests {
    @Test("before anything is typed the people already chatted with are listed; typing finds them first, without repeats")
    func peopleFirst() async throws {
        let ann = try user("@ann:x.org", "Ann"), annie = try user("@annie:x.org", "Annie"), me = try user("@me:x.org", "Me")
        let model = NewChatViewModel(port: FakeChatCreationPort(directory: [annie, ann], people: [ann, me]), ownUserID: me.id, onCreated: { _ in })
        await model.loadPeople()
        #expect(model.listed == [ann])
        model.query = "ann"
        #expect(model.listed == [ann], "a known person shows at once, before the server answers")
        await model.search()
        #expect(model.listed == [ann, annie])
    }

    @Test("people that can't be read leave the search working and show no error")
    func peopleFail() async throws {
        let port = FakeChatCreationPort(people: [try user("@ann:x.org", "Ann")])
        port.fail(with: .network(retryable: true))
        let model = NewChatViewModel(port: port, onCreated: { _ in })
        await model.loadPeople()
        #expect(model.listed.isEmpty && model.errorText == nil)
    }

    @Test("picking people survives a search, and a new page starts clean")
    func picking() async throws {
        let ann = try user("@ann:x.org", "Ann")
        let model = NewChatViewModel(port: FakeChatCreationPort(people: [ann]), onCreated: { _ in })
        await model.loadPeople()
        model.toggleInvite(ann)
        model.query = "zed"
        model.pageAppeared()
        #expect(model.isQueryEmpty && model.isPicked(ann) && model.invited == [ann])
    }

    @Test("room creation toggles visibility, encryption defaults, and validates optional public local alias")
    func publicRoomCreationOptions() async throws {
        let port = FakeChatCreationPort()
        var opened: [RoomID] = []
        let model = NewChatViewModel(port: port, ownUserID: try UserID("@me:x.org"), onCreated: { opened.append($0) })
        #expect(model.roomVisibility == .privateRoom && model.roomIsEncrypted)

        model.selectRoomVisibility(.publicRoom)
        #expect(model.roomVisibility == .publicRoom && !model.roomIsEncrypted)

        model.roomName = "Town Square"
        model.roomLocalAlias = "bad:alias"
        #expect(!model.isLocalAliasValid && !model.canCreateRoom)
        await model.createRoom()
        #expect(opened.isEmpty && model.errorText != nil)

        model.roomLocalAlias = "#town-square"
        model.roomIsEncrypted = true
        #expect(model.isLocalAliasValid && model.canCreateRoom)
        await model.createRoom()
        #expect(opened.count == 1)
        #expect(port.createdRoomOptions.last == RoomCreationOptions(
            name: "Town Square", invite: [], visibility: .publicRoom, isEncrypted: true, localAlias: "town-square"
        ))

        model.selectRoomVisibility(.privateRoom)
        #expect(model.roomIsEncrypted && model.roomLocalAlias.isEmpty)
    }
}
