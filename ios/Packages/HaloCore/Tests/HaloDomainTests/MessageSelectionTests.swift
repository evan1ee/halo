import HaloDomain
import Testing

@Suite("Multi-select rules (MESSAGING FR-11, M20-16)")
struct MessageSelectionTests {
    @Test("own messages need the own-redaction level, other people's the other-redaction level")
    func deletability() {
        let moderator = RedactionPermissions(canRedactOwn: true, canRedactOther: true)
        #expect(moderator.allowsDeleting(isOwn: true) && moderator.allowsDeleting(isOwn: false))
        #expect(RedactionPermissions.ownOnly.allowsDeleting(isOwn: true))
        #expect(!RedactionPermissions.ownOnly.allowsDeleting(isOwn: false))
        let muted = RedactionPermissions(canRedactOwn: false, canRedactOther: false)
        #expect(!muted.allowsDeleting(isOwn: true))
    }

    @Test("a selection holds at most 50 messages")
    func limit() {
        #expect(MessageSelectionPolicy.limit == 50)
        #expect(MessageSelectionPolicy.canAdd(toCount: 49))
        #expect(!MessageSelectionPolicy.canAdd(toCount: 50))
    }
}
