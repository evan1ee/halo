import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Other people's status emoji, fetched per person and kept in memory, and the end of one's own.
///
/// The app syncs with classic `/sync`, over which the SDK receives no profile changes, so a status is asked for again once
/// it is older than `lifetime` and a row that shows its owner appears.
@MainActor @Observable
public final class EmojiStatusDirectory {
    private var emojiStatuses: [UserID: EmojiStatus] = [:]
    /// Goes up when what was asked no longer counts as fresh; a row on screen asks again when it changes.
    public private(set) var round = 0
    @ObservationIgnored private var askedAt: [UserID: Date] = [:]
    /// Requests made per person: asking again can overtake one still on its way.
    @ObservationIgnored private var requests: [UserID: Int] = [:]
    @ObservationIgnored private var expiries: [UserID: Task<Void, Never>] = [:]
    @ObservationIgnored private var ownExpiry: Task<Void, Never>?
    @ObservationIgnored private let profiles: any ProfilePort
    @ObservationIgnored private let lifetime: TimeInterval
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async throws -> Void

    public init(
        profiles: any ProfilePort, lifetime: TimeInterval = 300, now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.profiles = profiles
        self.lifetime = lifetime
        self.now = now
        self.sleep = sleep
    }

    /// The emoji to draw; `nil` once it has ended, whether or not its owner's device has removed it.
    public func emoji(of user: UserID) -> String? { emojiStatuses[user]?.shownEmoji(at: now()) }

    /// Someone may have changed theirs while nobody looked (another account was on screen, the app was away, the chat
    /// was closed): everyone is asked about again, and what is shown stays until the answer.
    public func askAgain() {
        askedAt = [:]
        round += 1
    }

    /// Asks the server unless it was asked within `lifetime`. A failure keeps what is shown and counts as asked, so an
    /// offline chat doesn't ask again for every row that scrolls in.
    public func refresh(_ user: UserID) async {
        let time = now()
        if let last = askedAt[user], time.timeIntervalSince(last) < lifetime { return }
        askedAt[user] = time
        let request = requests[user, default: 0] + 1
        requests[user] = request
        do {
            let status = try await profiles.emojiStatus(of: user)
            guard requests[user] == request else { return }  // an older answer, arriving late
            if emojiStatuses[user] != status { emojiStatuses[user] = status }
            redraw(user, at: status?.expiresAt)
        } catch {
            return  // best-effort: a status is decoration; the name shows without a new one
        }
    }

    /// Removes one's own status from the server once it has ended, so that clients which don't read the end drop it too.
    /// Called when Halo comes to the front and after a change; while it stays open, a timer calls it at the end.
    public func reconcileOwn() async {
        ownExpiry?.cancel()
        ownExpiry = nil
        // Read again right before removing: another device may have set a new one.
        let current: EmojiStatus?
        do { current = try await profiles.ownEmojiStatus() } catch { return }  // best-effort: tried again at the next foreground
        guard let end = current?.expiresAt else { return }
        let left = end.timeIntervalSince(now())
        if left <= 0 {
            do { try await profiles.setOwnEmojiStatus(nil) } catch { return }  // best-effort: tried again at the next foreground
        } else {
            ownExpiry = Task { [weak self, sleep] in
                do { try await sleep(left) } catch { return }  // best-effort: cancelled by a newer status
                self?.ownExpiry = nil  // so the reconcile below doesn't cancel the task it runs in
                await self?.reconcileOwn()
            }
        }
    }

    /// An open chat only redraws for a change it observes, so the entry is removed when it ends.
    private func redraw(_ user: UserID, at end: Date?) {
        expiries.removeValue(forKey: user)?.cancel()
        guard let end else { return }
        let left = max(0, end.timeIntervalSince(now()))
        expiries[user] = Task { [weak self, sleep] in
            do { try await sleep(left) } catch { return }  // best-effort: cancelled by a newer status
            guard let self, self.emojiStatuses[user]?.isExpired(at: self.now()) == true else { return }
            self.emojiStatuses[user] = nil
        }
    }
}
