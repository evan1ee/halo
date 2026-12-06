import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// What a room's badge screens need from the app besides `HaloBadgeService`.
public struct HaloBadgeRoomEnvironment: Sendable {
    /// A person's name in the room, or nil: the screens then show the part of the ID before the colon.
    public var displayName: @Sendable (UserID, RoomID) async -> String?
    public var roomName: @Sendable (RoomID) async -> String?
    /// A new stream per call; yields whenever the room's timeline or state may have changed.
    public var changes: @MainActor @Sendable () -> AsyncStream<Void>

    public init(displayName: @escaping @Sendable (UserID, RoomID) async -> String? = { _, _ in nil },
                roomName: @escaping @Sendable (RoomID) async -> String? = { _ in nil },
                changes: @escaping @MainActor @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }) {
        self.displayName = displayName
        self.roomName = roomName
        self.changes = changes
    }
}

/// A room member an admin can pick in the award sheet, with whether they can get the badge now.
public struct HaloBadgeCandidate: Sendable, Hashable, Identifiable {
    public let id: UserID
    public let name: String
    public let eligibility: HaloBadgeEligibility
}

/// One room's badges: the viewer's collection, awards waiting for their answer and, for admins, management, awarding and
/// history. Everything shown comes from `HaloBadgeService.snapshot` (the reduced Matrix events), never from a local guess.
@MainActor @Observable
public final class HaloBadgeRoomViewModel {
    public enum Content: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    public let room: RoomID
    public private(set) var snapshot: HaloBadgeRoomSnapshot?
    public private(set) var content = Content.loading
    public private(set) var roomName: String?
    public private(set) var names: [UserID: String] = [:]
    /// True while an action is on its way.
    public private(set) var isWorking = false
    /// The last action's problem; nil once it went out.
    public var actionError: String?
    /// How the person's collection is ordered, and which badge it shows (nil: all).
    public var sort = HaloBadgeSort.newest
    public var badgeFilter: String?
    /// The badge the person just accepted: the collection welcomes it once, then clears this.
    public var recentlyCollected: HaloBadgeGrant.ID?

    let service: HaloBadgeService
    let environment: HaloBadgeRoomEnvironment

    public init(service: HaloBadgeService, room: RoomID, environment: HaloBadgeRoomEnvironment) {
        self.service = service
        self.room = room
        self.environment = environment
    }

    // MARK: Reading

    public var me: UserID? { snapshot?.viewer.user }
    public var isAdmin: Bool { snapshot?.viewer.isAdmin ?? false }
    /// "Set up Badges" is offered to a room creator (power 100) while any moderator could still anchor.
    public var canOfferSetUp: Bool { snapshot.map { $0.canSetUp && $0.restrictedToAdmins == false } ?? false }
    public var shelf: HaloBadgeShelf {
        guard let snapshot else { return HaloBadgeShelf.empty }
        return HaloBadgeCollection.shelf(of: snapshot.viewer.user, in: snapshot.visibleGrants, isMember: snapshot.members.contains(snapshot.viewer.user),
                                         sort: sort, badge: badgeFilter)
    }

    /// The badges the person holds here, for the collection's filter: one entry per badge, by name.
    public var heldBadges: [HaloBadgeRecord] {
        guard let snapshot else { return [] }
        let held = Set(HaloBadgeCollection.shelf(of: snapshot.viewer.user, in: snapshot.visibleGrants, isMember: true).current.map(\.badgeID))
        return badges.filter { held.contains($0.badgeID) }
    }

    /// Whether the badge was edited after this award: the award keeps the look and words it was given with.
    public func hasChanged(since grant: HaloBadgeGrant) -> Bool {
        guard let current = badge(grant.badgeID)?.current else { return false }
        return current.eventID != grant.definition.eventID
    }
    public var pending: [HaloBadgeGrant] { snapshot?.pending ?? [] }
    public var badges: [HaloBadgeRecord] { snapshot.map { HaloBadgeCollection.managed($0.state) } ?? [] }
    public var activeBadges: [HaloBadgeRecord] { badges.filter { !$0.isArchived } }
    public var problems: [HaloBadgeProblem] { snapshot?.state.problems ?? [] }
    /// Writes of this device still on their way (shown as "Sending…", never as done).
    public var inFlight: [HaloBadgeOutboxEntry] { snapshot?.inFlight ?? [] }

    public func badge(_ id: String) -> HaloBadgeRecord? { snapshot?.state.badges[id] }

    public func grant(_ id: HaloBadgeGrant.ID) -> HaloBadgeGrant? { snapshot?.visibleGrants.first { $0.id == id } }

    /// Every award of a badge, newest first (admins see all; others see only their own and accepted ones).
    public func history(of badgeID: String) -> [HaloBadgeGrant] {
        HaloBadgeCollection.history(of: badgeID, in: snapshot?.visibleGrants ?? [])
    }

    /// Another member's accepted badges in this room, for their profile.
    public func shelf(of user: UserID) -> HaloBadgeShelf {
        guard let snapshot else { return HaloBadgeShelf.empty }
        return HaloBadgeCollection.shelf(of: user, in: snapshot.visibleGrants, isMember: snapshot.members.contains(user))
    }

    /// Members the badge could go to, eligible first, then by name.
    public func candidates(for badgeID: String) -> [HaloBadgeCandidate] {
        guard let snapshot else { return [] }
        return snapshot.members.filter { $0 != snapshot.viewer.user }.map { member in
            HaloBadgeCandidate(id: member, name: name(of: member),
                               eligibility: HaloBadgeCollection.eligibility(of: member, for: badgeID, in: snapshot.state, members: snapshot.members,
                                                                            issuer: snapshot.viewer.user))
        }
        .sorted { lhs, rhs in
            if (lhs.eligibility == .eligible) != (rhs.eligibility == .eligible) { return lhs.eligibility == .eligible }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// Recipients of in-flight awards of a badge: shown as "Sending…" in its history.
    public func sending(of badgeID: String) -> [UserID] {
        inFlight.filter { $0.outgoing.type == .award && $0.outgoing.content["badge_id"]?.string == badgeID }
            .flatMap { $0.outgoing.content["recipients"]?.array?.compactMap(\.string) ?? [] }
            .compactMap { try? UserID($0) }  // best-effort: our own outbox only holds valid IDs
    }

    public func name(of user: UserID) -> String {
        if user == me { return String(localized: "You", bundle: .module) }
        return names[user] ?? String(user.rawValue.dropFirst().prefix { $0 != ":" })
    }

    // MARK: Loading

    public func load() async {
        do {
            let loaded = try await service.snapshot(of: room)
            snapshot = loaded
            content = .loaded
            if roomName == nil { roomName = await environment.roomName(room) }
            var people = loaded.members
            for grant in loaded.state.grants { people.insert(grant.issuer); people.insert(grant.recipient) }
            for record in loaded.state.badges.values { people.insert(record.createdBy) }
            for user in people where names[user] == nil && user != loaded.viewer.user {
                if let name = await environment.displayName(user, room) { names[user] = name }
            }
        } catch {
            if snapshot == nil { content = .failed(HaloErrorCopy.haloBadge(error)) }
        }
    }

    /// Finishes this device's queued writes, loads, then loads again on each change; ends when the task is cancelled.
    public func run() async {
        await service.resume()
        await load()
        for await _ in environment.changes() {
            await load()
        }
    }

    // MARK: Actions (each returns whether it went out)

    @discardableResult
    public func setUp() async -> Bool {
        await perform { model throws(HaloError) in try await model.service.setUp(in: model.room) }
    }

    @discardableResult
    public func create(name: String, description: String, template: HaloBadgeTemplate) async -> Bool {
        await perform { model throws(HaloError) in
            try await model.service.createBadge(name: name.trimmed, description: description.trimmed, artwork: .template(template), in: model.room)
        }
    }

    @discardableResult
    public func edit(_ badgeID: String, name: String, description: String, template: HaloBadgeTemplate) async -> Bool {
        await perform { model throws(HaloError) in
            try await model.service.editBadge(badgeID, name: name.trimmed, description: description.trimmed, artwork: .template(template), in: model.room)
        }
    }

    @discardableResult
    public func archive(_ badgeID: String) async -> Bool {
        await perform { model throws(HaloError) in try await model.service.archiveBadge(badgeID, in: model.room) }
    }

    @discardableResult
    public func award(_ badgeID: String, to recipients: [UserID], message: String) async -> Bool {
        await perform { model throws(HaloError) in try await model.service.award(badgeID, to: recipients, message: message, in: model.room) }
    }

    @discardableResult
    public func revoke(_ grant: HaloBadgeGrant, reason: String) async -> Bool {
        await perform { model throws(HaloError) in try await model.service.revoke(grant, reason: reason, in: model.room) }
    }

    @discardableResult
    public func respond(_ answer: HaloBadgeAnswer, to grant: HaloBadgeGrant) async -> Bool {
        let sent = await perform { model throws(HaloError) in try await model.service.respond(answer, to: grant) }
        if sent, answer == .accept { recentlyCollected = grant.id }
        return sent
    }

    private func perform(_ action: (HaloBadgeRoomViewModel) async throws(HaloError) -> Void) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        actionError = nil
        do {
            try await action(self)
        } catch {
            actionError = HaloErrorCopy.haloBadge(error)
            await load()
            return false
        }
        await load()
        return true
    }
}

/// Limits the forms enforce before sending (the wire checks them again).
public enum HaloBadgeLimits {
    public static let name = HaloBadgeProtocol.maximumNameLength
    public static let description = HaloBadgeProtocol.maximumDescriptionLength
    public static let message = HaloBadgeProtocol.maximumMessageLength
    public static let reason = HaloBadgeProtocol.maximumReasonLength
    public static let recipients = HaloBadgeProtocol.maximumRecipients
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
