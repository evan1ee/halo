import HaloDomain
import HaloFoundation
import Testing

@Suite("A room's addresses")
struct RoomAddressesTests {
    private func alias(_ name: String) throws -> RoomAlias { try RoomAlias("#\(name):x.org") }

    @Test("the main one comes first, each address shows once, and one only the server knows is marked")
    func order() throws {
        let addresses = RoomAddresses(main: try alias("b"), others: [try alias("d"), try alias("b")], onOwnServer: [try alias("z"), try alias("d"), try alias("a"), try alias("b")])
        #expect(addresses.entries == [
            .init(alias: try alias("b"), isMain: true, isAnnounced: true), .init(alias: try alias("d"), isMain: false, isAnnounced: true),
            .init(alias: try alias("a"), isMain: false, isAnnounced: false), .init(alias: try alias("z"), isMain: false, isAnnounced: false),
        ])
        #expect(addresses.main == (try alias("b")))
        #expect(RoomAddresses(main: nil).entries.isEmpty)
    }

    @Test("a name or a whole address on the user's server is understood", arguments: ["team", " #team ", "#team:x.org:8448", "team:x.org:8448"])
    func typed(text: String) throws {
        #expect(try RoomAddresses.alias(typed: text, server: "x.org:8448").rawValue == "#team:x.org:8448")
    }

    @Test("what can't be an address is refused with a reason", arguments: [
        ("", "ADDRESS_INVALID"), ("#", "ADDRESS_INVALID"), ("my team", "ADDRESS_INVALID"), ("a#b", "ADDRESS_INVALID"), ("a\u{0}b", "ADDRESS_INVALID"),
        (String(repeating: "a", count: 260), "ADDRESS_INVALID"), ("team:other.org", "ADDRESS_OTHER_SERVER"), ("team:", "ADDRESS_OTHER_SERVER"),
    ])
    func refused(text: String, reason: String) {
        #expect(throws: HaloError.invalidInput(reason)) { try RoomAddresses.alias(typed: text, server: "x.org") }
    }
}
