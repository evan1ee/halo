import Foundation
import HaloFoundation

/// Whether Halo may ask for health data. HealthKit never says whether *reading* was allowed (a denial looks like no data), so
/// "requested" means only that the person has answered the sheet (LIFESHARE §3.5, FR-H3).
public enum HealthAccess: Hashable, Sendable {
    /// No health store on this device (iPad without Health, Mac).
    case unavailable
    /// Halo hasn't asked yet: the "Connect Apple Health" step.
    case notRequested
    /// The person has seen the request; what they allowed is unknown to Halo.
    case requested
}

/// Read-only access to the device's health store (`HealthKitDataSource` in HaloPlatform; faked in HaloTestSupport). Raw
/// samples stay on the device: the port returns normalised summaries, except sleep samples, which `SleepNormalizer` reduces.
public protocol HealthDataPort: Sendable {
    func access() async -> HealthAccess
    /// Shows the system sheet for exactly the types LifeShare reads (FR-H1). Throws only when the store is unavailable.
    func requestAccess() async throws(HaloError)
    /// Sleep samples overlapping `interval`, any source.
    func sleepSamples(in interval: DateInterval) async throws(HaloError) -> [SleepSample]
    /// The day's activity in `interval` (merged across sources by the store), and the Activity ring goals of `day` if set.
    func activity(in interval: DateInterval, day: LocalDay, timeZone: TimeZone) async throws(HaloError) -> ActivitySummary?
    /// Workouts that ended in `interval`, oldest first.
    func workouts(in interval: DateInterval) async throws(HaloError) -> [WorkoutSummary]
}

/// Sends LifeShare messages into a chat through the SDK's send queue (`MatrixLifeSharePort`; encrypted rooms stay encrypted).
public protocol LifeShareSendPort: Sendable {
    /// Queues an `m.room.message` with this complete content (from `LifeShareCodec.encodeContent`). Returns once queued.
    func send(content: Data, to room: RoomID) async throws(HaloError)
    /// Queues Halo's existing location message (`m.location`, the same as the attachment panel's Location tab).
    func sendLocation(_ location: OutgoingLocation, to room: RoomID) async throws(HaloError)
}

/// LifeShare's local, rebuildable data: the policy and the send ledger (`LifeShareStore` in HaloPersistence).
public protocol LifeShareStorePort: Sendable {
    func policy() async throws(HaloError) -> LifeSharePolicy
    func save(_ policy: LifeSharePolicy) async throws(HaloError)
    /// The highest revision recorded for this chat and snapshot.
    func latestRecord(room: RoomID, snapshot: LifeSnapshotID) async throws(HaloError) -> LifeShareRecord?
    /// Writes `record` unless the same chat, snapshot and revision is already recorded; `false` then (a concurrent send won).
    func reserve(_ record: LifeShareRecord) async throws(HaloError) -> Bool
    func markQueued(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError)
    /// Removes a reservation whose send failed, so it can be tried again.
    func release(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError)
    /// The newest records first, for "Recently shared".
    func recentRecords(limit: Int) async throws(HaloError) -> [LifeShareRecord]
}
