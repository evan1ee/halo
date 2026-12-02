import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Decides which effect plays, when, and how often, for the open room (Halo Effects Engine, D157, D158). The engine
/// (`HaloDesignSystem.EffectPlayer`) only plays what this hands it.
///
/// - **When:** an effect plays by itself once per device: when it arrives live (under two minutes old) or the first time its
///   card comes on screen within a day of being sent. A tap on its card plays it again, or stops it while it plays.
/// - **Full-screen** effects play one at a time over the timeline, the rest waiting in a short queue (at most `queueLimit`).
/// - **Inline** effects play in their own card, several at once, and only from the card (so never off screen).
/// - **Cancelling:** `cancelAll()` ends everything (the room closes, the app leaves the foreground); a cancelled show doesn't
///   count as unplayed, so it never replays by itself.
@MainActor @Observable
public final class EffectPlaybackCoordinator {
    /// The full-screen effect playing now, if any; the overlay calls `finished(_:)` when it is done.
    public private(set) var playing: EffectRequest?
    /// Inline effects playing now in their cards, by event.
    public private(set) var playingInline: [EventID: EffectRequest] = [:]
    private var queue: [EffectRequest] = []

    static let queueLimit = 3
    static let liveWindow: TimeInterval = 120
    /// How old an effect may be and still play by itself when its card is first seen.
    static let seenWindow: TimeInterval = 24 * 60 * 60

    private let log: PlayedEffectsLog
    private let now: @Sendable () -> Date

    init(log: PlayedEffectsLog = .device, now: @escaping @Sendable () -> Date) {
        self.log = log
        self.now = now
    }

    /// An effect arrived in the live timeline. Inline ones wait for their card to appear.
    func arrived(_ request: EffectRequest, sent: Date?) {
        guard request.presentation == .fullScreen, !log.contains(request.id), let sent, now().timeIntervalSince(sent) < Self.liveWindow
        else { return }
        autoplay(request)
    }

    /// An effect's card came on screen: it plays by itself if it never has on this device and was sent within `seenWindow`.
    public func cardAppeared(_ request: EffectRequest, sent: Date?) {
        guard !log.contains(request.id), let sent, now().timeIntervalSince(sent) < Self.seenWindow else { return }
        autoplay(request)
    }

    /// The reader tapped an effect's card: it stops if it is playing, else plays again (not while it is already waiting).
    public func toggle(_ request: EffectRequest) {
        if isPlaying(request.id) { return stop(request.id) }
        enqueue(request)
    }

    public func isPlaying(_ id: EventID) -> Bool { playing?.id == id || playingInline[id] != nil }

    /// The player finished (or skipped) `request`; the next full-screen one, if any, starts.
    public func finished(_ request: EffectRequest) {
        if request.presentation == .inline {
            if playingInline[request.id] == request { playingInline[request.id] = nil }
            return
        }
        guard playing == request else { return }
        playing = queue.isEmpty ? nil : queue.removeFirst()
    }

    /// Ends one show now (its player goes away, which stops its sound and haptics).
    public func stop(_ id: EventID) {
        playingInline[id] = nil
        queue.removeAll { $0.id == id }
        if playing?.id == id { playing = queue.isEmpty ? nil : queue.removeFirst() }
    }

    /// Ends every show and forgets the queue.
    public func cancelAll() {
        queue.removeAll()
        playing = nil
        playingInline.removeAll()
    }

    @discardableResult
    private func enqueue(_ request: EffectRequest) -> Bool {
        if request.presentation == .inline {
            guard playingInline[request.id] == nil else { return false }
            playingInline[request.id] = request
            return true
        }
        guard playing != request, !queue.contains(request) else { return false }
        if playing == nil { playing = request } else if queue.count < Self.queueLimit { queue.append(request) } else { return false }
        return true
    }

    /// Plays `request` by itself and remembers it, unless the queue is full (it may play when its card is seen again).
    private func autoplay(_ request: EffectRequest) {
        guard enqueue(request) else { return }
        log.record(request.id)
    }
}

/// The effects that already played by themselves on this device, newest last (event IDs only, at most `limit`), so reopening
/// a chat or the app never replays one. Kept in `UserDefaults` (derived, rebuildable data: losing it only replays a few).
///
/// `device` is the one log every room's coordinator shares (main actor only), so an effect seen in one opening of a chat
/// doesn't play again in the next; tests make their own over a throwaway suite.
@MainActor
final class PlayedEffectsLog {
    static let device = PlayedEffectsLog(defaults: .standard)
    static let key = "halo.interactive.playedEffects"
    static let limit = 400

    private let defaults: UserDefaults
    private var order: [String]
    private var members: Set<String>

    init(defaults: UserDefaults) {
        self.defaults = defaults
        order = defaults.stringArray(forKey: Self.key) ?? []
        members = Set(order)
    }

    func contains(_ id: EventID) -> Bool { members.contains(id.rawValue) }

    func record(_ id: EventID) {
        guard members.insert(id.rawValue).inserted else { return }
        order.append(id.rawValue)
        if order.count > Self.limit {
            let dropped = order.prefix(order.count - Self.limit)
            order.removeFirst(dropped.count)
            members.subtract(dropped)
        }
        defaults.set(order, forKey: Self.key)
    }

    /// Forgets everything (tests only).
    func reset() {
        order.removeAll()
        members.removeAll()
        defaults.removeObject(forKey: Self.key)
    }
}
