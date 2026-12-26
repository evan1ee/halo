import FeatureTimeline
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence

/// Scheduled Send wiring (ADR-0042): the signed-in account's scheduled messages over `halo.sqlite` and its homeserver.
extension AppRoot {
    /// Without a cipher there is no Scheduled Send: whole unsent messages aren't stored unencrypted.
    func attachScheduledSend(database: HaloDatabase, account: UserID, cipher: FieldCipher?) async {
        guard let cipher else { return }
        let receipts = receipts
        await scheduledSend.attach(
            store: ScheduledMessageStore(database: database, account: account, cipher: cipher), port: MatrixScheduledSendPort(session: matrixSession),
            environment: .init(markUnread: { room throws(HaloError) in try await receipts.markRoomUnread(room) }))
        Task { await scheduledSend.refresh() }  // asks the server: not in the way of opening the account
    }

    func schedulingEnvironment(_ room: RoomID) -> TimelineScheduleModel.Environment {
        .init(coordinator: scheduledSend, isEncryptedGroup: { [roomCoordinator] in
            await roomCoordinator.rooms.first { $0.id == room }.map { $0.isEncrypted && !$0.isDirect } ?? false
        })
    }
}

extension AppShell {
    /// `nil` for an account that isn't open.
    func scheduledMessages(of account: AccountID) -> Int? {
        allScopes.first { $0.signedInUser == account }?.scheduledSend.messages.count(where: \.isWaiting)
    }
}
