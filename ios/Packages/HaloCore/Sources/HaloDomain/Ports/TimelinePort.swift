import HaloFoundation

/// Opens the timeline of one room. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol TimelinePort: Sendable {
    /// Opens `room`'s timeline. Throws `.notFound` if the client doesn't know the room.
    func open(room: RoomID) async throws(HaloError) -> any TimelineSession

    /// Opens a thread timeline focused on `rootEvent` inside `room` (`TimelineFocus.thread`).
    func openThread(room: RoomID, rootEvent: EventID) async throws(HaloError) -> any TimelineSession

    /// Opens `room`'s timeline around `event` instead of at its newest message: any event of the room's history, loaded from the
    /// server when needed. Nothing that arrives later shows in it. Throws `.notFound` when the event doesn't exist or can't be seen.
    func openFocused(room: RoomID, event: EventID) async throws(HaloError) -> any TimelineSession

    /// Prepares the timelines of the rooms the user is most likely to open next (the top of the room list), so opening one
    /// shows its messages at once. Best effort: failures are ignored. Ports with nothing to prepare keep the default.
    func warm(_ rooms: [RoomID]) async

    /// Lets go of everything `warm` prepared (sign-out).
    func dropWarm() async
}

extension TimelineSession {
    public func addReaction(on event: EventID, key: String) async throws(HaloError) -> Bool { throw .unsupported("ADD_REACTION") }
    public func editHistory(of event: EventID) async throws(HaloError) -> [EditRevision] { throw .unsupported("EDIT_HISTORY") }
    public func latestEventID() async -> EventID? { nil }
    public func paginateForwards(count: UInt16) async throws(HaloError) -> Bool { true }
    public func startLiveLocation(duration: LiveLocationDuration) async throws(HaloError) -> EventID { throw .unsupported("LIVE_LOCATION") }
    public func sendLiveLocation(_ location: OutgoingLocation) async throws(HaloError) { throw .unsupported("LIVE_LOCATION") }
    public func stopLiveLocation() async throws(HaloError) { throw .unsupported("LIVE_LOCATION") }
}

extension TimelinePort {
    public func openThread(room: RoomID, rootEvent: EventID) async throws(HaloError) -> any TimelineSession {
        try await open(room: room)
    }
    public func openFocused(room: RoomID, event: EventID) async throws(HaloError) -> any TimelineSession { throw .unsupported("FOCUS") }
    public func warm(_ rooms: [RoomID]) async {}
    public func dropWarm() async {}
}

/// One open timeline. Closing (or dropping) it cancels every upstream subscription.
public protocol TimelineSession: Sendable {
    /// The timeline as lossless, ordered diffs (apply with `ListReducer`). The first element is a `.reset`
    /// or an `.append` onto an empty list; a new call starts over from such a state.
    func items() -> AsyncStream<TimelineDiff>

    /// The same diffs as `items()`, kept in the groups the source delivered them in, so a consumer can apply a whole group
    /// before it redraws. A group is never empty.
    func itemBatches() -> AsyncStream<[TimelineDiff]>

    /// Loads up to `count` older events. Returns `true` when the start of the room has been reached.
    func paginateBackwards(count: UInt16) async throws(HaloError) -> Bool

    /// Loads up to `count` newer events of a focused timeline. Returns `true` when there are none after the loaded ones; a live timeline
    /// always ends at the newest.
    func paginateForwards(count: UInt16) async throws(HaloError) -> Bool

    /// The people who can be mentioned: joined members of the room. Throws on failure.
    func members() async throws(HaloError) -> [RoomMember]

    /// Sends a plain-text or Markdown message. `mentions` are users named as `@name` in `text`; those still in the text become
    /// links in the formatted body and go into `m.mentions` (see `MentionFormatter`). It appears in `items()` at once as `.sending` (local echo) and turns
    /// `.sent` when the server confirms. Throws `.invalidInput("EMPTY_MESSAGE")` for blank text.
    func send(text: String, mentions: [Mention]) async throws(HaloError)

    /// Sends a message with optional `@mentions` and MSC2545 custom inline emoji (`:shortcode:`).
    func send(text: String, mentions: [Mention], emoticons: [CustomEmoticon]) async throws(HaloError)

    /// Who else is typing in the room, as the current set and then every change (latest value wins). Never contains
    /// the signed-in user.
    func typingUsers() -> AsyncStream<[UserID]>

    /// Tells the room the signed-in user is (or has stopped) typing. Callers throttle; the server expires a notice itself.
    func setTyping(_ isTyping: Bool) async throws(HaloError)

    /// Sends `text` as a reply to the confirmed event `event`. Same local-echo and error rules as `send(text:)`;
    /// an unknown event throws `.notFound`.
    func reply(to event: EventID, text: String, mentions: [Mention]) async throws(HaloError)

    /// Sends a reply with optional `@mentions` and MSC2545 custom inline emoji (`:shortcode:`).
    func reply(to event: EventID, text: String, mentions: [Mention], emoticons: [CustomEmoticon]) async throws(HaloError)

    /// Adds the signed-in user's reaction `key` to a confirmed event, or removes it if already there. Events that
    /// are still sending have no event ID yet and can't be reacted to.
    func toggleReaction(on event: EventID, key: String) async throws(HaloError)

    /// Adds the signed-in user's reaction `key` to a confirmed event only if they haven't reacted with it yet (unlike
    /// `toggleReaction`, never removes one). Returns `true` when a reaction was sent. Works for events that aren't in the loaded
    /// window. Sessions that can't tell throw `.unsupported`.
    func addReaction(on event: EventID, key: String) async throws(HaloError) -> Bool

    /// Replaces the text of the user's own message. Blank text throws `.invalidInput("EMPTY_MESSAGE")`; someone
    /// else's message throws `.forbidden`.
    func edit(event: EventID, newText: String) async throws(HaloError)

    /// The versions of an edited message, oldest first. Sessions that can't tell throw `.unsupported`.
    func editHistory(of event: EventID) async throws(HaloError) -> [EditRevision]

    /// Deletes (redacts) a message: the user's own, or someone else's when the room's power levels allow it (`redactionPermissions()`).
    /// The server decides: a message the user may not remove throws `.forbidden`.
    func delete(event: EventID) async throws(HaloError)

    /// What the signed-in user may redact in this room, from its power levels. Sessions that can't tell
    /// (or can't read the levels) answer `.ownOnly`: the user's own messages, never someone else's.
    func redactionPermissions() async -> RedactionPermissions

    /// Sends `sticker` as an `m.sticker` event. It is sent at once and has no local echo: it appears when the server confirms it, and a network failure throws (offline sending is not supported for stickers).
    func sendSticker(_ sticker: Sticker) async throws(HaloError)

    /// Uploads and sends `image` as an `m.image`. It appears as a local echo while uploading. Returns when the server has the
    /// message or throws. `.invalidInput` for an invalid image (see `OutgoingImage.validate`).
    func sendImage(_ image: OutgoingImage) async throws(HaloError)
    /// Uploads a file, audio or video clip unchanged and sends it as `m.file`, `m.audio` or `m.video`; returns when it is sent.
    /// `.invalidInput` for an invalid file (see `OutgoingFile.validate`).
    func sendFile(_ file: OutgoingFile) async throws(HaloError)
    /// Sends a static location as `m.location`. `.invalidInput` for coordinates out of range.
    func sendLocation(_ location: OutgoingLocation) async throws(HaloError)
    /// Starts sharing the signed-in user's live location (`beacon_info` with `live: true`).
    func startLiveLocation(duration: LiveLocationDuration) async throws(HaloError) -> EventID
    /// Publishes one live location update (`beacon` referencing the active `beacon_info`).
    func sendLiveLocation(_ location: OutgoingLocation) async throws(HaloError)
    /// Ends the signed-in user's active live location share (`beacon_info` with `live: false`).
    func stopLiveLocation() async throws(HaloError)
    /// Starts a poll (`m.poll.start`). `.invalidInput` for an invalid poll (see `OutgoingPoll.validate`).
    func createPoll(_ poll: OutgoingPoll) async throws(HaloError)
    /// Casts or changes the signed-in user's vote on a confirmed poll (`m.poll.response`).
    func votePoll(pollEventID: EventID, answers: [String]) async throws(HaloError)
    /// Ends the signed-in user's own poll (`m.poll.end`).
    func endPoll(pollEventID: EventID, fallbackText: String) async throws(HaloError)
    /// Sends an interactive message (docs/ARCHITECTURE_RATIONALE.md, ADR-0028) through the send queue: a root or a
    /// notify-update as `m.text` with its fallback body, mentions and the Halo object; an update as the silent
    /// `one.mbm.halo.interactive.update` event with an `m.reference` to its root. Returns once it is queued.
    func sendInteractive(_ message: OutgoingInteractive) async throws(HaloError)

    /// Sends a failed local echo again (`TimelineEvent.localID`). Throws `.notFound` if the echo is gone (it was sent or deleted meanwhile).
    func retrySend(localID: String) async throws(HaloError)

    /// Deletes a local echo that hasn't been sent (or is failed), so it is never sent. Throws `.notFound` if it already went out.
    func abortSend(localID: String) async throws(HaloError)

    /// The latest event ID in the room's timeline (including non-row events such as poll votes), used to cover trailing
    /// hidden events when the user has viewed the newest visible row.
    func latestEventID() async -> EventID?

    /// Event IDs currently pinned in the room (`m.room.pinned_events`).
    func pinnedEventIDs() async -> [EventID]

    /// Pins `event` in the room (`m.room.pinned_events`). Throws `.forbidden` when the user lacks permission.
    func pin(event: EventID) async throws(HaloError)

    /// Unpins `event` from the room (`m.room.pinned_events`). Throws `.forbidden` when the user lacks permission.
    func unpin(event: EventID) async throws(HaloError)

    /// The members of this room whose identity changed and wasn't accepted, now and as it changes. The signed-in user is left out.
    func identityAlerts() -> AsyncStream<[IdentityAlert]>

    /// Whose events in this room can't be told from the homeserver's word, now and as it changes (`IdentityChangePort.unaccepted`): unlike
    /// `identityAlerts`, the signed-in user is one of them while this device isn't verified. Nobody in a room that isn't encrypted.
    func unprovenSenders() -> AsyncStream<Set<UserID>>

    /// Accepts the contact's current identity: it is remembered and the alert ends. For a contact who had been verified this
    /// also drops the verification requirement (the person is told so first).
    func acceptIdentity(of user: UserID) async throws(HaloError)

    /// Sends a message that failed for an encryption reason after the person accepted the risk: the SDK trusts the devices
    /// (`SendFailure.unverifiedDevices`) or drops the verification requirement (`.identityChanged`) and sends again.
    /// Throws `.notFound` when the message is gone or didn't fail for such a reason.
    func sendAnyway(localID: String) async throws(HaloError)

    func close() async
}

extension TimelineSession {
    /// A session that only knows single diffs delivers each as its own group.
    public func itemBatches() -> AsyncStream<[TimelineDiff]> { relay(items()) { [[$0]] } }

    /// `items()` for a session whose source is grouped.
    public static func oneByOne(_ batches: AsyncStream<[TimelineDiff]>) -> AsyncStream<TimelineDiff> { relay(batches) { $0 } }

    public func redactionPermissions() async -> RedactionPermissions { .ownOnly }
    public func sendAnyway(localID: String) async throws(HaloError) { throw .unsupported("SEND_ANYWAY_NOT_SUPPORTED") }
    public func identityAlerts() -> AsyncStream<[IdentityAlert]> { AsyncStream { $0.finish() } }
    public func unprovenSenders() -> AsyncStream<Set<UserID>> { AsyncStream { $0.finish() } }
    public func acceptIdentity(of user: UserID) async throws(HaloError) { throw .unsupported("IDENTITY_NOT_SUPPORTED") }
    public func send(text: String) async throws(HaloError) { try await send(text: text, mentions: []) }
    public func send(text: String, mentions: [Mention], emoticons: [CustomEmoticon]) async throws(HaloError) {
        try await send(text: text, mentions: mentions)
    }
    public func reply(to event: EventID, text: String) async throws(HaloError) { try await reply(to: event, text: text, mentions: []) }
    public func reply(to event: EventID, text: String, mentions: [Mention], emoticons: [CustomEmoticon]) async throws(HaloError) {
        try await reply(to: event, text: text, mentions: mentions)
    }
    public func pinnedEventIDs() async -> [EventID] { [] }
    public func pin(event: EventID) async throws(HaloError) { throw .unsupported("PIN_NOT_SUPPORTED") }
    public func unpin(event: EventID) async throws(HaloError) { throw .unsupported("PIN_NOT_SUPPORTED") }
    public func votePoll(pollEventID: EventID, answers: [String]) async throws(HaloError) { throw .unsupported("POLL_VOTE") }
    public func endPoll(pollEventID: EventID, fallbackText: String) async throws(HaloError) { throw .unsupported("POLL_END") }
    public func sendInteractive(_ message: OutgoingInteractive) async throws(HaloError) { throw .unsupported("INTERACTIVE") }
}

/// Passes a lossless stream on, one input becoming any number of outputs; ending the output ends the input.
private func relay<Input: Sendable, Output: Sendable>(
    _ input: AsyncStream<Input>, _ transform: @escaping @Sendable (Input) -> [Output]
) -> AsyncStream<Output> {
    let (output, continuation) = AsyncStream<Output>.makeStream(bufferingPolicy: .unbounded)
    let task = Task {
        for await value in input {
            for element in transform(value) { continuation.yield(element) }
        }
        continuation.finish()
    }
    continuation.onTermination = { _ in task.cancel() }
    return output
}
