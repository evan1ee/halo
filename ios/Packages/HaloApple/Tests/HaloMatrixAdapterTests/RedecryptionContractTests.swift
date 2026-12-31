import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// What a second device shows of older encrypted messages, and whether a timeline that is already open reads them once the
/// device gets the keys (ADR-0049), against a real server: `infra/test/run.sh redecryption`. Nothing here asks the SDK to retry.
@Suite("Redecryption", .serialized, .cleansUp, .enabled(if: TestServer.configured, "needs infra/test/run.sh redecryption"))
struct RedecryptionContractTests {
    private static let texts = ["first secret", "second secret", "third secret"]

    @Test("With a backup, entering the recovery key turns the rows of an open timeline into messages", .timeLimit(.minutes(4)))
    func recoveryWithBackup() async throws {
        let stage = try await Stage(account: "h1", texts: Self.texts)
        let (second, open) = try await stage.secondDevice()
        #expect(open.reasons == Array(repeating: .historyNeedsVerification, count: 3))
        let status = try await second.status { $0.recovery == .incomplete }
        #expect(status.verification == .unverified)
        #expect(UnreadableMessagePolicy.explain(.historyNeedsVerification, status: status).action == .verifyDevice)

        try await second.encryption.recover(recoveryKey: stage.key)
        try await SearchStage.wait(60, "the open timeline to decrypt after recovery") { open.texts == Self.texts }
        #expect(open.reasons.isEmpty)
    }

    @Test("With a backup, comparing emoji with the first device does the same", .timeLimit(.minutes(4)))
    func verificationWithBackup() async throws {
        let stage = try await Stage(account: "h2", texts: Self.texts)
        let (second, open) = try await stage.secondDevice()
        #expect(open.reasons == Array(repeating: .historyNeedsVerification, count: 3))

        try await verify(second, with: stage.first)
        try await SearchStage.wait(30, "the open timeline to decrypt after verification") { open.texts == Self.texts }
        #expect(open.reasons.isEmpty)
    }

    /// Both sides may start the comparison; when they did at the same time, a device could approve one that the other had replaced
    /// and wait for ever. Four accounts at once, each verifying five new devices in turn.
    @Test("Twenty verifications all finish, with each person approving once", .timeLimit(.minutes(4)))
    func verificationsFinish() async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for lane in 5...8 {
                group.addTask {
                    let user = (env["HALO_FAULT_USER"] ?? "") + "h\(lane)"
                    let first = try await Device(user: user, name: "first")
                    _ = try await first.encryption.enableRecovery()
                    for _ in 1...5 {
                        let second = try await Device(user: user, name: "second")
                        try await verify(second, with: first)
                        try? await second.session.logout()
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    /// The app follows the phases as soon as it is signed in. On a new account that is before the SDK has made the identity, and
    /// without one it has no verification controller and drops requests.
    @Test("The device whose sign-in creates the identity hears the first request without a relaunch", .timeLimit(.minutes(2)))
    func requestAfterFirstSignIn() async throws {
        let user = (env["HALO_FAULT_USER"] ?? "") + "h9"
        let first = try await Device(user: user, name: "first")
        let firstPhase = Follower(first.encryption.verificationPhases()), firstStatus = Follower(first.encryption.statuses())
        try await SearchStage.wait(60, "the first device to sign itself") { firstStatus.last?.verification == .verified }

        let second = try await Device(user: user, name: "second")
        let secondStatus = Follower(second.encryption.statuses())
        try await SearchStage.wait(60, "the encryption status") { secondStatus.last?.verification == .unverified }
        try await second.encryption.requestDeviceVerification()
        try await SearchStage.wait(20, "the request on the first device") { if case .incomingRequest = firstPhase.last { true } else { false } }
    }

    /// What an app that was closed meanwhile gets: the first news of the new device and its request in one sync. The device's keys
    /// are read only after that, and the request must show then: on a quiet account no later sync brings anything (ADR-0050).
    @Test("A request that arrives together with the first news of its device is heard at once, and the comparison finishes", .timeLimit(.minutes(3)))
    func requestWithFirstNewsOfDevice() async throws {
        let user = (env["HALO_FAULT_USER"] ?? "") + "h10"
        let first = try await Device(user: user, name: "first")
        _ = try await first.encryption.enableRecovery()
        let firstPhase = Follower(first.encryption.verificationPhases())
        try await first.pauseSync()

        let second = try await Device(user: user, name: "second")
        let secondPhase = Follower(second.encryption.verificationPhases()), statuses = Follower(second.encryption.statuses())
        try await SearchStage.wait(60, "the encryption status") { statuses.last?.verification == .unverified }
        try await second.encryption.requestDeviceVerification()

        // The quietest account there is: one sync, and no other until the request is on the screen.
        try await first.session.syncOnce()
        try await SearchStage.wait(30, "the request on the first device") { if case .incomingRequest = firstPhase.last { true } else { false } }
        try await first.session.startSync()
        try await compare(second, secondPhase, with: first, firstPhase, statuses)
    }

    /// Compares emoji on both devices; each approves once, as a person who was shown the emoji once does.
    private func verify(_ second: Device, with first: Device) async throws {
        let firstPhase = Follower(first.encryption.verificationPhases()), secondPhase = Follower(second.encryption.verificationPhases())
        let statuses = Follower(second.encryption.statuses())
        try await SearchStage.wait(60, "the encryption status") { statuses.last?.verification == .unverified }
        try await second.encryption.requestDeviceVerification()
        try await SearchStage.wait(60, "the request on the first device") { if case .incomingRequest = firstPhase.last { true } else { false } }
        try await compare(second, secondPhase, with: first, firstPhase, statuses)
    }

    /// From the request on the first device's screen to both devices verified.
    private func compare(
        _ second: Device, _ secondPhase: Follower<SessionVerificationPhase>, with first: Device, _ firstPhase: Follower<SessionVerificationPhase>,
        _ statuses: Follower<EncryptionStatus>
    ) async throws {
        try await first.encryption.acceptVerificationRequest()
        try await SearchStage.wait(60, "the same emoji on both devices") {
            guard case .comparingEmojis(let one) = firstPhase.last, case .comparingEmojis(let two) = secondPhase.last else { return false }
            return one == two
        }
        try await first.encryption.approveVerification()
        try await second.encryption.approveVerification()
        try await SearchStage.wait(20, "both devices to finish") {
            firstPhase.last == .verified && secondPhase.last == .verified && statuses.last?.verification == .verified
        }
    }

    @Test("With the backup turned off the messages say they aren't available here, and there is no recovery key that could help", .timeLimit(.minutes(4)))
    func backupTurnedOff() async throws {
        let stage = try await Stage(account: "h3", texts: Self.texts)
        try await stage.first.session.encryption().disableRecovery()
        let (second, open) = try await stage.secondDevice()
        #expect(open.reasons == Array(repeating: .historyNotBackedUp, count: 3))
        let status = try await second.status { $0.verification == .unverified && $0.recovery != .unknown }
        #expect(UnreadableMessagePolicy.explain(.historyNotBackedUp, status: status) == .init(kind: .notOnThisDevice))
        await #expect(throws: HaloError.self) { try await second.encryption.recover(recoveryKey: stage.key) }
        try await staysLocked(open, in: stage)
    }

    /// The SDK makes a new, empty backup for the second device, so it can't tell that the old keys are gone. Halo then says only
    /// that the recovery key *may* help, and after it was entered, that the key is awaited.
    @Test("With the backup lost, the recovery key is offered as a possibility and not offered again once it was entered", .timeLimit(.minutes(4)))
    func recoveryWithBackupLost() async throws {
        let stage = try await Stage(account: "h4", texts: Self.texts)
        try await stage.deleteBackup()
        let (second, open) = try await stage.secondDevice()
        #expect(open.reasons == Array(repeating: .unknown, count: 3))
        let incomplete = try await second.status { $0.recovery == .incomplete }
        #expect(UnreadableMessagePolicy.explain(.unknown, status: incomplete) == .init(kind: .mayNeedRecoveryKey, action: .enterRecoveryKey))
        try await second.encryption.recover(recoveryKey: stage.key)
        let recovered = try await second.status { $0.verification == .verified && $0.recovery == .enabled }
        try await staysLocked(open, in: stage)
        #expect(open.reasons.allSatisfy { UnreadableMessagePolicy.explain($0, status: recovered) == .init(kind: .waitingForKey) })
    }

    /// A message sent now is readable, so the timeline is live, and only the old ones stay locked.
    private func staysLocked(_ open: Rows, in stage: Stage) async throws {
        try await stage.send("sent after")
        try await SearchStage.wait(60, "the new message") { open.texts == ["sent after"] }
        #expect(open.reasons.count == 3)
    }

    // MARK: Devices

    private struct Device {
        let session: MatrixSessionPort
        let encryption: MatrixEncryptionPort

        init(user: String, name: String) async throws {
            let session = MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-redecrypt-\(UUID().uuidString)"))
            let details = try await session.loginDetails(server: env["HALO_FAULT_DIRECT"] ?? "")
            _ = try await session.loginPassword(
                PasswordCredentials(username: user, password: env["HALO_FAULT_PASSWORD"] ?? "", deviceDisplayName: name), on: details)
            Cleanup.current.add { try? await session.logout() }
            try await session.startSync()
            self.session = session
            encryption = MatrixEncryptionPort(session: session)
        }

        /// Returns once no sync is under way. A stopped loop may still be inside a long poll, which would bring the next change alone,
        /// so an account data change ends that poll, and the single pass waits for the loop.
        func pauseSync() async throws {
            await session.stopSync()
            let user = try await session.signedInClient().userId()
            try await SearchServer(session: session).call("PUT", "user/\(user)/account_data/one.mbm.halo.test.poke", ["at": UUID().uuidString])
            try await session.syncOnce()
        }

        func status(until done: @escaping (EncryptionStatus) -> Bool) async throws -> EncryptionStatus {
            let statuses = Follower(encryption.statuses())
            try await SearchStage.wait(60, "the encryption status") { statuses.last.map(done) ?? false }
            return statuses.last ?? .unknown
        }
    }

    /// The first device: it has recovery and a backup, and sent `texts` in an encrypted room before the second one existed.
    private struct Stage {
        let user: String
        let first: Device
        let key: String
        let room: RoomID
        let timeline: Timeline

        init(account: String, texts: [String]) async throws {
            user = (env["HALO_FAULT_USER"] ?? "") + account
            let first = try await Device(user: user, name: "first")
            self.first = first
            key = try await first.encryption.enableRecovery()
            let room = try await SearchServer(session: first.session).makeRoom(encrypted: true)
            self.room = room
            try await SearchStage.wait(60, "the room") { (try? await first.session.room(room)) != nil }
            timeline = try await first.session.room(room).timeline()
            for text in texts { try await send(text) }
            let sent = Rows(try await MatrixTimelinePort(session: first.session).open(room: room))
            try await SearchStage.wait(60, "the messages to be sent") { sent.confirmed == texts }
            try await first.session.encryption().waitForBackupUploadSteadyState(progressListener: nil)
        }

        func send(_ text: String) async throws { _ = try await timeline.send(msg: messageEventContentFromMarkdown(md: text)) }

        /// The backup is gone, but nobody turned it off: the next device makes a new one by itself.
        func deleteBackup() async throws {
            let server = SearchServer(session: first.session)
            let version = try #require(try await server.call("GET", "room_keys/version")["version"] as? String)
            try await server.call("DELETE", "room_keys/version/\(version)")
        }

        /// Signs in again and opens the room, which then shows every older message as unreadable.
        func secondDevice() async throws -> (Device, Rows) {
            let second = try await Device(user: user, name: "second")
            try await SearchStage.wait(60, "the room on the second device") { (try? await second.session.room(room)) != nil }
            let rows = Rows(try await MatrixTimelinePort(session: second.session).open(room: room))
            try await SearchStage.wait(60, "the unreadable messages") { rows.reasons.count == 3 }
            return (second, rows)
        }
    }
}

/// The latest value of a stream.
private final class Follower<Value: Sendable>: Sendable {
    private let value = Mutex<Value?>(nil)
    private let task = Mutex<Task<Void, Never>?>(nil)
    var last: Value? { value.withLock { $0 } }

    init(_ stream: AsyncStream<Value>) {
        let following = Task { [weak self] in for await next in stream { self?.value.withLock { $0 = next } } }
        task.withLock { $0 = following }
    }

    deinit { task.withLock { $0?.cancel() } }
}

/// The rows of an open timeline, as its stream reports them.
private final class Rows: Sendable {
    private let items = Mutex<[HaloDomain.TimelineItem]>([])
    private let session: any TimelineSession

    init(_ session: any TimelineSession) {
        self.session = session
        let stream = session.items()
        Task { [weak self] in
            for await diff in stream { self?.items.withLock { try? ListReducer.apply(diff, to: &$0) } }
        }
    }

    private var events: [HaloDomain.TimelineEvent] {
        items.withLock { $0.compactMap { if case .event(let event) = $0.content { event } else { nil } } }
    }
    var reasons: [UTDReason] { events.compactMap { if case .undecryptable(let reason) = $0.kind { reason } else { nil } } }
    var texts: [String] { Self.texts(events) }
    var confirmed: [String] { Self.texts(events.filter { $0.eventID != nil }) }

    private static func texts(_ events: [HaloDomain.TimelineEvent]) -> [String] {
        events.compactMap { if case .text(let body, _) = $0.kind { body } else { nil } }
    }
}
