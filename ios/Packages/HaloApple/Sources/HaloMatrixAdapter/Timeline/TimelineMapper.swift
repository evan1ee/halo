import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// Maps upstream timeline items to Halo's. Names that exist on both sides are written module-qualified.
enum TimelineMapper {
    static func map(_ update: MatrixRustSDK.TimelineDiff, ownUserID: String, handles: SendHandleStore? = nil) -> HaloDomain.TimelineDiff {
        HaloDomain.TimelineDiff(update) { map($0, ownUserID: ownUserID, handles: handles) }
    }

    static func map(_ item: MatrixRustSDK.TimelineItem, ownUserID: String, handles: SendHandleStore? = nil) -> HaloDomain.TimelineItem {
        let id = TimelineItemID(item.uniqueId().id)
        if let event = item.asEvent() { return HaloDomain.TimelineItem(id: id, content: .event(map(event, ownUserID: ownUserID, handles: handles))) }
        if let virtual = item.asVirtual() { return HaloDomain.TimelineItem(id: id, content: .virtual(map(virtual))) }
        return HaloDomain.TimelineItem(id: id, content: .event(
            HaloDomain.TimelineEvent(eventID: nil, sender: nil, senderName: nil, timestamp: Date(timeIntervalSince1970: 0), isOwn: false, kind: .unsupported)))
    }

    static func map(_ virtual: VirtualTimelineItem) -> VirtualItem {
        switch virtual {
        case .dateDivider(let ts): .dateDivider(date(ts))
        case .readMarker: .readMarker
        case .timelineStart: .timelineStart
        }
    }

    static func map(_ event: EventTimelineItem, ownUserID: String, handles: SendHandleStore? = nil) -> HaloDomain.TimelineEvent {
        var eventID: EventID?
        var localID: String?
        switch event.eventOrTransactionId {
        case .eventId(let raw): eventID = try? EventID(raw)
        case .transactionId(let raw): localID = raw
        }
        var senderName: String?
        var senderAvatar: MediaRef?
        if case .ready(let displayName, _, let avatarUrl, _, _) = event.senderProfile {
            senderName = displayName
            senderAvatar = MatrixRoomListPort.avatar(avatarUrl)
        }
        let senderID = try? UserID(event.sender)
        let ownID = try? UserID(ownUserID)
        let rawReceipts: [ReadReceiptEntry] = event.readReceipts.compactMap { userRaw, receipt in
            guard let uid = try? UserID(userRaw) else { return nil }
            return ReadReceiptEntry(userID: uid, timestamp: receipt.timestamp.map(date))
        }
        let normalizedReceipts = ReadReceiptPolicy.normalize(rawReceipts, ownUserID: ownID, sender: senderID)
        let interactive = InteractiveEventExtractor.envelope(of: event), life = LifeEventExtractor.content(of: event)
        return HaloDomain.TimelineEvent(
            eventID: eventID, sender: senderID, senderName: senderName,
            timestamp: date(event.timestamp), isOwn: event.isOwn, kind: kind(of: event.content, ownUserID: ownUserID),
            sendState: sendState(of: event.localSendState),
            reactions: event.reactions.map { reaction in
                ReactionSummary(key: reaction.key, count: reaction.senders.count, reactedByMe: reaction.senders.contains { $0.senderId == ownUserID })
            },
            replyTo: replyPreview(of: event.content), formattedBody: formattedHTML(of: event.content),
            localID: localID, senderAvatar: senderAvatar,
            readBy: normalizedReceipts.map(\.userID),
            readReceipts: normalizedReceipts,
            eventType: event.eventTypeRaw,
            sendFailure: failure(of: event, localID: localID, handles: handles),
            interactive: interactive, life: life, badgeNotice: HaloBadgeNoticeExtractor.notice(of: event),
            // Never cached: a device can be signed after it sent, and the SDK then maps the item again.
            origin: interactive == nil && life == nil ? .proven : EventOrigin(of: event),
            threadRoot: threadRoot(of: event.content), threadReplies: threadReplies(of: event.content))
    }

    static func threadRoot(of content: TimelineItemContent) -> EventID? {
        guard case .msgLike(let msgLike) = content else { return nil }
        return msgLike.threadRoot.flatMap { try? EventID($0) }
    }

    private static func threadReplies(of content: TimelineItemContent) -> Int {
        guard case .msgLike(let msgLike) = content, let summary = msgLike.threadSummary else { return 0 }
        return Int(clamping: summary.numReplies())
    }

    /// The HTML body of a text, notice or emote message, if the sender gave one in the standard format.
    static func formattedHTML(of content: TimelineItemContent) -> String? {
        guard case .msgLike(let msgLike) = content, case .message(let message) = msgLike.kind else { return nil }
        let formatted: FormattedBody? = switch message.msgType {
        case .text(let c): c.formatted
        case .notice(let c): c.formatted
        case .emote(let c): c.formatted
        default: nil
        }
        guard let formatted, case .html = formatted.format else { return nil }
        return formatted.body
    }

    /// The quoted message of a reply. Text-like originals give a snippet; anything else (not loaded, encrypted, media)
    /// leaves it `nil` rather than guessing.
    static func replyPreview(of content: TimelineItemContent) -> ReplyPreview? {
        guard case .msgLike(let msgLike) = content, let details = msgLike.inReplyTo, let id = try? EventID(details.eventId()) else { return nil }
        guard case .ready(let original, _, let profile, _, _) = details.event() else { return ReplyPreview(eventID: id, senderName: nil, snippet: nil) }
        var name: String?
        if case .ready(let displayName, _, _, _, _) = profile { name = displayName }
        var snippet: String?
        switch kind(of: original) {
        case .text(let body, _), .notice(let body, _), .emote(let body, _): snippet = body
        case .media(let attachment): snippet = attachment.body
        default: break
        }
        return ReplyPreview(eventID: id, senderName: name, snippet: snippet)
    }

    static func kind(of content: TimelineItemContent, ownUserID: String = "") -> TimelineEventKind {
        switch content {
        case .msgLike(let content): kind(of: content.kind, ownUserID: ownUserID)
        case .roomMembership(let userID, let displayName, let change, _):
            .membership(user: try? UserID(userID), displayName: displayName, change: map(change))
        case .callInvite, .rtcNotification: .call
        case .profileChange, .state: .otherState
        // A sticker the SDK can't parse (usually one sent without `info`, which other clients did and Halo did before
        // 2026-11-21) is still a sticker to the reader: shown as one that can't be displayed, not as an unknown event.
        case .failedToParseMessageLike(let type, _) where type == "m.sticker": .sticker(body: "", source: nil)
        default: .unsupported
        }
    }

    static func unknownMessageKind(body: String, messageBody: String, isEdited: Bool) -> TimelineEventKind {
        let fallback = body.isEmpty ? messageBody : body
        return fallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? .unsupported
            : .text(fallback, isEdited: isEdited)
    }

    static func kind(of kind: MsgLikeKind, ownUserID: String = "") -> TimelineEventKind {
        switch kind {
        case .message(let message):
            switch message.msgType {
            case .text: .text(message.body, isEdited: message.isEdited)
            case .notice: .notice(message.body, isEdited: message.isEdited)
            case .emote: .emote(message.body, isEdited: message.isEdited)
            case .image(let content):
                .media(MediaAttachment(
                    kind: .image, body: message.body, source: ref(content.source),
                    width: clampedInt(content.info?.width), height: clampedInt(content.info?.height),
                    mimeType: content.info?.mimetype, size: clampedInt(content.info?.size),
                    thumbnail: content.info?.thumbnailSource.map(ref), blurhash: content.info?.blurhash))
            case .video(let content):
                .media(MediaAttachment(
                    kind: .video, body: message.body, source: ref(content.source),
                    width: clampedInt(content.info?.width), height: clampedInt(content.info?.height),
                    mimeType: content.info?.mimetype, size: clampedInt(content.info?.size), duration: content.info?.duration,
                    thumbnail: content.info?.thumbnailSource.map(ref), blurhash: content.info?.blurhash,
                    caption: content.caption))
            case .audio(let content):
                .media(MediaAttachment(
                    kind: .audio, body: message.body, source: ref(content.source),
                    mimeType: content.info?.mimetype, size: clampedInt(content.info?.size),
                    duration: content.info?.duration ?? content.audio?.duration,
                    isVoice: content.voice != nil,
                    waveform: content.audio.flatMap { WaveformResampler.fromMSC1767($0.waveform) }))
            case .file(let content):
                .media(MediaAttachment(
                    kind: .file, body: message.body, source: ref(content.source),
                    mimeType: content.info?.mimetype, size: clampedInt(content.info?.size)))
            case .location(let content): .location(body: message.body, geoURI: content.geoUri)
            case .other(_, let body):
                // Unknown `m.room.message` `msgtype`: show the sender's Matrix spec fallback `body`.
                Self.unknownMessageKind(body: body, messageBody: message.body, isEdited: message.isEdited)
            default: .unsupported
            }
        case .sticker(let body, let info, let source):
            .sticker(
                body: body,
                source: ref(source),
                url: source.url(),
                info: StickerInfo(
                    width: clampedInt(info.width),
                    height: clampedInt(info.height),
                    mimeType: info.mimetype,
                    size: clampedInt(info.size)))
        case .redacted: .redacted
        case .unableToDecrypt(let message): .undecryptable(reason(of: message))
        case .poll(let question, let pollKind, let maxSelections, let answers, let votes, let endTime, _):
            mapPoll(
                question: question, kind: pollKind, maxSelections: maxSelections,
                answers: answers, votes: votes, ended: endTime != nil, ownUserID: ownUserID)
        case .liveLocation(let content):
            .liveLocation(LiveLocationDetails(
                isLive: content.isLive,
                startedAt: date(content.ts),
                timeoutMillis: content.timeoutMs,
                description: content.description,
                latestPoint: content.locations.last.map {
                    LiveLocationPoint(geoURI: $0.geoUri, timestamp: date($0.ts), description: $0.description)
                },
                updateCount: content.locations.count
            ))
        case .other: .unsupported
        }
    }

    private static func mapPoll(
        question: String, kind: PollKind, maxSelections: UInt64,
        answers: [PollAnswer], votes: [String: [String]], ended: Bool, ownUserID: String
    ) -> TimelineEventKind {
        let visibility: PollVisibility = kind == .undisclosed ? .undisclosed : .disclosed
        let options = answers.map { answer in
            let voters = votes[answer.id] ?? []
            return PollOption(
                id: answer.id, text: answer.text, votes: voters.count,
                selectedByMe: !ownUserID.isEmpty && voters.contains(ownUserID))
        }
        let uniqueVoters = Set(votes.values.flatMap { $0 }).count
        return .poll(PollDetails(
            question: question, options: options, visibility: visibility,
            maxSelections: max(1, Int(clamping: maxSelections)),
            totalVoters: uniqueVoters, ended: ended))
    }

    /// `nil` means the event came from the server.
    static func sendState(of state: EventSendState?) -> SendState {
        switch state {
        case nil, .sent: .sent
        case .notSentYet: .sending
        case .sendingFailed(_, let isRecoverable): .failed(recoverable: isRecoverable)
        }
    }

    /// Why an own message failed, remembered with its send handle so "send anyway" can act on it.
    static func failure(of event: EventTimelineItem, localID: String?, handles: SendHandleStore?) -> SendFailure? {
        guard case .sendingFailed(let error, _) = event.localSendState else { return nil }
        let failure = failure(of: error)
        if let localID, failure.canSendAnyway, let handle = event.lazyProvider.getSendHandle() { handles?.remember(localID: localID, handle: handle, error: error) }
        return failure
    }

    static func failure(of error: QueueWedgeError) -> SendFailure {
        switch error {
        case .insecureDevices(let map): .unverifiedDevices(users: map.keys.sorted().compactMap { try? UserID($0) })
        case .identityViolations(let users): .identityChanged(users: users.sorted().compactMap { try? UserID($0) })
        case .crossVerificationRequired: .needsVerification
        case .expiredAccessToken: .sessionExpired
        case .missingMediaContent: .mediaGone
        case .invalidMimeType, .genericApiError: .other
        }
    }

    static func reason(of message: EncryptedMessage) -> UTDReason {
        guard case .megolmV1AesSha2(_, let cause) = message else { return .unknown }
        // Every cause is named, without a `default`: one the SDK adds later must be given its own explanation.
        return switch cause {
        case .unknown: .unknown
        case .sentBeforeWeJoined: .sentBeforeJoining
        case .verificationViolation: .senderIdentityChanged
        case .unsignedDevice, .unknownDevice: .senderDeviceUnconfirmed
        case .historicalMessageAndBackupIsDisabled: .historyNotBackedUp
        case .historicalMessageAndDeviceIsUnverified: .historyNeedsVerification
        case .withheldForUnverifiedOrInsecureDevice: .withheldFromUnverifiedDevice
        case .withheldBySender: .withheldBySender
        case .malformed: .malformed
        }
    }

    static func map(_ change: MatrixRustSDK.MembershipChange?) -> HaloDomain.MembershipChange {
        switch change {
        case .joined, .invitationAccepted, .knockAccepted: .joined
        case .left: .left
        case .invited: .invited
        case .kicked: .kicked
        case .banned, .kickedAndBanned: .banned
        case .unbanned: .unbanned
        case .invitationRejected: .invitationRejected
        case .invitationRevoked: .invitationRevoked
        case .knocked: .knocked
        default: .other
        }
    }

    /// The opaque reference the media port later turns back into an upstream `MediaSource`.
    static func ref(_ source: MediaSource) -> MediaRef { MediaRef(token: source.toJson()) }

    static func clampedInt(_ value: UInt64?) -> Int? { value.map { Int(clamping: $0) } }

    static func date(_ timestamp: UInt64) -> Date { Date(timeIntervalSince1970: Double(timestamp) / 1000) }
}
