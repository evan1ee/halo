import HaloDomain
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Wording of the earlier messages setting")
struct RoomHistoryAccessViewTests {
    @Test("in an encrypted chat no choice says that new members can read earlier messages")
    func encrypted() throws {
        let choices = RoomHistoryAccessView.choices(isEncrypted: true)
        #expect(choices.map(\.value) == RoomHistoryAccess.offered)
        let everything = try #require(choices.first { $0.value == .everything })
        #expect(everything.title != "All messages" && everything.detail.contains("can't read"))
        #expect(!choices.contains { $0.detail.contains("can read") })
        #expect(RoomHistoryAccessView.footer(isEncrypted: true).contains("can't read messages from before"))
        #expect(RoomHistoryAccessView.describe(.anyoneEvenOutside, isEncrypted: true).contains("can't read"))
    }

    @Test("in a chat without encryption the widest choice says that they can")
    func plain() {
        #expect(RoomHistoryAccessView.choices(isEncrypted: false).first?.detail.contains("can read") == true)
        #expect(!RoomHistoryAccessView.footer(isEncrypted: false).contains("encrypted"))
    }
}
