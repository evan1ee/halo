import HaloApplication
import HaloDomain
import HaloFoundation

/// What an open timeline needs from the signed-in account beyond its own room. The initialiser has no defaults, so a
/// part the app forgets doesn't compile: left out silently, it would only hide a feature.
public struct TimelineDependencies {
    /// Who "me" is, for taking list items and highlighting own assignments.
    let ownUserID: UserID?
    /// Emoji recents and effect settings; `nil` keeps recents in memory for one timeline.
    let preferences: PreferencesStore?
    /// The person's own Halo Emoji; `nil` hides Mine and "+".
    let customEffects: CustomEffectStore?
    /// `nil` shows no link previews.
    let linkPreviews: LinkPreviewCoordinator?
    /// Whether typing notices are sent (Settings → Privacy → Typing notices).
    let sendsTypingNotices: @MainActor () -> Bool
    /// Builds the report sheet's model; `nil` hides "Report…".
    let makeReport: (@MainActor (EventID, _ senderID: String?, _ senderName: String?) -> ReportModel)?
    /// Forwards messages; without it or `loadForwardTargets`, "Forward" is hidden.
    let forwarder: ForwardCoordinator?
    let loadForwardTargets: (@Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget]))?
    /// `nil` hides "Remind me".
    let reminders: TimelineReminderModel.Environment?
    /// `nil` hides Scheduled Send.
    let scheduling: TimelineScheduleModel.Environment?
    /// `nil` shows no transcripts of voice messages.
    let transcripts: VoiceTranscriptCoordinator?
    /// `nil` offers no translations.
    let translations: TimelineTranslationModel.Environment?
    /// `nil` offers no custom inline emoticon autocomplete.
    let stickers: StickerLibrary?
    /// `nil` shows no status emoji after sender names.
    let emojiStatuses: EmojiStatusDirectory?
    /// Whether this device is verified and has its keys, for what unreadable messages say; `nil` leaves it unknown.
    let encryption: EncryptionCoordinator?

    public init(
        ownUserID: UserID?, preferences: PreferencesStore?, customEffects: CustomEffectStore?, linkPreviews: LinkPreviewCoordinator?,
        sendsTypingNotices: @escaping @MainActor () -> Bool,
        makeReport: (@MainActor (EventID, _ senderID: String?, _ senderName: String?) -> ReportModel)?,
        forwarder: ForwardCoordinator?,
        loadForwardTargets: (@Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget]))?,
        reminders: TimelineReminderModel.Environment?,
        scheduling: TimelineScheduleModel.Environment?,
        transcripts: VoiceTranscriptCoordinator?,
        translations: TimelineTranslationModel.Environment?,
        stickers: StickerLibrary?,
        emojiStatuses: EmojiStatusDirectory?,
        encryption: EncryptionCoordinator?
    ) {
        self.ownUserID = ownUserID
        self.preferences = preferences
        self.customEffects = customEffects
        self.linkPreviews = linkPreviews
        self.sendsTypingNotices = sendsTypingNotices
        self.makeReport = makeReport
        self.forwarder = forwarder
        self.loadForwardTargets = loadForwardTargets
        self.reminders = reminders
        self.scheduling = scheduling
        self.transcripts = transcripts
        self.translations = translations
        self.stickers = stickers
        self.emojiStatuses = emojiStatuses
        self.encryption = encryption
    }
}
