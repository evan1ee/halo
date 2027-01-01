import Foundation
import HaloApplication
import HaloBotRendering
import HaloDomain
import HaloFoundation
import Observation

extension TimelineViewModel {
    func apply(_ status: TimelineCoordinator.Status) {
        switch status {
        case .idle, .opening:
            content = .opening
        case .live(var snapshot):
            snapshot.items = snapshot.items.doubting(snapshot.unprovenSenders)
            let previousTail = navigation.landed && !navigation.isFocused ? lastRowID : nil
            // A focused timeline is an excerpt: it says nothing about what was read or which messages are the newest.
            navigation.noteFocus(of: snapshot)
            if !navigation.isFocused { readTracker.update(items: snapshot.items) }
            lastItems = snapshot.items

            let scan = scanSnapshot(snapshot.items)
            readerProfiles = scan.profiles
            reminders.noteDeleted(in: snapshot.items)
            transcripts.noteDeleted(in: snapshot.items)
            senderNames = scan.senderNames

            let rows = buildRows(snapshot.items)
            // A photo you sent changes its reference when the server confirms it: the picture on screen becomes the entry
            // for the new reference, so nothing is loaded again.
            mediaState.adoptChangedPhotoReferences(rows: rows)
            navigation.place(rows, of: snapshot, hasMessage: scan.hasMessage)
            if !navigation.isFocused {
                reportOwnMessage(newest: scan.newestOwn)
                interactive.update(rows: rows, previousTail: previousTail)
                if !interactive.pending.isEmpty { interactive.reconcile(Self.interactiveEvents(snapshot.items)) }
                if cards.hasPendingSteps { cards.reconcile(Self.interactiveEvents(snapshot.items)) }
            }
            reevaluateSeen()
            typingText = Self.typingText(snapshot.typing, names: scan.senderNames)
            identityNotices = Self.identityNotices(snapshot.identityAlerts, names: scan.senderNames)
            entries = TimelineEntry.entries(for: rows)
            content = .live(
                rows: rows,
                isPaginating: snapshot.isPaginating,
                canLoadEarlier: !snapshot.reachedStart,
                paginationError: snapshot.paginationError.map { _ in String(localized: "Couldn't load earlier messages.", bundle: .module) })
        case .failed(let error):
            content = .failed(HaloErrorCopy.message(for: error, during: .openTimeline))
        }
        noteIfShowable()
    }

    /// The device was verified, or got its keys: unreadable messages are explained again. No other row changes.
    func noteEncryption(_ status: EncryptionStatus) {
        guard status != encryptionStatus else { return }
        encryptionStatus = status
        guard case .live(_, let isPaginating, let canLoadEarlier, let paginationError) = content,
              lastItems.contains(where: { Self.unreadableReason(of: $0) != nil }) else { return }
        let rows = buildRows(lastItems)
        entries = TimelineEntry.entries(for: rows)
        content = .live(rows: rows, isPaginating: isPaginating, canLoadEarlier: canLoadEarlier, paginationError: paginationError)
    }

    private static func unreadableReason(of item: TimelineItem) -> UTDReason? {
        if case .event(let event) = item.content, case .undecryptable(let reason) = event.kind { reason } else { nil }
    }

    private struct SnapshotScan {
        var profiles: [UserID: (name: String?, avatar: MediaRef?)] = [:]
        var senderNames: [UserID: String] = [:]
        var hasMessage = false
        var newestOwn: (id: EventID, time: Date)?
    }

    /// Single linear pass over `items` collecting profiles, sender names, poll reconciliation, message presence, and newest own event.
    private func scanSnapshot(_ items: [TimelineItem]) -> SnapshotScan {
        var result = SnapshotScan()
        let checkPolls = !pendingPollVotes.isEmpty || !endingPolls.isEmpty
        for item in items {
            guard case .event(let event) = item.content else { continue }
            if let sender = event.sender {
                if let name = event.senderName { result.senderNames[sender] = name }
                if !event.isOwn, event.senderName != nil || event.senderAvatar != nil {
                    result.profiles[sender] = (event.senderName, event.senderAvatar)
                }
            }
            if event.isOwn, let id = event.eventID {
                result.newestOwn = (id, event.timestamp)
            }
            switch event.kind {
            case .text, .notice, .emote, .media, .sticker:
                result.hasMessage = true
            case .poll(let details) where checkPolls:
                if let id = event.eventID {
                    if let pending = pendingPollVotes[id],
                       details.ended || Set(details.ownSelectedIDs) == Set(pending) {
                        pendingPollVotes.removeValue(forKey: id)
                    }
                    if details.ended {
                        endingPolls.remove(id)
                    }
                }
            default:
                break
            }
        }
        return result
    }

    /// Sending a message means the user has read up to it: once the newest own message (in
    /// timeline order, not by timestamp) has a server event ID it becomes the read position.
    func reportOwnMessage(_ items: [TimelineItem]) {
        guard isPresented, receipts != nil, room != nil else { return }
        var newest: (id: EventID, time: Date)?
        for item in items {
            guard case .event(let event) = item.content, event.isOwn, let id = event.eventID else { continue }
            newest = (id, event.timestamp)
        }
        reportOwnMessage(newest: newest)
    }

    func reportOwnMessage(newest: (id: EventID, time: Date)?) {
        guard isPresented, let receipts, let room, let newest, newest.id != reportedOwn else { return }
        reportedOwn = newest.id
        Task { await receipts.reportSeen(room: room, event: newest.id, timestamp: newest.time, advancesOrder: true) }
    }

    /// One notice per contact, named from the timeline's senders (a user without one is shown by user ID).
    static func identityNotices(_ alerts: [IdentityAlert], items: [TimelineItem]) -> [IdentityNotice] {
        guard !alerts.isEmpty else { return [] }
        return identityNotices(alerts, names: senderNames(items))
    }

    static func identityNotices(_ alerts: [IdentityAlert], names: [UserID: String]) -> [IdentityNotice] {
        guard !alerts.isEmpty else { return [] }
        return alerts.map { alert in
            let name = names[alert.user] ?? alert.user.rawValue
            switch alert.kind {
            case .changed:
                return IdentityNotice(user: alert.user, isSerious: false, text: String(localized: "\(name)'s security identity changed. They may have a new device, or someone else may be pretending to be them. Messages you send now go to the new identity.", bundle: .module), actionTitle: String(localized: "Accept", bundle: .module))
            case .verifiedBefore:
                return IdentityNotice(user: alert.user, isSerious: true, text: String(localized: "\(name) was verified, and now has a different identity. Check with them another way before you send anything private.", bundle: .module), actionTitle: String(localized: "Trust the new identity", bundle: .module))
            }
        }
    }

    /// Names come from the timeline's senders; a user without one is shown by user ID (never invented).
    static func typingText(_ users: [UserID], items: [TimelineItem]) -> String? {
        guard !users.isEmpty else { return nil }
        return typingText(users, names: senderNames(items))
    }

    static func typingText(_ users: [UserID], names: [UserID: String]) -> String? {
        guard !users.isEmpty else { return nil }
        let labels = users.map { names[$0] ?? $0.rawValue }
        switch labels.count {
        case 1: return String(localized: "\(labels[0]) is typing…", bundle: .module)
        case 2: return String(localized: "\(labels[0]) and \(labels[1]) are typing…", bundle: .module)
        default: return String(localized: "Several people are typing…", bundle: .module)
        }
    }

    nonisolated static let settingsText = String(localized: "The room was updated", bundle: .module)

    /// Messages from the same person within this time of their previous one form a group (one name and picture).
    static let runGap: TimeInterval = 5 * 60

    func plainSource(_ event: TimelineEvent, _ body: String) -> TimelineRow.Source {
        .init(sender: event.sender?.rawValue, eventID: event.eventID?.rawValue, body: body, formattedBody: event.formattedBody)
    }

    static func localpart(_ user: UserID) -> String {
        let raw = user.rawValue
        return raw.hasPrefix("@") ? String(raw.dropFirst().prefix { $0 != ":" }) : raw
    }

    /// Narrow external dependency fingerprint for one row: only changes that actually affect `item`
    /// invalidate its cached row (day rollover for date dividers, reader profiles for
    /// that event's readers, sender names for that event's send failure, this device's encryption status for an unreadable
    /// message).
    private func rowContext(for item: TimelineItem, dayStart: Date) -> Int {
        switch item.content {
        case .virtual(.dateDivider):
            var hasher = Hasher()
            hasher.combine(dayStart)
            return hasher.finalize()
        case .virtual(.readMarker), .virtual(.timelineStart):
            return 0
        case .event(let event):
            var hasher = Hasher()
            if !event.readReceipts.isEmpty {
                for receipt in event.readReceipts {
                    hasher.combine(receipt.userID)
                    if let profile = readerProfiles[receipt.userID] {
                        hasher.combine(profile.name)
                        hasher.combine(profile.avatar?.token)
                    }
                }
            }
            if case .failed = event.sendState, let failure = event.sendFailure {
                switch failure {
                case .unverifiedDevices(let users), .identityChanged(let users):
                    for user in users {
                        hasher.combine(user)
                        hasher.combine(senderNames[user])
                    }
                case .needsVerification, .sessionExpired, .mediaGone, .other:
                    break
                }
            }
            if case .undecryptable = event.kind {
                hasher.combine(encryptionStatus)
            }
            return hasher.finalize()
        }
    }

    /// Maps every item to its row in one pass, reusing cached rows, and shapes the list:
    /// - A message that directly follows the same person's previous one (nothing between, within `runGap`) continues its group:
    ///   the name and picture show once, the time under the last message.
    /// - Unnamed room-setting changes (creation, power levels, join rules …) show once per stretch of room events. Membership
    ///   changes in between stay visible and don't start a new stretch.
    ///
    /// The tests compare it with the same two rules applied one after the other (`TimelineRowOracle`).
    /// The "New messages" line tells where to start reading. Someone at the newest message sees what arrives: for them it came
    /// and went within a second, moving the messages twice. One that is already shown stays until the chat is read.
    private var showsNewMessagesLine: Bool {
        if navigation.cameForNewMessage { return false }
        guard navigation.landed, navigation.isAtBottom, !navigation.isFocused else { return true }
        guard case .live(let rows, _, _, _) = content else { return true }
        return rows.contains { $0.style == .marker }
    }

    func buildRows(_ items: [TimelineItem]) -> [TimelineRow] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = dateFormatter.timeZone
        let dayStart = calendar.startOfDay(for: now())

        var nextCache: [TimelineItemID: RowCacheEntry] = [:]
        nextCache.reserveCapacity(items.count)
        var rows: [TimelineRow] = []
        rows.reserveCapacity(items.count)

        let interactive = Self.interactiveState(items)
        let lifeRevisions = Self.lifeRevisions(items)
        // Inside a thread everything is a reply, so nothing is marked.
        let threads = coordinator.threadRoot == nil
            ? ThreadMarkers(items: items, reachesNewest: !navigation.isFocused || navigation.focusReachedEnd) : nil
        let isMessageStyle: (TimelineRow.Style) -> Bool = { $0 == .message || $0 == .ownMessage || $0 == .placeholder }
        var stretchHasSettings = false
        var prevEvent: TimelineEvent?
        var prevStyle: TimelineRow.Style?

        for item in items {
            // Interactive Message updates have no row: their root's card shows them (ADR-0028). Grouping state is left
            // untouched, so messages on either side of a hidden update still form one run.
            if case .event(let event) = item.content, event.isInteractiveUpdate { continue }
            // Coin's ledger events are data for the wallet, not messages; the transfer notice is what the chat shows.
            if case .event(let event) = item.content, CoinEventType.isProtocolEvent(event.eventType) { continue }
            if item.content == .virtual(.readMarker), !showsNewMessagesLine { continue }
            let isSettings: Bool
            let isRoomEvent: Bool
            let currentEvent: TimelineEvent?
            if case .event(let event) = item.content {
                currentEvent = event
                isSettings = event.kind == .otherState
                if case .membership = event.kind { isRoomEvent = true } else { isRoomEvent = isSettings }
            } else {
                currentEvent = nil
                isSettings = false
                isRoomEvent = false
            }

            if !isRoomEvent { stretchHasSettings = false }
            if isSettings {
                if stretchHasSettings {
                    // Collapsed duplicate `.otherState`: keeps `.state` as the immediately preceding style for run grouping.
                    prevEvent = currentEvent
                    prevStyle = .state
                    continue
                }
                stretchHasSettings = true
            }

            let context = rowContext(for: item, dayStart: dayStart)
            var built: TimelineRow
            if let hit = rowCache[item.id], hit.item == item, hit.context == context {
                nextCache[item.id] = hit
                built = hit.row
            } else {
                rowsMapped += 1
                let made = row(item)
                nextCache[item.id] = RowCacheEntry(item: item, context: context, row: made)
                built = made
            }

            if let interactive, let id = currentEvent?.eventID {
                built.interactive = interactive[id]
            } else if let event = currentEvent, event.eventID == nil, let envelope = event.interactive {
                built.interactive = InteractiveTimelineState.pendingObject(for: envelope)
            }
            built.isUnproven = currentEvent?.isUnproven ?? false
            if let event = currentEvent, !built.isUnproven, let step = Self.cardStep(of: event, in: interactive) { built.cardStep = step }
            if let notice = currentEvent?.badgeNotice { built.badgeNotice = notice }
            if let event = currentEvent, let life = event.life {
                built.life = life
                if let lifeRevisions, case .snapshot(let snapshot) = life, let sender = event.sender?.rawValue {
                    built.lifeSuperseded = (lifeRevisions[.init(sender: sender, snapshotID: snapshot.id)] ?? 0) > snapshot.revision
                }
            }

            if let threads, let event = currentEvent {
                built.threadRoot = event.threadRoot
                built.startsThreadStretch = event.threadRoot != nil && event.threadRoot != prevEvent?.threadRoot
                if let id = event.eventID {
                    built.threadReplies = threads.replies(to: id)
                    built.threadFaces = threads.repliers(to: id, limit: TimelineRow.maxThreadFaces).map {
                        .init(id: $0.user.rawValue, name: $0.name ?? Self.localpart($0.user), avatar: $0.avatar)
                    }
                }
            }

            if isMessageStyle(built.style),
               let prevStyle, prevStyle == built.style,
               let event = currentEvent, let previous = prevEvent,
               let sender = event.sender, sender == previous.sender,
               event.timestamp.timeIntervalSince(previous.timestamp) < Self.runGap,
               !rows.isEmpty {
                built.continuesRun = true
                rows[rows.count - 1].endsRun = false
            }

            prevEvent = currentEvent
            prevStyle = built.style
            rows.append(built)
        }
        // Only the latest message in the conversation indicates read status inline; older messages
        // keep their reader lists for Message Info. Focused excerpts that don't reach the room tail
        // never mark an intermediate row as the latest message.
        let latestReceiptIndex: Int? = (!navigation.isFocused || navigation.focusReachedEnd)
            ? rows.lastIndex(where: { [.message, .ownMessage, .notice, .emote].contains($0.style) })
            : nil
        for index in rows.indices {
            rows[index].showsReadStatus = (index == latestReceiptIndex)
        }
        Self.offerUnlocking(in: &rows)
        rowCache = nextCache
        return rows
    }

    /// One button per action for a run of unreadable messages, on the newest that needs it: that is where a chat opens, and
    /// older pages loaded above don't move it. Room events, day separators and deleted messages don't end a run.
    private static func offerUnlocking(in rows: inout [TimelineRow]) {
        var offered: Set<UnreadableMessage.Action> = []
        for index in rows.indices.reversed() {
            if let action = rows[index].unreadable?.action {
                rows[index].unlockAction = offered.insert(action).inserted ? action : nil
            } else if rows[index].isConversation, rows[index].placeholder == nil {
                offered = []
            }
        }
    }

    /// The newest LifeShare revision per sender and snapshot (ADR-0029); `nil` when the snapshot holds no
    /// LifeShare message, so other rooms pay one pass.
    static func lifeRevisions(_ items: [TimelineItem]) -> [LifeRevisionIndex.Key: Int]? {
        var entries: [(sender: String, snapshot: LifeSnapshot)] = []
        for item in items {
            guard case .event(let event) = item.content, event.origin.counts, case .snapshot(let snapshot) = event.life, let sender = event.sender else { continue }
            entries.append((sender.rawValue, snapshot))
        }
        return entries.isEmpty ? nil : LifeRevisionIndex.latest(entries)
    }

    /// The interactive objects of a snapshot (ADR-0028); `nil` when it holds none, so plain rooms pay one pass.
    static func interactiveState(_ items: [TimelineItem]) -> InteractiveTimelineState? {
        let events = interactiveEvents(items)
        return events.isEmpty ? nil : InteractiveTimelineState(events)
    }

    /// The card step an event is, when it is a notify-update of a card with a known operation.
    static func cardStep(of event: TimelineEvent, in state: InteractiveTimelineState?) -> TimelineRow.CardStep? {
        guard let envelope = event.interactive, envelope.role == .notifyUpdate, envelope.kind == CardModule.kind,
              let name = envelope.op, let op = CardModule.Op(rawValue: name), let root = envelope.relatesTo
        else { return nil }
        var title: String?, isApplied = true
        if case .card(let card)? = state?[root] {
            title = card.root.title
            isApplied = event.eventID.map { id in card.history.contains { $0.eventID == id } } ?? true
        }
        var step = TimelineRow.CardStep(op: op, root: root, actor: event.sender, cardTitle: title,
                                        note: InteractiveCodec.data(CardModule.OperationData.self, from: envelope)?.note)
        step.isApplied = isApplied
        return step
    }

    static func interactiveEvents(_ items: [TimelineItem]) -> [InteractiveEvent] {
        var events: [InteractiveEvent] = []
        for item in items {
            guard case .event(let event) = item.content, let envelope = event.interactive,
                  let id = event.eventID, let sender = event.sender else { continue }
            let milliseconds = Int64((event.timestamp.timeIntervalSince1970 * 1_000).rounded())
            events.append(InteractiveEvent(eventID: id, sender: sender, timestamp: milliseconds, envelope: envelope,
                                           isRedacted: event.kind == .redacted, origin: event.origin))
        }
        return events
    }

    func row(_ item: TimelineItem) -> TimelineRow {
        var row = baseRow(item)
        if case .event(let event) = item.content {
            if !event.isOwn { row.avatar = event.senderAvatar }
            row.senderID = event.sender?.rawValue
            row.timestamp = event.timestamp
            row.eventType = event.eventType
            switch event.kind {
            case .text(_, true), .notice(_, true), .emote(_, true): row.isEdited = true
            default: break
            }
            let normalizedReceipts = ReadReceiptPolicy.normalize(event.readReceipts, ownUserID: nil, sender: event.sender)
            if event.isOwn, row.style == .ownMessage {
                // Every kind of own message (text, photo, file, sticker, location, poll) reports its send state the same way.
                row.delivery = TimelineRow.Delivery(sendState: event.sendState, readCount: normalizedReceipts.count)
                row.status = Self.status(of: event.sendState, failure: event.sendFailure, names: senderNames)
                row.failedLocalID = Self.failedID(event)
                row.canSendAnyway = event.sendFailure?.canSendAnyway == true && row.failedLocalID != nil
            }
            // Read receipts appear under BOTH own and others' confirmed messages.
            if [.ownMessage, .message, .notice, .emote].contains(row.style), event.sendState == .sent {
                row.seenBy = normalizedReceipts.count
                row.allReaders = normalizedReceipts.map { entry in
                    let known = readerProfiles[entry.userID]
                    return TimelineRow.Reader(
                        id: entry.userID.rawValue,
                        name: known?.name ?? Self.localpart(entry.userID),
                        avatar: known?.avatar,
                        readAt: entry.timestamp
                    )
                }
            }
            if [.message, .ownMessage, .placeholder].contains(row.style) { row.time = timeFormatter.string(from: event.timestamp) }
        }
        return row
    }

    /// The day divider, the way Messages titles days: "Today", "Yesterday", the weekday for the past week,
    /// then the day and month this year and the full date before that.
    static func dayTitle(_ date: Date, now: Date, formatter: DateFormatter) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = formatter.timeZone
        calendar.locale = formatter.locale
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Today", bundle: .module) }
        let startOfToday = calendar.startOfDay(for: now)
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday", bundle: .module)
        }
        let style = Date.FormatStyle(locale: formatter.locale, calendar: calendar, timeZone: formatter.timeZone)
        if let weekAgo = calendar.date(byAdding: .day, value: -6, to: startOfToday), date >= weekAgo, date < startOfToday {
            return date.formatted(style.weekday(.wide))
        }
        if calendar.isDate(date, equalTo: now, toGranularity: .year) {
            return date.formatted(style.weekday(.abbreviated).day().month(.abbreviated))
        }
        return formatter.string(from: date)
    }

    func baseRow(_ item: TimelineItem) -> TimelineRow {
        let id = item.id.rawValue
        switch item.content {
        case .virtual(.dateDivider(let date)):
            return TimelineRow(id: id, style: .divider, sender: nil, text: Self.dayTitle(date, now: now(), formatter: dateFormatter))
        case .virtual(.readMarker):
            return TimelineRow(id: id, style: .marker, sender: nil, text: String(localized: "New messages", bundle: .module))
        case .virtual(.timelineStart):
            return TimelineRow(id: id, style: .state, sender: nil, text: String(localized: "This is the start of the conversation.", bundle: .module))
        case .event(let event):
            let name = event.senderName ?? event.sender.map { $0.rawValue } ?? String(localized: "Unknown", bundle: .module)
            switch event.kind {
            case .text(let body, let edited):
                let parsedRich = event.formattedBody.map { RichTextParser.parse($0, edited: edited) }
                return TimelineRow(
                    id: id, style: event.isOwn ? .ownMessage : .message, sender: name, text: body,
                    status: Self.status(of: event.sendState), eventID: event.eventID, isOwn: event.isOwn,
                    reactions: Self.chips(event.reactions), reply: Self.reply(event.replyTo),
                    styled: event.formattedBody.map { HTMLText.attributed($0) },
                    richText: parsedRich?.needsRichRendering == true ? parsedRich : nil,
                    failedLocalID: Self.failedID(event),
                    forwardPayload: .text(body),
                    source: .init(sender: event.sender?.rawValue, eventID: event.eventID?.rawValue, body: body, formattedBody: event.formattedBody))
            case .notice(let body, let edited):
                let parsedRich = event.formattedBody.map { RichTextParser.parse($0, edited: edited) }
                return TimelineRow(
                    id: id, style: .notice, sender: name, text: body,
                    eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions),
                    styled: event.formattedBody.map { HTMLText.attributed($0) },
                    richText: parsedRich?.needsRichRendering == true ? parsedRich : nil,
                    forwardPayload: .text(body),
                    source: plainSource(event, body))
            case .emote(let body, let edited):
                let parsedRich = event.formattedBody.map { RichTextParser.parse($0, edited: edited) }
                return TimelineRow(
                    id: id, style: .emote, sender: name, text: "\(name) \(body)",
                    eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions),
                    styled: event.formattedBody.map { HTMLText.attributed($0) },
                    richText: parsedRich?.needsRichRendering == true ? parsedRich : nil,
                    forwardPayload: .text(body),
                    source: plainSource(event, body))
            case .media(let attachment):
                let style: TimelineRow.Style = event.isOwn ? .ownMessage : .message
                if attachment.kind == .image, let source = attachment.source {
                    let ratio = Self.aspectRatio(width: attachment.width, height: attachment.height)
                    let caption = TimelineRow.looksLikeFilename(attachment.body) ? nil : attachment.body
                    let filename = TimelineRow.looksLikeFilename(attachment.body) ? attachment.body : "photo.jpg"
                    return TimelineRow(
                        id: id, style: style, sender: name, text: attachment.body,
                        image: .init(
                            ref: source, aspectRatio: ratio, blurhash: attachment.blurhash,
                            thumbnailRef: attachment.thumbnail, isOwn: event.isOwn),
                        eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions),
                        forwardPayload: .image(
                            ref: source, filename: filename, mimeType: attachment.mimeType,
                            width: attachment.width, height: attachment.height, caption: caption),
                        source: plainSource(event, attachment.body))
                }
                if attachment.kind == .audio, let source = attachment.source {
                    let label = attachment.isVoice ? String(localized: "[Voice message]", bundle: .module) : String(localized: "[Audio] \(attachment.body)", bundle: .module)
                    return TimelineRow(
                        id: id, style: style, sender: name, text: label, eventID: event.eventID, isOwn: event.isOwn,
                        reactions: Self.chips(event.reactions),
                        audio: .init(
                            ref: source, name: attachment.body, mimeType: attachment.mimeType, size: attachment.size,
                            duration: attachment.duration, isVoice: attachment.isVoice, waveform: attachment.waveform),
                        forwardPayload: .audio(
                            ref: source, filename: attachment.body, mimeType: attachment.mimeType,
                            duration: attachment.duration, isVoice: attachment.isVoice, waveform: attachment.waveform),
                        source: plainSource(event, attachment.body))
                }
                if attachment.kind == .video, let source = attachment.source {
                    let ratio = VideoDisplayMetrics.aspectRatio(width: attachment.width, height: attachment.height)
                    let caption = VideoDisplayMetrics.caption(body: attachment.body, explicitCaption: attachment.caption)
                    let label = caption.map { String(localized: "[Video] \($0)", bundle: .module) } ?? String(localized: "[Video] \(attachment.body)", bundle: .module)
                    let poster: TimelineRow.Image? = attachment.thumbnail.map {
                        .init(ref: $0, aspectRatio: ratio, blurhash: attachment.blurhash, isOwn: event.isOwn)
                    }
                    return TimelineRow(
                        id: id, style: style, sender: name, text: label, eventID: event.eventID, isOwn: event.isOwn,
                        reactions: Self.chips(event.reactions),
                        video: .init(
                            ref: source, filename: attachment.body, caption: caption, mimeType: attachment.mimeType,
                            size: attachment.size, duration: attachment.duration, aspectRatio: ratio,
                            thumbnail: poster, blurhash: attachment.blurhash, isOwn: event.isOwn),
                        forwardPayload: .video(
                            ref: source, filename: attachment.body, mimeType: attachment.mimeType,
                            duration: attachment.duration, width: attachment.width, height: attachment.height,
                            caption: caption, thumbnailRef: attachment.thumbnail),
                        source: plainSource(event, attachment.body))
                }
                let label = "[\(Self.label(attachment.kind))] \(attachment.body)"
                guard let source = attachment.source else { return TimelineRow(id: id, style: style, sender: name, text: label) }
                return TimelineRow(
                    id: id, style: style, sender: name, text: label, eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions),
                    file: .init(kind: attachment.kind, name: attachment.body, detail: Self.fileDetail(attachment), ref: source, size: attachment.size,
                        thumbnail: attachment.kind == .video ? attachment.thumbnail.map {
                            .init(ref: $0, aspectRatio: Self.aspectRatio(width: attachment.width, height: attachment.height), blurhash: attachment.blurhash)
                        } : nil),
                    forwardPayload: .file(ref: source, filename: attachment.body, mimeType: attachment.mimeType),
                    source: plainSource(event, attachment.body))
            case .sticker(let body, let source, let url, let info):
                guard let source else {
                    return TimelineRow(
                        id: id, style: event.isOwn ? .ownMessage : .message, sender: name,
                        text: body.isEmpty ? String(localized: "Sticker (can't be shown)", bundle: .module) : String(localized: "[Sticker] \(body)", bundle: .module), eventID: event.eventID, isOwn: event.isOwn)
                }
                let forward: ForwardPayload? = url.flatMap { $0.hasPrefix("mxc://") ? .sticker(body: body, url: $0, info: info) : nil }
                return TimelineRow(
                    id: id, style: event.isOwn ? .ownMessage : .message, sender: name, text: body, image: .init(ref: source, aspectRatio: 1),
                    eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions), isSticker: true,
                    forwardPayload: forward, source: plainSource(event, body))
            case .redacted:
                return TimelineRow(id: id, style: .placeholder, sender: name, text: String(localized: "Message deleted", bundle: .module), isOwn: event.isOwn, placeholder: .deleted)
            case .undecryptable(let reason):
                let unreadable = UnreadableMessagePolicy.explain(reason, status: encryptionStatus)
                var row = TimelineRow(id: id, style: .placeholder, sender: name, text: Self.text(for: unreadable.kind, isOwn: event.isOwn), isOwn: event.isOwn, placeholder: .unreadable)
                row.unreadable = unreadable
                return row
            case .membership(_, let displayName, let change):
                let who = displayName ?? name
                return TimelineRow(id: id, style: .state, sender: nil, text: "\(who) \(Self.phrase(change))")
            case .location(let body, let geoURI):
                let text = "📍 \(body.isEmpty ? String(localized: "Shared location", bundle: .module) : body)"
                let url = Self.mapsURL(geoURI: geoURI)
                var styled = AttributedString(text)
                if let url { styled.link = url }
                let parsedCoords = Self.parseCoordinates(geoURI: geoURI)
                let locationCard: TimelineRow.Location? = parsedCoords.map { coords in
                    TimelineRow.Location(
                        latitude: coords.latitude,
                        longitude: coords.longitude,
                        title: Self.locationTitle(from: body),
                        subtitle: Self.formattedCoordinates(latitude: coords.latitude, longitude: coords.longitude),
                        mapsURL: url
                    )
                }
                let locationForward: ForwardPayload? = parsedCoords.map { coords in
                    .location(OutgoingLocation(
                        latitude: coords.latitude,
                        longitude: coords.longitude,
                        description: body.isEmpty ? nil : body,
                        isOwnLocation: false
                    ))
                }
                return TimelineRow(
                    id: id, style: event.isOwn ? .ownMessage : .message, sender: name, text: text, eventID: event.eventID, isOwn: event.isOwn,
                    reactions: Self.chips(event.reactions), styled: styled, location: locationCard, forwardPayload: locationForward, source: plainSource(event, body))
            case .liveLocation(let details):
                let title = details.description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? (details.description ?? "")
                    : String(localized: "Live location", bundle: .module)
                let parsedCoords = details.latestPoint.flatMap { Self.parseCoordinates(geoURI: $0.geoURI) }
                let mapsURL = details.latestPoint.flatMap { Self.mapsURL(geoURI: $0.geoURI) }
                let subtitle = parsedCoords.map { Self.formattedCoordinates(latitude: $0.latitude, longitude: $0.longitude) }
                let active = details.isActive(at: now())
                let card = TimelineRow.LiveLocation(
                    isActive: active,
                    startedAt: details.startedAt,
                    expiresAt: details.expiresAt,
                    lastUpdatedAt: details.latestPoint?.timestamp,
                    updateCount: details.updateCount,
                    title: title,
                    subtitle: subtitle,
                    latitude: parsedCoords?.latitude,
                    longitude: parsedCoords?.longitude,
                    mapsURL: mapsURL,
                    isOwn: event.isOwn
                )
                return TimelineRow(
                    id: id, style: event.isOwn ? .ownMessage : .message, sender: name, text: "📍 \(title)",
                    eventID: event.eventID, isOwn: event.isOwn, reactions: Self.chips(event.reactions),
                    liveLocation: card)
            case .poll(let details):
                let lines = details.options.map { "• \($0.text) — \(String(localized: "\($0.votes) votes", bundle: .module))" }
                let text = (["📊 \(details.question)"] + lines + (details.ended ? [String(localized: "Poll ended", bundle: .module)] : [])).joined(separator: "\n")
                return TimelineRow(
                    id: id, style: event.isOwn ? .ownMessage : .message, sender: name, text: text, eventID: event.eventID, isOwn: event.isOwn,
                    reactions: Self.chips(event.reactions), poll: details)
            case .call:
                return TimelineRow(id: id, style: .state, sender: nil, text: String(localized: "\(name) started a call — Halo can't join calls", bundle: .module))
            case .otherState:
                return TimelineRow(id: id, style: .state, sender: nil, text: Self.settingsText)
            case .unsupported:
                return TimelineRow(id: id, style: .placeholder, sender: name, text: String(localized: "Unsupported event", bundle: .module), isOwn: event.isOwn, placeholder: .unsupported)
            }
        }
    }

    /// Parses `geo:lat,lon[;u=…]` coordinates; `nil` when missing or out of range.
    static func parseCoordinates(geoURI: String) -> (latitude: Double, longitude: Double)? {
        guard geoURI.hasPrefix("geo:") else { return nil }
        guard let head = geoURI.dropFirst(4).split(separator: ";").first else { return nil }
        let coords = head.split(separator: ",")
        guard coords.count >= 2, let lat = Double(coords[0]), let lon = Double(coords[1]), abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        return (lat, lon)
    }

    /// An Apple Maps link for a `geo:lat,lon[;u=…]` URI; `nil` when the coordinates are missing or out of range.
    static func mapsURL(geoURI: String) -> URL? {
        guard let coords = parseCoordinates(geoURI: geoURI) else { return nil }
        return URL(string: "https://maps.apple.com/?ll=\(coords.latitude),\(coords.longitude)&q=Shared%20location")
    }

    private static func locationTitle(from body: String) -> String {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return String(localized: "Shared Location", bundle: .module) }
        if trimmed.hasPrefix("Pinned location:") { return String(localized: "Pinned Location", bundle: .module) }
        if trimmed.hasPrefix("Location:") { return String(localized: "Current Location", bundle: .module) }
        return trimmed
    }

    private static func formattedCoordinates(latitude: Double, longitude: Double) -> String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.4f° %@, %.4f° %@", abs(latitude), latDir, abs(longitude), lonDir)
    }

    static func reply(_ preview: ReplyPreview?) -> TimelineRow.Reply? {
        preview.map { TimelineRow.Reply(eventID: $0.eventID, sender: $0.senderName, snippet: $0.snippet) }
    }

    static func chips(_ reactions: [ReactionSummary]) -> [TimelineRow.Chip] {
        reactions.map { TimelineRow.Chip(key: $0.key, count: $0.count, reactedByMe: $0.reactedByMe) }
    }

    /// The local ID of a failed own echo, the only kind the user can retry or delete.
    static func failedID(_ event: TimelineEvent) -> String? {
        if case .failed = event.sendState, event.eventID == nil { return event.localID }
        return nil
    }

    /// The status line of an own message; a refused send says why in plain words.
    static func status(of state: SendState, failure: SendFailure?, names known: [UserID: String]) -> String? {
        guard case .failed = state, let failure else { return status(of: state) }
        func names(_ users: [UserID]) -> String {
            let labels = users.map { known[$0] ?? $0.rawValue }
            switch labels.count {
            case 0: return String(localized: "Someone in this chat", bundle: .module)
            case 1: return labels[0]
            case 2: return String(localized: "\(labels[0]) and \(labels[1])", bundle: .module)
            default: return String(localized: "\(labels[0]) and \(labels.count - 1) others", bundle: .module)
            }
        }
        switch failure {
        case .unverifiedDevices(let users): return String(localized: "Not sent: \(names(users)) has a device you haven't verified.", bundle: .module)
        case .identityChanged(let users): return String(localized: "Not sent: \(names(users)) was verified, and now has a different identity.", bundle: .module)
        case .needsVerification: return String(localized: "Not sent: verify this device first (Settings → Security).", bundle: .module)
        case .sessionExpired: return String(localized: "Not sent: sign in again to send.", bundle: .module)
        case .mediaGone: return String(localized: "Not sent: the picture or file is no longer on this device.", bundle: .module)
        case .other: return status(of: state)
        }
    }

    static func senderNames(_ items: [TimelineItem]) -> [UserID: String] {
        var names: [UserID: String] = [:]
        for item in items {
            if case .event(let event) = item.content, let sender = event.sender, let name = event.senderName { names[sender] = name }
        }
        return names
    }

    static func status(of state: SendState) -> String? {
        switch state {
        case .sent: nil
        case .sending: String(localized: "Sending…", bundle: .module)
        case .failed(let recoverable): recoverable ? String(localized: "Not sent yet — will retry", bundle: .module) : String(localized: "Not sent", bundle: .module)
        }
    }

    /// Short enough for a line or two in a bubble; each still says what the reader can expect or do.
    /// - Parameter isOwn: sent from another device of the reader, so there is no other person to name or to ask.
    static func text(for kind: UnreadableMessage.Kind, isOwn: Bool) -> String {
        switch kind {
        case .waitingForKey: String(localized: "Waiting for this message's key", bundle: .module)
        case .sentBeforeJoining: String(localized: "Sent before you joined, so you can't read it.", bundle: .module)
        case .needsVerification: String(localized: "Verify this device to read this message.", bundle: .module)
        case .mayNeedRecoveryKey: String(localized: "Your recovery key may unlock this message.", bundle: .module)
        case .notOnThisDevice: String(localized: "This message isn't available on this device.", bundle: .module)
        case .onlyForVerifiedDevices:
            isOwn ? String(localized: "Your other device only shares messages with verified devices.", bundle: .module)
                : String(localized: "The sender only shares messages with verified devices.", bundle: .module)
        case .keyNotShared:
            isOwn ? String(localized: "Your other device didn't share this message's key.", bundle: .module)
                : String(localized: "The sender's device didn't share the key. Ask them to send it again.", bundle: .module)
        case .senderIdentityChanged: String(localized: "Not shown: the sender's identity changed since you verified them.", bundle: .module)
        case .senderDeviceUnconfirmed:
            isOwn ? String(localized: "Not shown: the device you sent this from couldn't be confirmed.", bundle: .module)
                : String(localized: "Not shown: the sender's device couldn't be confirmed.", bundle: .module)
        case .damaged: String(localized: "This message is damaged and can't be read.", bundle: .module)
        }
    }

    static func aspectRatio(width: Int?, height: Int?) -> Double? {
        guard let width, let height, height > 0 else { return nil }
        return Double(width) / Double(height)
    }

    /// "PDF · 1.2 MB", "0:42 · 3.4 MB": what is known about the file, without inventing the rest.
    static func fileDetail(_ attachment: MediaAttachment) -> String {
        var parts: [String] = []
        if let duration = attachment.duration, duration > 0, attachment.kind != .file {
            let total = Int(duration.rounded())
            parts.append(String(format: "%d:%02d", total / 60, total % 60))
        }
        if attachment.kind == .file {
            let ext = (attachment.body as NSString).pathExtension
            if !ext.isEmpty { parts.append(ext.uppercased()) }
            else if let mime = attachment.mimeType, let sub = mime.split(separator: "/").last { parts.append(sub.uppercased()) }
        }
        if let size = attachment.size { parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)) }
        return parts.joined(separator: " · ")
    }

    static func label(_ kind: MediaKind) -> String {
        switch kind {
        case .image: String(localized: "Image", bundle: .module)
        case .video: String(localized: "Video", bundle: .module)
        case .audio: String(localized: "Audio", bundle: .module)
        case .file: String(localized: "File", bundle: .module)
        }
    }

    static func phrase(_ change: MembershipChange) -> String {
        switch change {
        case .joined: String(localized: "joined", bundle: .module)
        case .left: String(localized: "left", bundle: .module)
        case .invited: String(localized: "was invited", bundle: .module)
        case .kicked: String(localized: "was removed", bundle: .module)
        case .banned: String(localized: "was banned", bundle: .module)
        case .unbanned: String(localized: "was unbanned", bundle: .module)
        case .invitationRejected: String(localized: "declined the invitation", bundle: .module)
        case .invitationRevoked: String(localized: "had the invitation withdrawn", bundle: .module)
        case .knocked: String(localized: "asked to join", bundle: .module)
        case .other: String(localized: "changed their membership", bundle: .module)
        }
    }
}

/// A contact's changed identity as the composer shows it.
public struct IdentityNotice: Identifiable, Equatable, Sendable {
    public var id: UserID { user }
    public let user: UserID
    /// A contact who had been verified: shown in the warning colour.
    public let isSerious: Bool
    public let text: String
    public let actionTitle: String
}
