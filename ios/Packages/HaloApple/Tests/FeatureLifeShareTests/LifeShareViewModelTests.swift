import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureLifeShare

private let zone = TimeZone(identifier: "Asia/Singapore")!  // swiftlint:disable:this force_unwrapping

private func at(_ day: Int, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!  // swiftlint:disable:this force_unwrapping
}

/// The LifeShare screen's flows (LIFESHARE §5, §12) over the fakes.
@MainActor
@Suite("LifeShare view model")
struct LifeShareViewModelTests {
    static let family = LifeShareRoom(id: try! RoomID("!family:x.org"), name: "Family", isEncrypted: true, isDirect: false)  // swiftlint:disable:this force_try
    static let open = LifeShareRoom(id: try! RoomID("!open:x.org"), name: "Open Room", isEncrypted: false, isDirect: false)  // swiftlint:disable:this force_try

    @MainActor
    struct Harness {
        let health: FakeHealthDataPort
        let sender = FakeLifeShareSendPort()
        let store = FakeLifeShareStore()
        let model: LifeShareViewModel

        init(access: HealthAccess = .requested, targetRoom: RoomID? = nil) {
            health = FakeHealthDataPort(access: access)
            health.set(sleep: [SleepSample(stage: .asleep, start: at(2, 23), end: at(3, 7), source: "watch")])
            health.set(workouts: [WorkoutSummary(kind: .running, start: at(3, 6), end: at(3, 7), durationSeconds: 3_000, averageHeartRate: 140)])
            let coordinator = LifeShareCoordinator(health: health, sender: sender, store: store, now: { at(3, 9) }, timeZone: { zone })
            let rooms = [LifeShareViewModelTests.open, LifeShareViewModelTests.family]
            model = LifeShareViewModel(coordinator: coordinator, rooms: { rooms }, targetRoom: targetRoom)
        }
    }

    @Test("Health is read only after it was connected")
    func connectFirst() async {
        let h = Harness(access: .notRequested)
        await h.model.load()
        #expect(h.model.access == .notRequested && h.model.overview == nil && h.health.queryCount == 0)
        #expect(h.model.rooms.map(\.name) == ["Family", "Open Room"])
        await h.model.connectHealth()
        #expect(h.model.access == .requested && h.model.overview?.sleep != nil)
    }

    @Test("Preview, choose a chat, send: one message, a confirmation, and a repeat is refused")
    func shareFlow() async throws {
        let h = Harness()
        await h.model.load()
        let sleep = try #require(h.model.overview?.sleep)
        h.model.beginShare(sleep)
        #expect(await h.model.send() == false)  // no chat chosen yet
        h.model.draft?.room = Self.family
        #expect(await h.model.send())
        #expect(h.model.draft == nil && h.sender.sent.count == 1 && h.model.notice?.kind == .success)
        #expect(h.model.recent.count == 1)
        h.model.beginShare(sleep)
        h.model.draft?.room = Self.family
        #expect(await h.model.send())
        #expect(h.sender.sent.count == 1 && h.model.notice?.kind == .info)
    }

    @Test("Leaving out the heart rate in the preview changes what is sent")
    func leaveOutInPreview() async throws {
        let h = Harness()
        await h.model.load()
        h.model.beginShare(try #require(h.model.overview?.workouts.first))
        #expect(h.model.draft?.offersHeartRateSwitch == true)
        h.model.draft?.includesHeartRate = false
        guard case .workout(let previewed) = try #require(h.model.draft?.preview).payload else { Issue.record("workout"); return }
        #expect(previewed.averageHeartRate == nil)
        h.model.draft?.room = Self.family
        _ = await h.model.send()
        let sent = try #require(h.sender.sent.first)
        let content = try #require(JSONSerialization.jsonObject(with: sent.content) as? [String: Any])
        let object = try #require(content[LifeShareCodec.contentKey] as? [String: Any])
        #expect((object["workout"] as? [String: Any])?["avg_hr_bpm"] == nil)
    }

    @Test("Apple's sleep score typed in the preview replaces Halo's and is what is sent; leaving it out sends none (D164)")
    func appleSleepScore() async throws {
        let h = Harness()
        await h.model.load()
        h.model.beginShare(try #require(h.model.overview?.sleep))
        #expect(h.model.draft?.offersScore == true && h.model.draft?.haloScore == nil)  // no history in the fake: Halo has none
        h.model.draft?.appleScore = 84
        guard case .sleep(let typed) = try #require(h.model.draft?.preview).payload else { Issue.record("sleep"); return }
        #expect(typed.score == SleepScore(appleHealth: 84))
        h.model.draft?.includesScore = false
        guard case .sleep(let left) = try #require(h.model.draft?.preview).payload else { Issue.record("sleep"); return }
        #expect(left.score == nil)
        h.model.draft?.includesScore = true
        h.model.draft?.room = Self.family
        _ = await h.model.send()
        let sent = try #require(h.sender.sent.first)
        let content = try #require(JSONSerialization.jsonObject(with: sent.content) as? [String: Any])
        let object = try #require(content[LifeShareCodec.contentKey] as? [String: Any])
        let score = try #require((object["sleep"] as? [String: Any])?["score"] as? [String: Any])
        #expect(score["value"] as? Int == 84 && score["source"] as? String == "apple_health")
        #expect((content["body"] as? String)?.contains("sleep score 84 (Apple Health)") == true)
    }

    @Test("An offline failure keeps the sheet open with the reason")
    func offline() async throws {
        let h = Harness()
        await h.model.load()
        h.model.beginShare(try #require(h.model.overview?.sleep))
        h.model.draft?.room = Self.family
        h.sender.failNext(.network(retryable: true))
        #expect(await h.model.send() == false)
        #expect(h.model.draft != nil && h.model.notice?.kind == .failure && h.store.records.isEmpty)
    }

    @Test("A chat that stopped sharing isn't offered; stopping keeps the rule visible")
    func perChatRules() async throws {
        let h = Harness()
        await h.model.load()
        await h.model.stopSharing(in: Self.family.id)
        #expect(h.model.policy.configuredRooms == [Self.family.id])
        h.model.beginShare(try #require(h.model.overview?.sleep))
        #expect(h.model.eligibleRooms(for: try #require(h.model.draft)).map(\.name) == ["Open Room"])
        await h.model.set(.sleep, in: Self.family.id, allowed: true)
        #expect(h.model.rule(for: Self.family.id).blocked == Set(LifeSignal.allCases).subtracting([.sleep]))
        await h.model.resetRule(for: Self.family.id)
        #expect(h.model.policy.configuredRooms.isEmpty)
    }

    @Test("Automatic sharing is opted into per chat; settings persist")
    func automaticSettings() async throws {
        let h = Harness()
        await h.model.load()
        await h.model.setAutomaticSharing(true)
        await h.model.set(.sleep, in: Self.family.id, automatic: true)
        let stored = try await h.store.policy()
        #expect(stored.automaticSharing && stored.automaticSince == at(3, 9))
        #expect(stored.automaticRooms(for: .sleep) == [Self.family.id])
        await h.model.setShared(.sleep, false)
        #expect(h.model.isShareable(.sleep) == false)
        #expect(try await h.store.policy().automaticRooms(for: .sleep).isEmpty)
    }

    @Test("A location goes through the existing location message")
    func location() async {
        let h = Harness()
        await h.model.load()
        h.model.beginShare(location: OutgoingLocation(latitude: 1.3, longitude: 103.8, isOwnLocation: true))
        h.model.draft?.room = Self.open
        #expect(await h.model.send())
        #expect(h.sender.locationCount == 1 && h.sender.sent.isEmpty)
    }

    @Test("Opened from a chat: only that chat, preselected; a share there counts so the sheet can close")
    func fromAChat() async throws {
        let h = Harness(targetRoom: Self.family.id)
        await h.model.load()
        h.model.beginShare(try #require(h.model.overview?.sleep))
        let draft = try #require(h.model.draft)
        #expect(draft.room == Self.family && h.model.eligibleRooms(for: draft) == [Self.family])
        #expect(await h.model.send())
        #expect(h.model.targetShareCount == 1 && h.sender.sent.count == 1)
        h.model.beginShare(try #require(h.model.overview?.sleep))
        #expect(await h.model.send())  // already shared: an info notice, the sheet stays
        #expect(h.model.targetShareCount == 1 && h.model.notice?.kind == .info)
    }

    @Test("Opened from a chat: Share follows that chat's rules and the signal switches")
    func chatRules() async {
        let h = Harness(targetRoom: Self.family.id)
        await h.model.load()
        #expect(h.model.canShare(.sleep))
        await h.model.set(.sleep, in: Self.family.id, allowed: false)
        #expect(h.model.canShare(.sleep) == false && h.model.canShare(.workout))
        await h.model.setShared(.workout, false)
        #expect(h.model.canShare(.workout) == false)
    }

    @Test("Opened from a chat that stopped this signal: nothing preselected, nothing offered")
    func fromABlockedChat() async throws {
        let h = Harness(targetRoom: Self.family.id)
        await h.model.load()
        await h.model.stopSharing(in: Self.family.id)
        h.model.beginShare(try #require(h.model.overview?.sleep))
        let draft = try #require(h.model.draft)
        #expect(draft.room == nil && h.model.eligibleRooms(for: draft).isEmpty)
        #expect(await h.model.send() == false && h.sender.sent.isEmpty)
    }

    @Test("The recap includes the typed place")
    func recap() async throws {
        let h = Harness()
        await h.model.load()
        h.model.place = "Singapore"
        await h.model.beginShareRecap()
        guard case .recap(let recap) = try #require(h.model.draft?.preview).payload else { Issue.record("recap"); return }
        #expect(recap.place == "Singapore" && recap.sleep != nil && recap.workouts.count == 1)
    }
}
