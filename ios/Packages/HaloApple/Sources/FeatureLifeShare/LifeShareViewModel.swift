import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// A chat LifeShare can share into.
public struct LifeShareRoom: Identifiable, Hashable, Sendable {
    public let id: RoomID
    public let name: String
    public let isEncrypted: Bool
    public let isDirect: Bool

    public init(id: RoomID, name: String, isEncrypted: Bool, isDirect: Bool) {
        self.id = id
        self.name = name
        self.isEncrypted = isEncrypted
        self.isDirect = isDirect
    }
}

/// The LifeShare screen's state (docs/features/LIFESHARE.md §5): today's signals, the share sheet, settings and status.
/// Every health read and send goes through `LifeShareCoordinator`; views only lay this out.
@MainActor
@Observable
public final class LifeShareViewModel {
    /// What the share sheet is sharing.
    public struct Draft: Identifiable, Equatable {
        public enum Item: Equatable {
            case snapshot(LifeSnapshot)
            case location(OutgoingLocation)
        }

        public let id = UUID()
        public var item: Item
        /// Per-share leave-outs, starting from the person's settings.
        public var includesStages: Bool
        public var includesHeartRate: Bool
        public var room: LifeShareRoom?
        /// Sleep only (D164): whether the score goes out, and Apple's own score typed in to replace Halo's.
        public var includesScore = true
        public var appleScore: Int?

        /// Exactly what Send sends.
        public var preview: LifeSnapshot? {
            guard case .snapshot(let snapshot) = item else { return nil }
            let leaveOut = LifeSharePolicy(includesSleepStages: includesStages, includesHeartRate: includesHeartRate)
            var payload = leaveOut.applied(to: snapshot.payload)
            if case .sleep(let sleep) = payload { payload = .sleep(sleep.with(score: score(halo: sleep.score))) }
            return LifeSnapshot(id: snapshot.id, revision: snapshot.revision, createdAt: snapshot.createdAt, timeZoneID: snapshot.timeZoneID,
                                day: snapshot.day, payload: payload)
        }

        private func score(halo: SleepScore?) -> SleepScore? {
            guard includesScore else { return nil }
            return appleScore.flatMap { SleepScore(appleHealth: $0) } ?? halo
        }

        /// Sleep cards offer the score controls whether or not Halo could calculate one: Apple's number can still be typed.
        public var offersScore: Bool {
            if case .snapshot(let s) = item, case .sleep = s.payload { return true }
            return false
        }

        /// Halo's own score for this night, shown beside the Apple Health field.
        public var haloScore: SleepScore? {
            if case .snapshot(let s) = item, case .sleep(let sleep) = s.payload { return sleep.score }
            return nil
        }

        public var signal: LifeSignal? { preview?.signal }

        /// Whether the snapshot has something the leave-out switches change.
        public var offersStagesSwitch: Bool {
            if case .snapshot(let s) = item, case .sleep(let sleep) = s.payload { return !sleep.segments.isEmpty }
            return false
        }

        public var offersHeartRateSwitch: Bool {
            guard case .snapshot(let s) = item else { return false }
            switch s.payload {
            case .workout(let w): return w.averageHeartRate != nil
            case .recap(let r): return r.workouts.contains { $0.averageHeartRate != nil }
            default: return false
            }
        }
    }

    /// A short line after a share.
    public struct Notice: Equatable, Identifiable {
        public enum Kind: Equatable { case success, info, failure }
        public let id = UUID()
        public let kind: Kind
        public let text: String
    }

    public private(set) var access: HealthAccess?
    public private(set) var overview: LifeOverview?
    /// The first load only; refreshes keep showing what is there (no skeleton flashes, NFR-4).
    public private(set) var isLoading = false
    public private(set) var policy: LifeSharePolicy = .default
    public private(set) var rooms: [LifeShareRoom] = []
    public private(set) var recent: [LifeShareRecord] = []
    public private(set) var lastAutomation: LifeAutomationReport?
    public var draft: Draft?
    public private(set) var isSending = false
    public var notice: Notice?
    public var place = ""
    public private(set) var settingsError: String?
    /// Opened from a chat's Share tab (D163): every share goes to this chat, which the preview preselects.
    public let targetRoom: RoomID?
    /// Counts shares queued to `targetRoom`, so the chat's panel can close and show the new card.
    public private(set) var targetShareCount = 0

    private let coordinator: LifeShareCoordinator
    private let loadRooms: @Sendable () async -> [LifeShareRoom]
    private let now: @Sendable () -> Date

    public init(coordinator: LifeShareCoordinator, rooms: @escaping @Sendable () async -> [LifeShareRoom],
                targetRoom: RoomID? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.coordinator = coordinator
        self.targetRoom = targetRoom
        self.loadRooms = rooms
        self.now = now
    }

    // MARK: Loading

    /// Loads everything the screen shows. Health is read only after the person connected it.
    public func load(refresh: Bool = false) async {
        if overview == nil { isLoading = true }
        defer { isLoading = false }
        async let accessValue = coordinator.access()
        async let policyValue = try? coordinator.policy()  // best-effort: the defaults until the store answers
        async let roomsValue = loadRooms()
        async let recentValue = coordinator.recentShares()
        access = await accessValue
        if let loaded = await policyValue { policy = loaded }
        rooms = await roomsValue.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        recent = await recentValue
        lastAutomation = await coordinator.lastAutomation
        if access == .requested { overview = await coordinator.overview(refresh: refresh) }
    }

    public func connectHealth() async {
        do {
            try await coordinator.connectHealth()
        } catch {
            notice = Notice(kind: .failure, text: String(localized: "Apple Health isn't available on this device.", bundle: .module))
        }
        await load(refresh: true)
    }

    // MARK: Derived

    public var recap: LifeSnapshot? {
        get async {
            guard let overview else { return nil }
            return await coordinator.recap(from: overview, place: place)
        }
    }

    public func isShareable(_ signal: LifeSignal) -> Bool { policy.sharedSignals.contains(signal) }

    /// Whether Preview & Share is offered: the signal is on and, opened from a chat, that chat hasn't stopped it.
    public func canShare(_ signal: LifeSignal) -> Bool {
        guard isShareable(signal) else { return false }
        guard let targetRoom else { return true }
        return policy.manualDecision(signal, in: targetRoom) == .allowed
    }

    public func roomName(_ id: RoomID) -> String { rooms.first { $0.id == id }?.name ?? String(localized: "A chat", bundle: .module) }

    /// The chats a draft may go to: joined chats where the person hasn't stopped this signal.
    /// From a chat's composer, only that chat.
    public func eligibleRooms(for draft: Draft) -> [LifeShareRoom] {
        let candidates = targetRoom.map { target in rooms.filter { $0.id == target } } ?? rooms
        guard let signal = draft.signal else { return candidates }
        return candidates.filter { policy.manualDecision(signal, in: $0.id) == .allowed }
    }

    /// Preselects the target chat when it can receive the draft.
    private func preselect(_ draft: Draft) -> Draft {
        var draft = draft
        if targetRoom != nil { draft.room = eligibleRooms(for: draft).first }
        return draft
    }

    // MARK: Sharing

    public func beginShare(_ snapshot: LifeSnapshot) {
        draft = preselect(Draft(item: .snapshot(snapshot), includesStages: policy.includesSleepStages, includesHeartRate: policy.includesHeartRate))
    }

    public func beginShareRecap() async {
        guard let recap = await recap else { return }
        beginShare(recap)
    }

    public func beginShare(location: OutgoingLocation) {
        draft = preselect(Draft(item: .location(location), includesStages: true, includesHeartRate: true))
    }

    /// Sends the draft to its chat. The sheet closes on success and on "already shared"; an error keeps it open with the reason.
    @discardableResult
    public func send() async -> Bool {
        guard let draft, let room = draft.room, !isSending else { return false }
        isSending = true
        defer { isSending = false }
        do {
            switch draft.item {
            case .location(let location):
                try await coordinator.shareLocation(location, to: room.id)
                notice = Notice(kind: .success, text: String(localized: "Location shared to \(room.name).", bundle: .module))
                if room.id == targetRoom { targetShareCount += 1 }
            case .snapshot:
                guard let snapshot = draft.preview else { return false }
                switch try await coordinator.share(snapshot, to: room.id) {
                case .queued(let revision):
                    notice = Notice(kind: .success, text: revision > 1
                        ? String(localized: "Updated \(Self.title(of: snapshot.signal)) shared to \(room.name).", bundle: .module)
                        : String(localized: "\(Self.title(of: snapshot.signal)) shared to \(room.name).", bundle: .module))
                    if room.id == targetRoom { targetShareCount += 1 }
                case .alreadyShared, .changedSinceAutomaticShare:
                    notice = Notice(kind: .info, text: String(localized: "\(room.name) already has this \(Self.title(of: snapshot.signal)).", bundle: .module))
                case .notAllowed:
                    notice = Notice(kind: .failure, text: String(localized: "Sharing this to \(room.name) is turned off in LifeShare settings.", bundle: .module))
                }
            }
            self.draft = nil
            recent = await coordinator.recentShares()
            return true
        } catch {
            notice = Notice(kind: .failure, text: Self.message(for: error))
            return false
        }
    }

    // MARK: Settings

    public func setShared(_ signal: LifeSignal, _ on: Bool) async {
        await mutate { if on { $0.sharedSignals.insert(signal) } else { $0.sharedSignals.remove(signal) } }
    }

    public func setIncludesSleepStages(_ on: Bool) async { await mutate { $0.includesSleepStages = on } }
    public func setIncludesHeartRate(_ on: Bool) async { await mutate { $0.includesHeartRate = on } }
    public func setAutomaticSharing(_ on: Bool) async { await mutate { $0.automaticSharing = on } }

    public func rule(for room: RoomID) -> RoomLifeRule { policy.rule(for: room) }

    /// `allowed` off stops the signal in this chat (and its automatic sharing); `automatic` on also allows it.
    public func set(_ signal: LifeSignal, in room: RoomID, allowed: Bool? = nil, automatic: Bool? = nil) async {
        await mutate { policy in
            var rule = policy.rule(for: room)
            if let allowed {
                if allowed { rule.blocked.remove(signal) } else { rule.block(signal) }
            }
            if let automatic {
                if automatic {
                    rule.blocked.remove(signal)
                    rule.automatic.insert(signal)
                } else {
                    rule.automatic.remove(signal)
                }
            }
            policy.setRule(rule, for: room)
        }
    }

    /// Stops every signal in the chat. Messages already sent stay: the people in it have received them.
    public func stopSharing(in room: RoomID) async {
        await mutate { $0.setRule(RoomLifeRule(blocked: Set(LifeSignal.allCases)), for: room) }
    }

    public func resetRule(for room: RoomID) async { await mutate { $0.setRule(RoomLifeRule(), for: room) } }

    private func mutate(_ change: (inout LifeSharePolicy) -> Void) async {
        var updated = policy
        change(&updated)
        guard updated != policy else { return }
        let previous = policy
        policy = updated  // the switch moves at once; it moves back if saving fails
        do {
            try await coordinator.update(updated)
            policy = try await coordinator.policy()
            settingsError = nil
            if previous.includesSleepStages != updated.includesSleepStages || previous.includesHeartRate != updated.includesHeartRate,
               access == .requested {
                overview = await coordinator.overview()
            }
        } catch {
            policy = previous
            settingsError = String(localized: "The setting couldn't be saved. Try again.", bundle: .module)
        }
    }

    // MARK: Text

    static func title(of signal: LifeSignal) -> String {
        switch signal {
        case .sleep: String(localized: "Sleep", bundle: .module)
        case .activity: String(localized: "Activity", bundle: .module)
        case .workout: String(localized: "Workout", bundle: .module)
        case .recap: String(localized: "Daily Recap", bundle: .module)
        }
    }

    /// The same words as any message that couldn't be sent (offline, no permission, chat gone, signed out).
    static func message(for error: HaloError) -> String { HaloErrorCopy.message(for: error, during: .sendMessage) }
}
