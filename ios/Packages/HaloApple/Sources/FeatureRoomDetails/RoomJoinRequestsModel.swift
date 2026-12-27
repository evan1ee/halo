import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// The open requests to join one chat, for someone who may answer them.
@MainActor @Observable
public final class RoomJoinRequestsModel {
    /// Empty for people who may not answer: there is nothing they could do about them.
    public private(set) var requests: [RoomJoinRequest] = []
    public private(set) var answers = RoomJoinRequestAnswers.none
    /// Whether the requests are known: only then does an empty list mean that nobody asks.
    public private(set) var hasLoaded = false
    public private(set) var loadError: String?
    public private(set) var answerError: String?
    /// The request whose answer is on its way to the server.
    public private(set) var answering: RoomJoinRequest.ID?

    /// Answers the server confirmed. Sync takes the request away a moment later; until then it must not be offered again.
    private var answered: Set<RoomJoinRequest.ID> = []

    private let admin: any RoomAdminPort
    private let rooms: any RoomPort
    private let room: RoomID
    private let media: MediaLoader?

    public init(admin: any RoomAdminPort, rooms: any RoomPort, room: RoomID, media: MediaLoader? = nil) {
        self.admin = admin
        self.rooms = rooms
        self.room = room
        self.media = media
    }

    /// Keeps the list up to date until the calling task ends. Chat info and the page of requests take turns: the one that goes away
    /// is cancelled while the other starts, and must not write what it was still waiting for over what the other has read since.
    public func follow() async {
        loadError = nil
        let first = RoomJoinRequestAnswers(await admin.state(of: room))
        guard !Task.isCancelled else { return }
        answers = first
        do throws(HaloError) {
            for await current in try await admin.joinRequests(in: room) {
                // The level can have changed along with the list (the user was made a moderator, or no longer is one).
                let now = RoomJoinRequestAnswers(await admin.state(of: room))
                guard !Task.isCancelled else { return }
                answers = now
                requests = answers.isEmpty ? [] : current.filter { !answered.contains($0.id) }
                hasLoaded = true
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadError = HaloErrorCopy.message(for: error, during: .changeRoom)
        }
    }

    public func approve(_ request: RoomJoinRequest) async {
        guard answers.canApprove else { return }
        await answer(request, .approveJoinRequest) { [rooms, room] () async throws(HaloError) in
            try await rooms.invite([request.user], to: room)
        }
    }

    public func decline(_ request: RoomJoinRequest) async {
        guard answers.canDecline else { return }
        await answer(request, .declineJoinRequest) { [rooms, room] () async throws(HaloError) in
            try await rooms.removeMember(request.user, from: room, reason: nil)
        }
    }

    /// Only a request still on the list is answered: declining removes, so after somebody else approved it would throw a member out.
    private func answer(_ request: RoomJoinRequest, _ activity: HaloErrorCopy.Activity, _ send: () async throws(HaloError) -> Void) async {
        guard answering == nil, requests.contains(request) else { return }
        answering = request.id
        answerError = nil
        defer { answering = nil }
        do throws(HaloError) {
            try await send()
            answered.insert(request.id)
            requests.removeAll { $0.id == request.id }
        } catch {
            answerError = HaloErrorCopy.message(for: error, during: activity)
        }
    }

    public func dismissAnswerError() { answerError = nil }

    func avatarData(_ ref: MediaRef) async -> Data? {
        guard let media else { return nil }
        return try? await media.thumbnail(ref, width: 96, height: 96)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }
}
