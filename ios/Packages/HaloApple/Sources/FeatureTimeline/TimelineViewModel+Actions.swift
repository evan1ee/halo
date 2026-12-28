import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

extension TimelineViewModel {
    // MARK: Opened files and videos

    /// A downloaded copy of an attachment, in a temporary folder, shown in Quick Look.
    public struct OpenedFile: Identifiable, Equatable {
        public let id = UUID()
        public let url: URL
    }

    /// A downloaded video clip on disk, played in `VideoPlayerSheet`.
    public struct OpenedVideo: Identifiable, Equatable {
        public let id = UUID()
        public let url: URL
        public let title: String
        public let caption: String?
    }

    // MARK: History

    public func loadEarlier() async { await coordinator.paginateBackwards() }

    // MARK: Edit history

    public struct EditVersion: Equatable, Identifiable, Sendable {
        public let id: Int
        public let text: String
        public let time: String?
        public let isCurrent: Bool
    }

    public enum EditHistoryState: Equatable, Sendable {
        case loading
        /// Newest first.
        case loaded([EditVersion])
        case failed(String)
    }

    /// Opens the history of an edited message: every version with the time of the edit, newest first.
    public func showEditHistory(_ row: TimelineRow) async {
        guard row.isEdited, let id = row.eventID else { return }
        editHistory = .loading
        do {
            let revisions = try await coordinator.openSession().editHistory(of: id)
            guard editHistory == .loading else { return }  // closed meanwhile
            let versions = revisions.enumerated().map { index, revision in
                EditVersion(
                    id: index, text: revision.text, time: revision.timestamp.map { editTimeFormatter.string(from: $0) },
                    isCurrent: index == revisions.count - 1)
            }
            editHistory = .loaded(versions.reversed())
        } catch {
            guard editHistory == .loading else { return }
            editHistory = .failed(HaloErrorCopy.message(for: error, during: .loadEditHistory))
        }
    }

    public func closeEditHistory() { editHistory = nil }

    /// Sends the draft. The message shows up in the timeline as a local echo.
    public func send() async {
        guard composer.canSend else { return }
        if !composer.pendingPhotos.isEmpty || !composer.pendingVideos.isEmpty || !composer.pendingFiles.isEmpty {
            await sendPendingMedia()
            return
        }
        let text = composer.draft
        composer.isSending = true
        composer.sendError = nil
        defer { composer.isSending = false }
        do {
            if let editing = composer.editing {
                try await coordinator.openSession().edit(event: editing, newText: text)
                composer.finishEdit()
                return
            } else if let id = composer.replyingTo?.eventID {
                try await coordinator.sendingSession().reply(
                    to: id, text: text, mentions: composer.pendingMentions, emoticons: composer.availableEmoticons)
                composer.replyingTo = nil
            } else {
                try await coordinator.sendingSession().send(
                    text: text, mentions: composer.pendingMentions, emoticons: composer.availableEmoticons)
            }
            composer.pendingMentions = []
            composer.draft = ""
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendMessage)
        }
    }

    public var canSendImages: Bool { imagePreparer != nil }

    /// Prepares a picked photo and appends it to the composer's pending photos (up to `maxPendingPhotos`).
    public func attachPhoto(data: Data, filename: String) async {
        await attachPhotos([(data: data, filename: filename)])
    }

    /// Prepares multiple picked photos sequentially off the main actor and appends valid ones to `pendingPhotos`.
    public func attachPhotos(_ items: [(data: Data, filename: String)]) async {
        guard let imagePreparer, !composer.isSendingImage, !items.isEmpty else { return }
        composer.isSendingImage = true
        composer.sendError = nil
        defer { composer.isSendingImage = false }
        var lastError: HaloError?
        for item in items {
            guard composer.pendingPhotos.count < TimelineComposerModel.maxPendingPhotos else { break }
            do {
                let prepared = try await Self.prepare(imagePreparer, item.data, item.filename)
                composer.pendingPhotos.append(prepared)
            } catch {
                lastError = error
            }
        }
        if let error = lastError {
            composer.sendError = HaloErrorCopy.message(for: error, during: .readPicture)
        }
    }

    /// `true` when the composer can attach videos with poster + caption.
    public var canSendVideos: Bool { videoPreparer != nil }

    /// Stages a video file from Gallery or Files off the main actor (poster thumbnail, portrait/landscape dimensions, duration)
    /// so the user can add a caption before sending.
    public func attachVideo(fileURL: URL, filename: String, mimeType: String) async {
        guard let videoPreparer, !composer.isSendingVideo, composer.pendingVideos.count < TimelineComposerModel.maxPendingVideos else { return }
        composer.isSendingVideo = true
        composer.sendError = nil
        defer { composer.isSendingVideo = false }
        let stagedDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("halo-pending-video-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: stagedDir, withIntermediateDirectories: true)
            let safeName = VideoDisplayMetrics.videoFilename(from: filename, mimeType: mimeType)
            let stagedURL = stagedDir.appendingPathComponent(safeName)
            try FileManager.default.copyItem(at: fileURL, to: stagedURL)
            let prepared = try await videoPreparer.prepare(fileURL: stagedURL, filename: safeName, mimeType: mimeType)
            if prepared.fileURL != stagedURL {
                try? FileManager.default.removeItem(at: stagedDir)
            }
            composer.pendingVideos.append(prepared)
        } catch let error as HaloError {
            try? FileManager.default.removeItem(at: stagedDir)
            composer.sendError = HaloErrorCopy.message(for: error, during: .prepareVideo)
        } catch {
            try? FileManager.default.removeItem(at: stagedDir)
            composer.sendError = String(localized: "That video couldn't be read.", bundle: .module)
        }
    }

    /// Stages a dropped or picked file in the composer so the person confirms before sending.
    public func attachFile(data: Data, filename: String, mimeType: String) async {
        guard !composer.isSendingFile else { return }
        guard data.count <= OutgoingFile.maximumBytes else {
            composer.reportFileTooLarge()
            return
        }
        guard composer.pendingFiles.count < TimelineComposerModel.maxPendingFiles else { return }
        composer.sendError = nil
        composer.pendingFiles.append(OutgoingFile(data: data, filename: filename, mimeType: mimeType))
    }

    /// Loads the newest editable own message into the composer (used by `↑` in an empty composer on hardware keyboards).
    @discardableResult
    public func beginEditLastOwnMessage() -> Bool {
        guard case .live(let rows, _, _, _) = content else { return false }
        guard let target = rows.reversed().first(where: { $0.isOwn && $0.canEdit && $0.eventID != nil }) else {
            return false
        }
        composer.beginEdit(target)
        return true
    }

    /// Sends all pending photos, videos, and staged files in order, attaching composer text as caption (or text message for files).
    func sendPendingMedia() async {
        if !composer.pendingPhotos.isEmpty {
            await sendPendingPhotos()
            guard composer.sendError == nil else { return }
        }
        if !composer.pendingVideos.isEmpty {
            await sendPendingVideos()
            guard composer.sendError == nil else { return }
        }
        if !composer.pendingFiles.isEmpty {
            await sendPendingFiles()
        }
    }

    func sendPendingVideos() async {
        composer.isSendingVideo = true
        composer.sendError = nil
        defer { composer.isSendingVideo = false }
        var caption: String? = {
            let trimmed = composer.draft.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }()
        while let video = composer.pendingVideos.first {
            let outgoing = video.with(caption: caption)
            do {
                try await coordinator.sendingSession().sendFile(outgoing)
                composer.pendingVideos.removeFirst()
                TimelineComposerModel.cleanUpStagedVideo(video)
                if caption != nil {
                    caption = nil
                    composer.draft = ""
                }
            } catch {
                composer.sendError = HaloErrorCopy.message(for: error, during: .sendVideo)
                return
            }
        }
    }

    func sendPendingFiles() async {
        composer.isSendingFile = true
        composer.sendError = nil
        defer { composer.isSendingFile = false }
        while let file = composer.pendingFiles.first {
            do {
                try await coordinator.sendingSession().sendFile(file)
                composer.pendingFiles.removeFirst()
            } catch {
                composer.sendError = HaloErrorCopy.message(for: error, during: .sendFile)
                return
            }
        }
        let trailingText = composer.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trailingText.isEmpty {
            do {
                try await coordinator.sendingSession().send(text: composer.draft, mentions: composer.pendingMentions)
                composer.pendingMentions = []
                composer.draft = ""
            } catch {
                composer.sendError = HaloErrorCopy.message(for: error, during: .sendMessage)
            }
        }
    }

    /// Sends all held photos in order, attaching the composer text as the first photo's caption.
    /// Removes each photo as it succeeds so a mid-batch failure keeps only the unsent photos.
    func sendPendingPhotos() async {
        composer.isSendingImage = true
        composer.sendError = nil
        defer { composer.isSendingImage = false }
        var caption: String? = {
            let trimmed = composer.draft.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }()
        while let photo = composer.pendingPhotos.first {
            let outgoing = photo.with(caption: caption)
            do {
                try await coordinator.sendingSession().sendImage(outgoing)
                composer.pendingPhotos.removeFirst()
                if caption != nil {
                    caption = nil
                    composer.draft = ""
                }
            } catch {
                composer.sendError = HaloErrorCopy.message(for: error, during: .sendPicture)
                return
            }
        }
    }

    /// Sends a picked photo: shrinks it, strips its metadata, uploads it. The message shows as a local echo while uploading.
    public func sendImage(data: Data, filename: String) async {
        guard let imagePreparer, !composer.isSendingImage else { return }
        composer.isSendingImage = true
        composer.sendError = nil
        defer { composer.isSendingImage = false }
        do {
            let image = try await Self.prepare(imagePreparer, data, filename)
            try await coordinator.sendingSession().sendImage(image)
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendPicture)
        }
    }

    /// Sends a picked file, recording or clip as it is. The message shows as a local echo while uploading.
    public func sendFile(data: Data, filename: String, mimeType: String) async {
        await sendOutgoingFile(OutgoingFile(data: data, filename: filename, mimeType: mimeType))
    }

    /// Sends a recorded voice message with MSC3245 voice flag, duration, and MSC1767 waveform metadata.
    public func sendVoice(data: Data, duration: TimeInterval, waveform: [Float]) async {
        // Alongside the upload, not after it: the words are ready when the message is.
        Task { await transcripts.prepare(data, duration: duration) }
        await sendOutgoingFile(OutgoingFile(
            data: data, filename: "Voice message.m4a", mimeType: "audio/mp4",  // l10n:exempt: file name
            duration: duration, waveform: waveform, isVoiceMessage: true))
    }

    private func sendOutgoingFile(_ file: OutgoingFile) async {
        guard !composer.isSendingFile else { return }
        composer.isSendingFile = true
        composer.sendError = nil
        defer { composer.isSendingFile = false }
        do {
            try await coordinator.sendingSession().sendFile(file)
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendFile)
        }
    }

    public struct PinnedMessage: Identifiable, Equatable, Sendable {
        public var id: EventID { eventID }
        public let eventID: EventID
        public let sender: String
        public let avatar: MediaRef?
        public let preview: String
        public let time: String?
    }

    /// Pinned messages for the floating banner and Pinned Messages sheet, newest pinned first.
    public var pinnedMessages: [PinnedMessage] {
        let rows: [TimelineRow] = if case .live(let r, _, _, _) = content { r } else { [] }
        let byEvent = Dictionary(rows.compactMap { row in row.eventID.map { ($0, row) } }, uniquingKeysWith: { first, _ in first })
        return pinnedEventIDs.reversed().map { id in
            if let row = byEvent[id] {
                let preview: String
                if let location = row.location { preview = location.title }
                else if let poll = row.poll { preview = "📊 \(poll.question)" }
                else if let video = row.video { preview = video.caption ?? String(localized: "Video", bundle: .module) }
                else if let audio = row.audio { preview = audio.isVoice ? String(localized: "Voice message", bundle: .module) : audio.name }
                else if let file = row.file { preview = file.name }
                else if row.isSticker { preview = String(localized: "Sticker", bundle: .module) }
                else if row.image != nil, !row.showsText { preview = String(localized: "Photo", bundle: .module) }
                else { preview = row.text }
                return PinnedMessage(
                    eventID: id,
                    sender: row.sender ?? (row.isOwn ? String(localized: "You", bundle: .module) : String(localized: "Message", bundle: .module)),
                    avatar: row.avatar,
                    preview: preview,
                    time: row.time
                )
            }
            return PinnedMessage(
                eventID: id,
                sender: String(localized: "Pinned message", bundle: .module),
                avatar: nil,
                preview: String(localized: "Tap to jump to message", bundle: .module),
                time: nil
            )
        }
    }

    public func isPinned(_ row: TimelineRow) -> Bool {
        guard let id = row.eventID else { return false }
        return pinnedEventIDs.contains(id)
    }

    /// Pins or unpins a confirmed message in the room (`m.room.pinned_events` or personal pins fallback).
    public func togglePin(_ row: TimelineRow) async {
        guard let id = row.eventID else { return }
        if pinnedEventIDs.contains(id) {
            await unpin(eventID: id)
        } else {
            await pin(eventID: id)
        }
    }

    public func pin(eventID id: EventID) async {
        composer.sendError = nil
        do {
            try await coordinator.openSession().pin(event: id)
            var updated = await coordinator.pinnedEventIDs()
            if !updated.contains(id) { updated.append(id) }
            pinnedEventIDs = updated
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .pinMessage)
        }
    }

    public func unpin(eventID id: EventID) async {
        composer.sendError = nil
        do {
            try await coordinator.openSession().unpin(event: id)
            pinnedEventIDs = await coordinator.pinnedEventIDs().filter { $0 != id }
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .unpinMessage)
        }
    }

    /// Sends a static location from the attachment panel. Returns `true` when sent; a failure is shown in the composer.
    @discardableResult
    public func sendLocation(_ location: OutgoingLocation) async -> Bool {
        composer.sendError = nil
        do {
            try await coordinator.sendingSession().sendLocation(location)
            return true
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendLocation)
            return false
        }
    }

    @discardableResult
    public func startLiveLocation(duration: LiveLocationDuration, initialLocation: OutgoingLocation?) async -> Bool {
        composer.sendError = nil
        do {
            let session = try await coordinator.sendingSession()
            liveLocationState = try await liveLocationCoordinator.start(
                duration: duration,
                initialLocation: initialLocation,
                session: session
            )
            return true
        } catch {
            liveLocationState = await liveLocationCoordinator.currentState()
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendLocation)
            return false
        }
    }

    public func publishLiveLocationUpdate(_ location: OutgoingLocation) async {
        guard let session = try? await coordinator.sendingSession() else { return }  // best-effort: background fix ignored if session unavailable
        liveLocationState = await liveLocationCoordinator.publishUpdate(location, session: session)
    }

    public func setLiveLocationPaused(_ paused: Bool) async {
        liveLocationState = await liveLocationCoordinator.setPaused(paused)
    }

    public func checkLiveLocationExpiry() async {
        guard let session = try? await coordinator.sendingSession() else { return }  // best-effort: expiry retries on next tick
        liveLocationState = await liveLocationCoordinator.checkExpiry(session: session)
    }

    public func stopLiveLocation() async {
        composer.sendError = nil
        do {
            let session = try await coordinator.sendingSession()
            liveLocationState = try await liveLocationCoordinator.stop(session: session)
        } catch {
            liveLocationState = await liveLocationCoordinator.currentState()
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendLocation)
        }
    }

    /// Sends the Article editor's Markdown as one message: the ordinary text path, where the SDK turns the Markdown
    /// into the formatted body (encrypted in encrypted rooms). Replies when a reply is set. Returns `true` when sent; the
    /// draft is kept on failure.
    @discardableResult
    public func sendArticle() async -> Bool {
        let text = composer.articleDraft
        composer.sendError = nil
        guard ArticleMarkdown.canSend(text) else {
            composer.sendError = text.count > ArticleMarkdown.maximumLength
                ? String(localized: "The article is too long. Keep it under \(ArticleMarkdown.maximumLength.formatted()) characters.", bundle: .module) : nil
            return false
        }
        do {
            if let id = composer.replyingTo?.eventID {
                try await coordinator.sendingSession().reply(to: id, text: text)
                composer.replyingTo = nil
            } else {
                try await coordinator.sendingSession().send(text: text)
            }
            composer.articleDraft = ""
            return true
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendArticle)
            return false
        }
    }

    /// Starts a poll from the attachment panel. Returns `true` when sent; otherwise says why.
    @discardableResult
    public func createPoll(_ poll: OutgoingPoll) async -> Bool {
        composer.sendError = nil
        do {
            try await coordinator.sendingSession().createPoll(poll)
            return true
        } catch {
            composer.sendError = HaloErrorCopy.message(for: error, during: .sendPoll)
            return false
        }
    }

    /// Casts or changes the user's vote on a confirmed poll.
    /// Marks the vote as pending immediately and keeps it pending until the server snapshot echoes it or sending fails.
    public func votePoll(_ row: TimelineRow, optionID: String) async {
        guard let eventID = row.eventID, let poll = row.poll, !poll.ended, !endingPolls.contains(eventID) else { return }
        let current = pendingPollVotes[eventID] ?? poll.ownSelectedIDs
        guard let next = poll.nextSelection(tapping: optionID, current: current) else { return }
        let previousPending = pendingPollVotes[eventID]
        await actions.run("poll-vote:\(eventID.rawValue)") {
            pollErrors[eventID] = nil
            pendingPollVotes[eventID] = next
            do {
                try await coordinator.openSession().votePoll(pollEventID: eventID, answers: next)
            } catch {
                if let previousPending {
                    pendingPollVotes[eventID] = previousPending
                } else {
                    pendingPollVotes.removeValue(forKey: eventID)
                }
                pollErrors[eventID] = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "POLL_VOTE"), during: .votePoll)
            }
        }
    }

    /// Ends the user's own confirmed poll.
    public func endPoll(_ row: TimelineRow) async {
        guard row.isOwn, let eventID = row.eventID, let poll = row.poll, !poll.ended else { return }
        await actions.run("poll-end:\(eventID.rawValue)") {
            pollErrors[eventID] = nil
            endingPolls.insert(eventID)
            do {
                try await coordinator.openSession().endPoll(pollEventID: eventID, fallbackText: poll.endFallbackText())
            } catch {
                endingPolls.remove(eventID)
                pollErrors[eventID] = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "POLL_END"), during: .endPoll)
            }
        }
    }

    /// Clears pending poll votes and ending flags once the server timeline snapshot confirms them.
    func reconcilePendingPolls(_ items: [TimelineItem]) {
        guard !pendingPollVotes.isEmpty || !endingPolls.isEmpty else { return }
        for item in items {
            guard case .event(let event) = item.content,
                  let id = event.eventID,
                  case .poll(let details) = event.kind else { continue }
            if let pending = pendingPollVotes[id],
               details.ended || Set(details.ownSelectedIDs) == Set(pending) {
                pendingPollVotes.removeValue(forKey: id)
            }
            if details.ended {
                endingPolls.remove(id)
            }
        }
    }

    /// Accepts the contact's current identity. The notice goes when the SDK reports the new state.
    public func acceptIdentity(of user: UserID) async {
        do { try await coordinator.openSession().acceptIdentity(of: user) } catch {
            composer.sendError = String(localized: "Couldn't accept the new identity. Try again.", bundle: .module)
        }
    }

    /// Decoding and re-encoding a photo is real work; it runs off the main actor.
    @concurrent private static func prepare(_ preparer: any ImagePreparing, _ data: Data, _ filename: String) async throws(HaloError) -> OutgoingImage {
        try preparer.prepare(data: data, filename: filename)
    }

    /// Sends a sticker from the sticker panel. Throws so the panel can say it failed.
    public func sendSticker(_ sticker: Sticker) async throws(HaloError) {
        try await coordinator.sendingSession().sendSticker(sticker)
    }

    /// Sends a KLIPY GIF or sticker: a message whose body is the item's KLIPY URL, unchanged (KLIPY's rules forbid
    /// re-hosting its media). It goes through the SDK like any text, so it is end-to-end encrypted in an encrypted room;
    /// recipients' Halo plays it inline, other clients show the link. Replies when a reply is set.
    public func sendKlipy(_ item: KlipyItem) async throws(HaloError) {
        guard KlipyLink.mediaURL(in: item.shared.url) != nil else { throw .invalidInput("NOT_KLIPY_MEDIA") }
        if let id = composer.replyingTo?.eventID {
            try await coordinator.sendingSession().reply(to: id, text: item.shared.url)
            composer.replyingTo = nil
        } else {
            try await coordinator.sendingSession().send(text: item.shared.url)
        }
    }

    /// Whether KLIPY links in this room play inline: KLIPY is configured and the room's media previews are on (loading
    /// the file tells KLIPY's CDN this device's address, like any link preview).
    public var showsKlipyMedia: Bool { klipy != nil && !mediaState.previewsHidden }

    // MARK: Link previews

    /// The link a card is shown for under `row`, or `nil`: the card is wired, the switches allow this room (an encrypted or not yet
    /// known room only with the second switch), and the row is a confirmed text message. Reads the switches, so the card appears and
    /// disappears when they change, and builds nothing and asks for nothing.
    public func linkPreviewURL(for row: TimelineRow) -> URL? {
        guard linkPreviews != nil, let preferences,
              preferences.linkPreviewSettings.allows(roomIsEncrypted: lifecycle.isEncrypted) else { return nil }
        return row.linkPreviewLink
    }

    /// The preview already held, so a card paints on its first frame.
    func cachedLinkPreview(for url: URL) -> LinkPreview? {
        guard case .ready(let preview)? = linkPreviews?.cached(url) else { return nil }
        return preview
    }

    /// Asks for the preview of `url` (the coordinator re-checks the switches and the room before any request). `nil` shows no card.
    func linkPreview(for url: URL) async -> LinkPreview? {
        guard let linkPreviews else { return nil }
        return await linkPreviews.preview(for: url, roomIsEncrypted: await lifecycle.isEncryptedNow())
    }

    static let linkPreviewImagePixels = 192

    func cachedLinkPreviewImage(for preview: LinkPreview) -> Data? {
        guard let ref = preview.image else { return nil }
        return media?.cachedThumbnail(ref, width: Self.linkPreviewImagePixels, height: Self.linkPreviewImagePixels)
    }

    /// The card's picture from the homeserver's copy (authenticated media); `nil` when it can't be loaded, and the card has no picture.
    func linkPreviewImage(for preview: LinkPreview) async -> Data? {
        guard let ref = preview.image, let media else { return nil }
        return try? await media.thumbnail(ref, width: Self.linkPreviewImagePixels, height: Self.linkPreviewImagePixels)  // best-effort: a card without its picture is still a card
    }

    /// A KLIPY file for a message, loaded directly from KLIPY (memory cache only).
    public func klipyMedia(_ url: URL) async -> Data? {
        guard showsKlipyMedia, let klipy else { return nil }
        return try? await klipy.media(url)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// Reacts to a confirmed message, or removes the user's reaction.
    public func toggleReaction(on row: TimelineRow, key: String) async {
        guard let id = row.eventID else { return }
        await perform("react:\(id.rawValue):\(key)") { try await coordinator.openSession().toggleReaction(on: id, key: key) }
    }

    /// Reacts with `key` to the picker's message and closes the picker.
    public func pickReaction(_ key: String) async {
        guard let target = composer.reactionTarget else { return }
        composer.recordRecentEmoji(key)
        composer.reactionTarget = nil
        await toggleReaction(on: target, key: key)
    }

    /// Extracts the first native emoji from arbitrary keyboard input (e.g. the iOS system emoji keyboard)
    /// and reacts to the active `reactionTarget`.
    @discardableResult
    public func pickCustomReaction(from input: String) async -> Bool {
        guard let emoji = NativeEmoji.firstEmoji(in: input) else { return false }
        await pickReaction(emoji)
        return true
    }

    /// Deletes the user's own confirmed message.
    public func delete(_ row: TimelineRow) async {
        guard let id = row.eventID, row.isOwn else { return }
        await perform("delete:\(id.rawValue)") { try await coordinator.openSession().delete(event: id) }
    }

    /// Sends a message that failed again.
    public func retry(_ row: TimelineRow) async {
        guard let id = row.failedLocalID else { return }
        await perform("retry:\(id)") { try await coordinator.openSession().retrySend(localID: id) }
    }

    /// Sends a message again after the person accepted the encryption risk that stopped it.
    public func sendAnyway(_ row: TimelineRow) async {
        guard let id = row.failedLocalID, row.canSendAnyway else { return }
        await perform("sendAnyway:\(id)") { try await coordinator.openSession().sendAnyway(localID: id) }
    }

    /// Deletes a message that failed to send, so it never goes out.
    public func discard(_ row: TimelineRow) async {
        guard let id = row.failedLocalID else { return }
        await perform("abort:\(id)") { try await coordinator.openSession().abortSend(localID: id) }
    }

    /// Runs one change to a message; a second tap on the same one while it runs does nothing, and a failure is said.
    func perform(_ key: String, _ action: () async throws -> Void) async {
        await actions.run(key) {
            do { try await action() } catch {
                composer.sendError = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "MESSAGE_CHANGE"), during: .changeMessage)
            }
        }
    }

    /// One photo shown in the full-screen zoomable timeline photo viewer.
    public struct PhotoViewerItem: Identifiable, Equatable, Sendable {
        public let id: String
        public let image: TimelineRow.Image
        public let caption: String?
        public let sender: String?
        public let time: String?
    }

    /// All non-sticker photo rows currently loaded in the timeline, in chronological order (for swipe navigation).
    public var viewerPhotos: [PhotoViewerItem] {
        guard case .live(let rows, _, _, _) = content else { return [] }
        return rows.compactMap { row in
            guard let image = row.image, !row.isSticker else { return nil }
            let trimmed = row.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return PhotoViewerItem(
                id: row.id,
                image: image,
                caption: trimmed.isEmpty ? nil : trimmed,
                sender: row.isOwn ? String(localized: "You", bundle: .module) : row.sender,
                time: row.time
            )
        }
    }

}
