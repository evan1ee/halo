import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// What unreadable messages say in the chat, and which of them has a button (ADR-0049).
@MainActor
@Suite("Unreadable messages")
struct UnreadableMessageRowTests {
    private let unverified = EncryptionStatus(verification: .unverified, recovery: .incomplete, backup: .off)
    private let verified = EncryptionStatus(verification: .verified, recovery: .enabled, backup: .on)

    private func model(encryption: EncryptionCoordinator? = nil, port: FakeTimelinePort = FakeTimelinePort()) throws -> TimelineViewModel {
        let room = try RoomID("!r:x.org")
        return TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), room: room,
            locale: Locale(identifier: "en_US"), timeZone: .gmt,
            dependencies: TimelineDependencies(
                ownUserID: nil, preferences: nil, customEffects: nil, linkPreviews: nil, sendsTypingNotices: { false }, makeReport: nil, forwarder: nil,
                loadForwardTargets: nil, reminders: nil, scheduling: nil, transcripts: nil, translations: nil, stickers: nil, emojiStatuses: nil,
                encryption: encryption))
    }

    private func item(_ id: String, _ kind: TimelineEventKind, own: Bool = false) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$\(id)"), sender: try UserID("@alice:x.org"), senderName: "Alice", timestamp: Date(timeIntervalSince1970: 0), isOwn: own, kind: kind)))
    }

    private func show(_ items: [TimelineItem], in model: TimelineViewModel) {
        model.apply(.live(.init(items: items, isPaginating: true, reachedStart: false, paginationError: nil)))
    }

    private func rows(_ model: TimelineViewModel) -> [TimelineRow] {
        if case .live(let rows, _, _, _) = model.content { rows } else { [] }
    }

    @Test("every kind has its own words; the reader's own message never speaks of another sender")
    func texts() {
        let kinds = UnreadableMessage.Kind.allCases
        for own in [false, true] {
            let texts = kinds.map { TimelineViewModel.text(for: $0, isOwn: own) }
            #expect(Set(texts).count == kinds.count && texts.allSatisfy { !$0.isEmpty })
        }
        for kind in [UnreadableMessage.Kind.onlyForVerifiedDevices, .keyNotShared, .senderDeviceUnconfirmed] {
            #expect(!TimelineViewModel.text(for: kind, isOwn: true).contains("sender"))
        }
        // No backup: a recovery key can't help, so it isn't mentioned.
        #expect(!TimelineViewModel.text(for: .notOnThisDevice, isOwn: false).contains("recovery key"))
    }

    @Test("open rows change with the encryption status; the other rows and the paging state are kept")
    func liveStatus() throws {
        let model = try model()
        show([try item("1", .undecryptable(.historyNeedsVerification)), try item("2", .undecryptable(.unknown)), try item("3", .text("hi", isEdited: false))], in: model)
        #expect(rows(model).map(\.unlockAction) == [.verifyDevice, nil, nil])
        #expect(rows(model)[1].unreadable?.kind == .waitingForKey)

        let mapped = model.rowsMapped
        model.noteEncryption(unverified)
        #expect(rows(model).map(\.unlockAction) == [.verifyDevice, .enterRecoveryKey, nil])
        #expect(rows(model)[1].text == "Your recovery key may unlock this message.")
        #expect(model.rowsMapped == mapped + 2, "the readable row isn't made again")
        #expect(model.entries.flatMap(\.rows) == rows(model))

        model.noteEncryption(verified)
        #expect(rows(model).allSatisfy { $0.unlockAction == nil })
        #expect(rows(model).prefix(2).map(\.unreadable?.kind) == [.waitingForKey, .waitingForKey])
        guard case .live(_, true, true, nil) = model.content else { Issue.record("the paging state changed"); return }
    }

    @Test("a run of unreadable messages has one button, on its newest; a readable message starts another run")
    func oneButtonPerRun() throws {
        let model = try model()
        model.noteEncryption(unverified)
        let locked = TimelineEventKind.undecryptable(.historyNeedsVerification)
        show([try item("1", locked), try item("2", .text("hi", isEdited: false)), try item("3", locked), try item("4", .redacted), try item("5", .otherState),
              try item("6", .undecryptable(.historyNotBackedUp)), try item("7", locked)], in: model)
        #expect(rows(model).map(\.unlockAction) == [.verifyDevice, nil, nil, nil, nil, nil, .verifyDevice])
        // The button moves to a newer message, although the older row comes from the cache.
        show([try item("6", locked), try item("7", locked), try item("8", locked)], in: model)
        #expect(rows(model).map(\.unlockAction) == [nil, nil, .verifyDevice])
    }

    @Test("an open chat follows the device from unverified to verified, and stops when it closes")
    func followsTheCoordinator() async throws {
        let sessions = FakeSessionPort()
        sessions.addServer("example.org", ServerDetails(
            homeserverURL: try #require(URL(string: "https://example.org")), supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        sessions.addAccount(.init(localpart: "alice", password: "pw"))
        let session = SessionCoordinator(port: sessions, keychain: InMemoryKeychain())
        await session.start()
        let encryption = EncryptionCoordinator(port: FakeEncryptionPort(recoveryKey: "right"), session: session)
        await encryption.begin()
        await session.discover(server: "example.org")
        await session.loginPassword(username: "alice", password: "pw")
        for await snapshot in await encryption.snapshots() where snapshot.status.needsRecovery { break }

        let model = try model(encryption: encryption)
        await model.start()
        #expect(model.encryptionStatus.needsRecovery, "known before the first rows")
        await encryption.recover(recoveryKey: "right")
        while model.encryptionStatus.verification != .verified { await Task.yield() }
        await model.stop()
        #expect(model.encryptionObservation?.isCancelled == true)
    }
}
