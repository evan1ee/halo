import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("Public rooms & room creation domain models")
struct PublicRoomsAndCreationTests {
    @Test("RoomCreationOptions.validatedLocalAlias normalizes valid aliases and rejects invalid input")
    func localAliasValidation() throws {
        #expect(try RoomCreationOptions.validatedLocalAlias(nil) == nil)
        #expect(try RoomCreationOptions.validatedLocalAlias("   ") == nil)
        #expect(try RoomCreationOptions.validatedLocalAlias("  halo-dev  ") == "halo-dev")
        #expect(try RoomCreationOptions.validatedLocalAlias("#halo-dev") == "halo-dev")
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) { try RoomCreationOptions.validatedLocalAlias("#") }
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) { try RoomCreationOptions.validatedLocalAlias("bad alias") }
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) { try RoomCreationOptions.validatedLocalAlias("bad:server") }
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) { try RoomCreationOptions.validatedLocalAlias("bad#hash") }
        #expect(throws: HaloError.invalidInput("ADDRESS_INVALID")) { try RoomCreationOptions.validatedLocalAlias("bad\u{0007}char") }
    }

    @Test("PublicRoomsQuery.validatedServer trims hostnames and rejects malformed values")
    func serverValidation() throws {
        #expect(try PublicRoomsQuery.validatedServer(nil) == nil)
        #expect(try PublicRoomsQuery.validatedServer("  ") == nil)
        #expect(try PublicRoomsQuery.validatedServer(" matrix.org ") == "matrix.org")
        #expect(try PublicRoomsQuery.validatedServer("hs.example:8448") == "hs.example:8448")
        #expect(throws: HaloError.invalidInput("SERVER_NAME")) { try PublicRoomsQuery.validatedServer("matrix.org/path") }
        #expect(throws: HaloError.invalidInput("SERVER_NAME")) { try PublicRoomsQuery.validatedServer("matrix.org?a=1") }
        #expect(throws: HaloError.invalidInput("SERVER_NAME")) { try PublicRoomsQuery.validatedServer("@user:matrix.org") }
        #expect(throws: HaloError.invalidInput("SERVER_NAME")) { try PublicRoomsQuery.validatedServer("my server") }
        #expect(throws: HaloError.invalidInput("SERVER_NAME")) { try PublicRoomsQuery.validatedServer("hs\nexample") }
    }

    @Test("PublicRoomSummary title and previewAddress fall back cleanly")
    func summaryFallbacks() throws {
        let id = try RoomID("!abc:example.org")
        let full = PublicRoomSummary(id: id, name: "General", canonicalAlias: "#general:example.org")
        #expect(full.title == "General" && full.previewAddress == "#general:example.org")

        let aliasOnly = PublicRoomSummary(id: id, canonicalAlias: "#general:example.org")
        #expect(aliasOnly.title == "#general:example.org" && aliasOnly.previewAddress == "#general:example.org")

        let bare = PublicRoomSummary(id: id)
        #expect(bare.title == id.rawValue && bare.previewAddress == id.rawValue)
    }

    @Test("RoomAdminState.canManageSettings reflects encryption and directory permissions")
    func adminStateFlags() {
        #expect(!RoomAdminState.none.canManageSettings)
        #expect(RoomAdminState(canEnableEncryption: true).canManageSettings)
        #expect(RoomAdminState(canChangeDirectoryListing: true).canManageSettings)
    }
}
