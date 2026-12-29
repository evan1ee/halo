@testable import FeatureTimeline
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@Suite("What the app hands an open timeline")
@MainActor
struct TimelineDependenciesTests {
    @Test("every part reaches the model that uses it")
    func reachesTheModels() async throws {
        let port = FakeTimelinePort()
        let room = try RoomID("!r:x.org")
        let me = try UserID("@me:x.org")
        let preferences = PreferencesStore(port: FakePreferencesPort())
        let effects = CustomEffectStore(port: EmptyCustomEffects())
        let previews = LinkPreviewCoordinator(port: FakeLinkPreviewPort(), settings: { await MainActor.run { preferences.linkPreviewSettings } })
        let rooms = FakeRoomPort(details: RoomDetails(
            id: room, name: "R", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2,
            notificationMode: .allMessages, canEditDetails: false, canInvite: false))
        let reminders = ReminderCoordinator(), scheduled = ScheduledSendCoordinator()
        await scheduled.attach(store: FakeScheduledMessages(), port: FakeScheduledSendServer(), environment: .init(markUnread: { _ in }))
        await scheduled.refresh()
        await reminders.attach(store: FakeMessageReminders(), scheduler: FakeLocalReminders())
        let transcripts = VoiceTranscriptCoordinator(speech: FakeSpeechTranscription(), isEnabled: { true })
        await transcripts.attach(store: FakeVoiceTranscripts())
        let encryption = EncryptionCoordinator(port: FakeEncryptionPort(recoveryKey: nil), session: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room), room: room,
            dependencies: TimelineDependencies(
                ownUserID: me, preferences: preferences, customEffects: effects, linkPreviews: previews,
                sendsTypingNotices: { false },
                makeReport: { event, _, _ in
                    ReportModel(
                        subject: .message(event), room: room, rooms: rooms,
                        context: ReportContext(homeserverHost: "x.org", supportAddress: nil), followUp: nil)
                },
                forwarder: ForwardCoordinator(timeline: port, media: FakeMediaPort()),
                loadForwardTargets: { (sourceIsEncrypted: false, targets: []) },
                reminders: .init(coordinator: reminders, requestAlerts: { true }, openSettings: {}),
                scheduling: .init(coordinator: scheduled, isEncryptedGroup: { false }), transcripts: transcripts,
                translations: .init(port: FakeMessageTranslation(), target: { "en" }),
                stickers: nil, emojiStatuses: EmojiStatusDirectory(profiles: FakeProfilePort()),
                encryption: encryption))

        #expect(model.interactive.ownUserID == me)
        #expect(model.interactive.customEffects === effects)
        #expect(model.interactive.preferences === preferences)
        #expect(model.composer.preferences === preferences)
        #expect(model.linkPreviews != nil)
        #expect(!model.sendsTypingNotices())
        #expect(model.canForward)
        let theirs = TimelineRow(id: "1", style: .message, sender: "Alice", text: "hi", eventID: try EventID("$m1"))
        #expect(model.canReport(theirs))
        #expect(model.reminders.canRemind(theirs))
        #expect(model.scheduling.isAvailable)
        #expect(model.transcripts.isOn)
        #expect(model.encryption === encryption)
        #expect(model.translations.canTranslate(TimelineRow(id: "1", style: .message, sender: "Ann", text: "Hallo")))
    }
}
