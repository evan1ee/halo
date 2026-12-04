# Roadmap task notes (archive)

Full build notes moved out of [ROADMAP.md](../ROADMAP.md) §3 to keep the roadmap cheap to read (2026-11-29). The roadmap keeps the status and what is still open; this file keeps how it was built and verified. Facts only; one fact, one place.

## M18-8
**No silent failures**

built 2026-11-26 as far as the lint rule goes; open: `ActionGuard` is on message and room-list changes only (other screens keep their own `isWorking` flags), a double-tap test per remaining action, and `try?` without `await`

## M18-11
**Delivery under faults**

built 2026-11-26: every kind exactly once under lost answer, 429 and drop; kill with messages waiting, token refused mid-send; half-open sync 39 s → 24 s; open: a sticker is not queued so a failure is shown, not retried; a real token refresh (needs a Synapse with short token lifetimes, M18-6)

## M19-2
**Incremental timeline**

part built 2026-11-26: rows are cached per item including midnight divider rollover, so one new message maps one row; open: the grouping, state-run and profile passes still walk every item, and none of it runs off the main actor; timings on a device 📱

## M19-3
**Incremental room list**

built 2026-11-26: the adapter sends real insert/move/update diffs; open: the adapter against a server with 1,000 rooms (`ScaleMeasurements`), timings on a device 📱; the coordinator still recomputes its summaries and read inputs from the whole list on each change

## M19-5
**Media by file, not memory**

built 2026-11-27: full-size photos in `PagedPhotoViewer`, file/video opens, drag-out and gallery exports stream via `MediaPort.file` (`useCache: true`, decoded straight from disk by `ImagePipeline.decode(fileURL:)`); file opens show progress and cancel; own photos upload a 600 px thumbnail cached in the SDK store (`mediaRequests=0` after restart); room and global galleries paginate via `RoomMediaGallerySession`; verified on real Synapse + fault proxy for encrypted files, 0-request cache hits, own-thumbnail restart and gallery paging; open: 100 MB video memory measurement on an iPhone 📱

## M19-7
**Sync and energy**

built 2026-11-27: G-SCALE outcome kept classic sync; `SyncEnergyPolicy` lengthens long poll to 12 s under the 15 s half-open cutoff, adds interruptible idle rests (15 s Low Power / 25 s hot), pauses offline retries until connectivity returns, stretches backoff and `BGAppRefreshTask` interval, and pauses speculative room warming and the periodic read-state auditor under Low Power Mode / thermal stress; empty idle long-polls skip 1,000-room FFI scans, diffs, read-state re-evaluation, and widget writes; persisted derived `EventTimeCache` fixes GA-28 (`eventFetches=0` on relaunch, cleared on sign-out); open: 1 h idle energy NFR-15 and scale device timing on an iPhone 📱

## M19-9
**Zero flash and jump audit**

built 2026-11-26/27, [MOTION_AUDIT](../testing/MOTION_AUDIT.md): D-MOT-1/D-MOT-2 fixed for every room (D126: tapped room starts before push; tap → first rows 35–46 ms median on simulator, 236 ms first room of launch; 0 empty frames on films); all 12 transitions filmed with exact post-end dark/light calibration and visually inspected (`launch`, `room-open-close`, `room-open-other`, `keyboard`, `send`, `reaction`, `edit`, `appearance`, `background`, `scroll-up`, `history-prepend`, `reconnect`); D-MOT-3 history-prepend teleport fixed via `PrependedAnchor.firstStableID(in:)` + non-animated `withTransaction` re-anchoring (unit regression test; ~1-viewport SwiftUI `List` estimated-height residual documented); `motion_audit.py --assert` blank-frame check and `HaloUITests.testRoomOpenShowsRowsAtNewestWithoutSpinner` added; open: physical iPhone room-open check and a room with photos on re-open 📱

2026-11-29, founder report on iPhone (a flash when the chat list loads): the loading placeholder was an inset card on grey for
about a quarter of a second before the plain white list. It now uses the list's style and row measures (new rendering test
failed first; a re-recorded simulator launch shows no background or row jump). The same report said "Offline — waiting to
reconnect" appeared often: a single failed sync request showed the banner, and the retry was a 12 s long poll. The retry now
answers at once and `.offline` is published only after 4 s offline (SYNC_ENGINE §1; new tests failed first, 14 fault tests
pass). On the iPhone 16 the matched placeholder still blinked for about 0.2 s before the chats (the founder: the swap itself is
the flash), so it now appears only after 500 ms of loading (new test failed first); the phone's recording then went from the
launch screen to the chat list with no placeholder. The same phone showed the banner about 19 s after a cold launch, and the dev
server received no request from it in a three-minute run: that phone couldn't reach its server, so there the banner was right.
Why requests drop on the founder's other phone (a real server) isn't known.

2026-11-29, founder report: signing out offline left a spinner for a long time before the sign-in screen. Sign-out waited
for each server request in turn (receipts, sticker use, pusher, then logout with the SDK's own retries and 15 s limit).
The requests before logout now start together, and each of the two server steps gets 2 s before sign-out goes on
(AUTHENTICATION FR-8; two tests with a server that never answers failed first). A review of that change found that the
logout left running could still refresh its token and write it back to the Keychain; a session's clients now lose that
access when it is let go of (test failed first). Not yet timed on a phone that is offline 📱.

## M20-2
**Voice and audio in the bubble**

built 2026-11-27: `AudioPlaybackRate` / `WaveformResampler` / `AudioPlaybackMath` in `HaloDomain`; `TimelineMapper` + `MatrixTimelinePort` map and send MSC3245 voice flag + MSC1767 waveform + duration; `VoiceRecorder` captures metering waveform; `AudioPlaybackController` + `AVAudioPlayerEngine` on `TimelineViewModel` stream from disk, play AAC and Element Ogg Opus `.ogg` at 1×/1.5×/2×, keep playing while scrolling, handle call interruptions and route changes, and extract waveforms via `AVAssetReader`; `AudioBubbleView` supports horizontal-only scrubbing, Light/Dark/AX5, and VoiceOver adjustable seek; verified by `AudioPlaybackTests`, `AudioPlaybackControllerTests` incl. real Ogg Opus + WAV, `InteropTests`, and `sendFiles` contract; open: live phone call / Bluetooth headphones & VoiceOver check on a physical iPhone 📱

## M20-3
**Video**

built 2026-11-27, removes GA-18: `VideoDisplayMetrics` + `VideoPreparing` + file-backed `OutgoingFile` with caption/dimensions/thumbnail in `HaloDomain`; `VideoPreparer` in `HaloPlatform` reads rotated portrait/landscape dimensions, duration, and 600 px JPEG poster; `MatrixTimelinePort` uploads via `UploadSource.file` with caption + thumbnail and `TimelineMapper` maps `VideoMessageContent.caption`; `VideoPosterView` shows portrait/landscape posters inline with duration badge, caption, FR-7 preview gate, and progress + cancel while streaming via `MediaPort.file`; `VideoPlayerSheet` presents native `AVPlayerViewController` from disk with Save to Photos + Share + temp cleanup; Gallery & Files stage videos in the composer with captions; verified by `VideoDisplayTests`, `VideoPreparerTests` (real H.264 portrait + landscape MP4s), `VideoPlaybackAndSendTests`, Light/Dark/AX5 snapshots, `InteropTests`, and `sendFiles` contract; open: 100 MB video memory & physical-device rotation/Save to Photos check 📱

## M20-4
**Polls**

built 2026-11-27, removes GA-19: `PollDetails`/`PollVisibility`/`PollOption` in `HaloDomain`; `TimelinePort` + `TimelineCoordinator` + `MatrixTimelinePort` implement `votePoll` (`sendPollResponse`) and `endPoll` (`endPoll`) and map own selection, multi-select, voter totals, and disclosed/undisclosed visibility in `TimelineMapper`; `PollCardView` renders interactive single/multi-select options, proportional result bars, hidden counts for undisclosed open polls, honest dashed pending-vote feedback until server confirmation, error rollback, and confirmation before ending own polls; verified by `PollDetailsTests`, `PollInteractionTests`, Light/Dark/AX5 snapshots, and two-account live Synapse `InteropTests.pollsTwoAccounts` (AC-M5)

## M20-5
**Camera**

built 2026-11-27, removes GA-20: `NSCameraUsageDescription` in `Info.plist`/`Info-Debug.plist`, pure `CameraAccessPolicy`/`CameraAuthorizing` in `HaloDomain`, lossless video GPS stripping via `AVMetadataItemFilter.forSharing()` in `VideoPreparer` (D56) alongside `ImagePreparer` EXIF/GPS stripping, `CameraPermissionController` + `CameraEntryButton` + `CameraStatusSheet` (denied/restricted/unavailable + Open Settings) + native `CameraPickerSheet` (photo + 60 s video) at the top of `GalleryTab`; verified by `CameraAccessTests`, `VideoPreparerTests.stripsVideoLocationMetadata`, `ImagePreparerTests.stripsGPS`, `CameraCaptureTests`, and Light/Dark/AX5 snapshots; open: live hardware photo/video capture & permission prompt on a physical iPhone 📱

## M20-6
**Forward**

built 2026-11-27: `ForwardPayload`/`ForwardTarget`/`ForwardPolicy`/`ForwardOutcome` in `HaloDomain`; `ForwardCoordinator` in `HaloApplication` downloads/decrypts media once via `MediaPort` (streaming video/audio/files to disk, M19-5) and forwards text, photos, videos, audio/voice, files, stickers (`mxc://` + `StickerInfo` mapped in `TimelineMapper`), and named locations to one or more chats, freshly re-encrypted by each target room's SDK session; searchable multi-select `ForwardSheet` shows encryption badges, warns explicitly before leaving an encrypted room, and retains failed rooms selected for retry on partial failure; verified by `ForwardingTests`, `ForwardCoordinatorTests`, `ForwardSheetTests`, Light/Dark/AX5 snapshots, and live Synapse `InteropTests.forwardEncryptedPhotoAndTypes` (AC-M4)

## M20-8
**Room lifecycle**

built 2026-11-27, removes GA-23: `RoomSuccessor`, `RoomJoinAccess`, `RoomLifecyclePreview`, `RoomPreviewPresentation`, `RoomBannerState`, and `RoomLifecyclePolicy` in `HaloDomain`; `RoomPort` + `MatrixRoomPort` map `successorRoom()` and local `membersNoSync()` ban state, and implement `forget`, `previewRoom` with local fallback, `knock`, and `inactiveRooms` without touching `ReadStatePolicy` or the active room list; `RoomLifecycleBanner` replaces the composer for upgraded/left/banned/knocked rooms with Go to new room, Leave and forget, Forget, and Cancel request actions; `RoomDetailsView` surfaces the upgraded-room section; `RoomPreviewSheet` previews Matrix room links and unjoined successors across all 8 states; `InactiveRoomsView` in the room-list menu manages pending knocks, left rooms, and banned rooms with zero stuck rows; verified by `RoomLifecycleTests`, `RoomLifecycleViewModelTests`, Light/Dark/AX5 snapshots, and live Synapse `InteropTests.roomLifecycleStates`

## M20-9
**Who read it, what happened**

built 2026-11-27: `ReadReceiptEntry` and `ReadReceiptPolicy` in `HaloDomain` normalize receipts to match Element Web (excluding signed-in user and message sender, newest timestamp first, deterministic tie-breaking); `TimelineMapper` maps `Receipt.timestamp` and `eventTypeRaw`; `TimelineViewModel` + `RowView` display up to 3 reader avatars + `+N` under both own and others' confirmed messages with strictly 0 pt layout jump (reserved 16 pt footer on tail rows, trailing gutter overlay on mid-run rows); `ReadersView` shows read timestamps and links to `MessageInfoView`; `MessageInfoView` (long-press → "Message info" & VoiceOver action) shows sender, exact timestamp with seconds, delivery/encryption/edit/pin status, copyable event ID, full readers with timestamps, reactions, and View source; verified by `ReadReceiptPolicyTests`, `MessageReceiptsAndInfoTests` incl. 0 pt layout-jump regression test & Light/Dark/AX5 snapshots, and 3-account live Synapse `InteropTests.readReceiptsOnOthersMessagesAndTimestamps`

## M20-10
**Text rendering**

built 2026-11-27, removes GA-30: `MentionFormatter.html(_:mentions:)` in `HaloDomain` and `MatrixTimelinePort` send clean plain-text `body` alongside HTML `matrix.to` pills and `m.mentions` via `messageEventContentFromHtml`; pure linear-time `RichTextParser` in `HaloBotRendering` parses fenced code blocks with language, `data-mx-spoiler` with optional reason, bounded tables (≤ 12 cols × 50 rows), nested ordered/unordered lists (≤ 6 levels), headings, and blockquotes while dropping scripts/styles/iframes/images and dangerous URL schemes with zero network fetches; `RichTextMessageView` renders code blocks with one-tap Copy, tap-to-reveal spoiler pills, scrollable grids, and nested lists while keeping plain/simple inline messages on the single-`Text` fast path; verified by `MentionFormatterTests`, `RichTextParserTests` incl. hostile HTML stress fixtures, `RichTextRenderingTests` Light/Dark/AX5 snapshots, and live Synapse `InteropTests` with `GA-30` known issue removed

## M20-11
**Search inside a room**

built 2026-11-28: pure `RoomSearchNavigator` & `RoomSearchIndexNotice` in `HaloDomain`; `MessageSearchEngine.makeRoomSearchCoordinator()` + `roomCoverage(for:)` in `HaloApplication` so in-room search refreshes live and prioritizes the open room without disturbing global search; `RoomSearchViewModel` + `RoomSearchBar` in `FeatureTimeline` with previous/older `↑` and next/newer `↓` stepping across pages, M20-1 focused jumps leaving read state unaffected, thread-match handoff, empty/indexing/offline/error+retry states, and Light/Dark/AX5 + VoiceOver support; toolbar `⌘F` button and Room Info "Search in chat" entry; verified by `RoomSearchNavigationTests`, `MessageSearchEngineTests.roomSearchCoordinatorIsolation`, `RoomSearchViewModelTests` incl. Light/Dark/AX5 snapshots, and live Synapse `SearchContractTests.inRoomSearchAndFocusedJump`

## M20-12
**Basic moderation**

built 2026-11-28: `RoomPowerLevel` incl. room v12 `.infinite` creator, `RoomModerationPermissions`, and pure `RoomModerationPolicy` in `HaloDomain`; `RoomPort` + `MatrixRoomPort` implement live power-level gating via `RoomPowerLevels` + `room.member(userId:)` and `kickUser`/`banUser`/`unbanUser`/`bannedMembers`; `RoomDetailsViewModel` + `RoomDetailsView` show `Creator`/`Admin`/`Moderator` role badges, gated remove/ban/unban menus/swipe/context actions with confirmation & optional reason, a `Banned` section, double-tap protection, honest refusal/offline explanations leaving state unchanged (AC-ROOM-4), and Light/Dark/AX5 + VoiceOver support; verified by `RoomModerationPolicyTests`, `RoomModerationViewModelTests` incl. Light/Dark/AX5 snapshots, and live Synapse 2-account `InteropTests.basicModerationPowerLevelsAndActions`

## M20-13
**Storage**

built 2026-11-28: `MediaCacheRetention` (D55: 1 GB / 30 days default), `StoreSizeBreakdown`, `MediaCacheClearResult`, and `StoragePort` in `HaloDomain`; `StorageCoordinator` + `PreferencesStore.mediaCacheRetention` in `HaloApplication`; `MatrixStoragePort` + `MatrixSessionPort` using SDK `getStoreSizes()` and `setMediaRetentionPolicy` to clear only cached media while preserving `cryptoStore`, `stateStore` send queue, and `halo.sqlite`; `StorageSettingsSection` + `StorageSettingsViewModel` in `FeatureSettings` with store-size breakdown, retention pickers, confirmation alert, honest freed-bytes/error feedback, and Light/Dark/AX5 + VoiceOver support; verified by `StorageModelsTests`, `StorageCoordinatorTests`, `UserDefaultsPreferencesStoreTests`, `StorageSettingsTests` incl. Light/Dark/AX5 snapshots, and live Synapse `StorageContractTests.clearMediaCacheFreesMediaAndPreservesKeysAndUnsent`

## M20-14
**Notification keywords**

built 2026-12-01 (D150, ADR-0026): `NotificationKeywordsPort` + pure `NotificationKeywordPolicy` (64 characters, 25 keywords, no `*`/`?`, duplicates ignoring case) in `HaloDomain`, `FakeNotificationKeywordsPort` in `HaloTestSupport`; `MatrixNotificationKeywordsPort` over `GET /pushrules/`, `PUT`/`DELETE /pushrules/global/content/{keyword}` (the pinned SDK can only say that keyword rules exist; rule ID = pattern = keyword, actions notify + sound + highlight; the server's `.m.rule.contains_user_name` and disabled rules aren't listed); `NotificationKeywordsViewModel` + `NotificationKeywordsView` in `FeatureSettings` (row "Keywords" under the notification defaults, add field, swipe or VoiceOver action to remove, honest errors via `HaloErrorCopy`, the typed text kept on failure); verified by `NotificationKeywordPolicyTests`, `NotificationKeywordsTests`, `MatrixNotificationKeywordsPortTests`, the contract test `AdapterContractTests.keywords` (add, read back, rule on the server, a peer's message with the word in other capitals listed in `GET /notifications?only=highlight`, remove, gone) and the UI test `testNotificationKeywordsAddAndRemove`. Encrypted rooms: not checked (the server can't read them; UNREAD_STATE §9), the screen says keywords may not notify there. The app does not show the matching message differently: highlight is the existing `highlight_count` path.

## M20-15
**App Lock**

built 2026-12-01 (D147): in `HaloDomain` the pure `AppLockPolicy` (state machine: cold start, background, active, unlock, switch), `AppLockDelay`, `AppLockStamp` (wall + monotonic seconds; `hasExpired`), the ports `AuthenticationPort`, `AppLockStatePort`, `AppLockSharedFlagPort`, `AppLockClock`, `HaloErrorCopy.Activity.appLock`, and `PreferencesSnapshot.appLockEnabled`/`appLockDelay`; `AppLockCoordinator` (scene events, unlock, switch with a check, delay) and `ShareGateModel` in `HaloApplication`; fakes in `HaloTestSupport`; `LocalAuthenticationPort`, `SystemAppLockClock`, `UserDefaultsAppLockStateStore`, `AppLockSharedFlag` in `HaloPlatform`; `AppLockScreen` and `AppLockWindowPresenter` (a `UIWindow` at `.alert + 1`) in `HaloDesignSystem`; the Security rows in `FeatureSettings`; `UnreadChatsSnapshot(appLockEnabled:)` for the widget; the gate in `ShareViewController`. Choices not fixed by D147: the lock screen is a separate window, not an overlay, because a sheet presented from the root view sits above any overlay; Unlock is a button (no automatic prompt when Halo opens, as the decision says; one prompt per tap avoids a prompt loop with the `inactive` phase the system sheet causes); the delay's start is `.background`, so a pull of Control Centre or the Face ID sheet itself never counts; the stamp is cleared whenever Halo is in front, so a crash locks; a cold start inside the delay since the last background stays open (iOS may end a background app); the extension asks every time (it can't know the app was just unlocked); the passcode being removed later keeps Halo locked with an explanation; the "Hide content in app switcher" setting stays but App Lock forces the cover. Verified on the iPhone Air simulator only through the scripted check (`-halo.debug.authResult`, Debug builds; see TEST_STRATEGY §7b); the simulator can't answer a real Face ID prompt from a test, and the app-switcher picture, VoiceOver behind the lock, the extension's prompt and widgets on a phone were not checked.

## M20-16
**Multi-select (copy, forward, delete)**

built 2026-12-01, D151: `RedactionPermissions` + `MessageSelectionPolicy` (limit 50) and `ForwardBatchOutcome` in `HaloDomain`; `TimelineSession.redactionPermissions()` (default own only) answered by `MatrixTimelineSession` from `RoomPowerLevels.canOwnUserRedactOwn/Other`; `ForwardCoordinator.forward(_ payloads:, to:, only:)` (one message prepared at a time, sent to every chat before the next, failures per chat and index, retry sends only the missing ones); `HaloErrorCopy.Activity.deleteMessages`. In `FeatureTimeline`: `TimelineSelectionModel` (owned by `TimelineViewModel.selection`: event-ID set, timeline-order reads, copy text, forward model, one-by-one delete with a one-sentence report), `SelectableRow` (check mark by modifiers, so the row keeps its identity and swipe actions) and `SelectionBar` in `TimelineSelectionViews`, "Select" in `MessageActionsSheet` and as an accessibility action, `ForwardViewModel(payloads:)` and a "N messages" banner. Finding (live Synapse): `redactEvent` of another person's message without power doesn't throw (the SDK sends it from the room's queue) and the 403 then holds up every later send in that room, so the UI must never send one; Delete is gated by the power levels. Verified by `TimelineSelectionTests` (11), `ForwardCoordinatorTests` batch tests, `MessageSelectionTests`, `HaloErrorCopyTests`, `HaloUITests.testSelectTwoMessagesAndCopy`, and `AdapterContractTests.multiRedaction` (a peer's message stays without power, goes at power level 50; leaves nothing behind).

## M20-17
**Link previews**

built 2026-12-01, D148 (founder): `LinkPreview` (OpenGraph JSON → card fields, text tidied and cut at 160/400 characters, picture only when it is an `mxc://` address), `LinkPreviewPort`, `LinkPreviewSettings` (two switches, `allows(roomIsEncrypted:)`, unknown counts as encrypted) and `LinkPreviewLinks.firstLink` (first `http(s)` address, sentence punctuation and unbalanced brackets taken off; skips addresses with a password, `matrix.to`, KLIPY media) in `HaloDomain`; `PreferencesSnapshot.linkPreviews` / `linkPreviewsInEncryptedChats` (both default `false`, `halo.linkPreviews*`); `LinkPreviewCoordinator` in `HaloApplication` (reads the switches on every call and never touches the port while they say no; per-address in-memory cache of 200, `.nothing` kept, failures for 60 s, one request for concurrent callers, fragment dropped, `reset()` on sign-out, Clear cache and memory warnings); `FakeLinkPreviewPort` (records requests) in `HaloTestSupport`; `MatrixLinkPreviewPort` over `Client.getUrlPreview(url:, ts: nil)`. In `FeatureTimeline`: `TimelineRow.linkPreviewLink`, `TimelineViewModel.linkPreviewURL(for:)` (reads the switches and the room's encryption, so cards come and go with the switches) / `linkPreview(for:)` / cached reads, `LinkPreviewCardView` under the bubble (tap → `openURL`, `ScrollFriendlyTapButtonStyle`, design tokens, no animation). Settings: a "Link previews" section with two switches and the footer that says the homeserver sees the link. `infra/dev` Synapse: `url_preview_enabled: true` with the usual private-range blacklist and 127.0.0.1 whitelisted (the contract test previews the server's own `/_matrix/static/` page).

Choices (not in the roadmap line): the card is for the first link only; no preview for notices, own unsent messages, captions, emotes or bot cards; a failure shows nothing and is retried after 60 s, a page with nothing to show isn't asked again; no disk cache (the SDK's media store already keeps the picture); the image is a 64 pt thumbnail of the homeserver's copy, never loaded from the page's own site. Known limits: the card appears when the preview arrives, so a row can grow once (the room view's list measures it like any row; cached previews are drawn on the row's first frame, so scrolling back doesn't resize); the SDK's own endpoint choice (v1 with a fallback to the legacy path) is the SDK's, checked on Synapse 1.165 only (see the contract test); the Settings switches are device-level, not synced.

Verified by `LinkPreviewTests` (defaults off, gating, link extraction, OpenGraph parsing), `LinkPreviewCoordinatorTests` (no request with both off, with only the second on, encrypted and unknown rooms, switches read every time, cache, failure back-off, shared request, bound, reset), `LinkPreviewTimelineTests`, `UserDefaultsPreferencesStoreTests`, `LinkPreviewContractTests` and the UI test `testLinkPreviewAppearsOnlyAfterOptIn`.

## M20-18
**Unread tools**

built 2026-12-01 (D149): `RoomSummary.isLowPriority` (the adapter reads `RoomInfo.isLowPriority`; only joined chats count), `RoomPort.setLowPriority` (`Room.setIsLowPriority`; the SDK drops the favourite tag when a chat becomes low priority and the other way round, as Element does; the contract test checks it). The room list view model splits the matching chats into the main list (paged as before) and `lowPriorityRows`; the section is a header button with the count and a quiet dot while collapsed and holding something unread; search shows one flat result list. The badge: `RoomReadSnapshot.lowPriority` (so a tag change reaches the evaluation with the inputs it applies to) → `ReadStateCoordinator` passes it to `BadgeCalculator.attentionCounts(lowPriority:)`; the per-room counts that icon and widgets read, `BadgeSnapshot.lowPriority` and the extension's baseline (`AttentionBaseline.lowPriority`, optional in the stored JSON so an older baseline still decodes) all come from that one evaluation, so a push in a low-priority chat is shown and recorded but leaves the badge alone. Mark all read: `ReadStateCoordinator.markAllRead()` picks the joined chats that show a count, a dot, a bold title or a manual unread flag (`unreadRooms()`) and calls `ReadReceiptCoordinator.markRoomRead` for each, four at a time (`markAllReadConcurrency`), so the policy sees the read positions and one evaluation updates list, icon and widgets; a chat that fails is counted and doesn't stop the others (one banner: "Some chats couldn't be marked as read"). Tests: `BadgeCalculatorTests.lowPriorityRoomsDoNotCount`, `BadgeCoordinatorTests.lowPriorityIsOutOfTheBadge` / `lowPriorityRecordDoesNotCount` (the badge test), `NotificationProcessorTests.lowPriorityPushLeavesTheBadge`, `RoomListCoordinatorTests.lowPriorityInSnapshot`, `MarkAllReadTests` (policy path, failure, 300 chats bounded at four, nothing to do), `RoomListUnreadToolsTests`, `AttentionCacheTests.lowPriorityBaseline`, contract test `AdapterContractTests.lowPriority`.

## M20-19
**Unknown message types**

Halo mapper ready 2026-11-28: `TimelineMapper` maps `MessageType.other(_, body)` to the sender's fallback text; verified on live Synapse with `matrix-rust-sdk` 26.11.17 that `room.timeline()`, `TimelineFilter.all`, and `TimelineFilter.eventFilter(.exclude([]))` all still omit custom `msgtype` events upstream before the FFI diff listener — requires upstream SDK change 📤

Upstream check 2026-12-01: still blocked. Tracked upstream as matrix-org/matrix-rust-sdk#7211 (no way to show a custom `msgtype` from the FFI); the fix, matrix-org/matrix-rust-sdk#7512 (opt-in to custom msgtypes in the UI timeline and FFI), is an open draft (last updated 2026-11-18). No commit on the timeline crate since 2026-11-15 changes this, so a bump past 26.11.17 (latest 26.12.01) wouldn't help. Re-check when #7512 merges, then bump and run `InteropTests.incoming`.

Path chosen 2026-12-01 (D152, ADR-0027): Halo's bindings patch adds a timeline filter that can admit all unknown msgtypes, so M20-19 can close on the first patched build without waiting for #7512 (set `all_unknown_msgtypes`, then run `InteropTests.incoming`).

## M21-1
**State matrix**

built 2026-11-28, closes UX-19: extended `LoadingState` with `.rows`, `.grid`, and `.detail` skeletons, added icon + AX5 vertical stacking to `ErrorState` and `HaloBanner`, and added retryable failure UI to `PagedPhotoViewer`; replaced bare list/grid/detail spinners and raw error/empty views across `GlobalMediaGalleryView`, `RoomDetailsView`, `RoomMediaGalleryView`, `UserProfileView`, `BotActivityView`, `NewChatView`, `MessageSearchResultsSection`, `TimelineView`, `PinnedMessagesSheet`, `EditHistoryView`, `StickerPanelView`, `KlipyPanelView`, `StickerLibraryView` + `StickerLibraryViewModel.loadFailed`, `AddToStickerPackSheet`, `DevicesSettingsView`, `StickerPackSettingsView`, and `RecoveryView`; recorded full S1–S15 state matrix in `SCREEN_SPECIFICATIONS.md`; verified by `StateComponentsTests` incl. Light/Dark/AX5 snapshots, `StickerLibraryViewModelTests.surfacesLoadFailureAndRecovers`, and `UserProfileViewModelTests.failedLoadRecoversOnRetry`

## M21-3
**Motion and system settings**

built 2026-11-28, closes UX-20 and removes GA-25: expanded `HaloMotion` with `animate`, `snappy`, `gentle`, `highlightFade`, `panelExpand`, `keyboard`, `scroll`, `slide`, `scalePop`, `haloSymbolReplace`, `haloSymbolPulse`, and `haloNumericTextTransition`; added `HaloAccessibility` (`haloBarBackground`, `haloOverlayPillBackground`, `haloContrastBorder`, stroke/opacity scaling for Increase Contrast & Bold Text); routed every production `withAnimation`, `.animation`, sliding/scaling `.transition`, and `.symbolEffect` across `HaloDesignSystem`, `FeatureTimeline`, `FeatureOnboarding`, `FeatureMedia`, `FeatureSettings`, and `HaloApp` through `HaloMotion` and Reduce Transparency / Increase Contrast / Bold Text; added SwiftLint `no_raw_with_animation` and `no_raw_animation_modifier` rules with 0 violations; verified by `MotionAndAccessibilityTests` with per-setting screenshots

## M21-4
**Visual regression tests**

built 2026-11-29: `HaloVisualRegressionTests` renders 8 component and screen scenarios in 6 modes and compares text fingerprints with committed baselines, no new dependency and no binary file; found and fixed the notification priming icons overlapping their titles at AX5; limits in TEST_STRATEGY §7b

## M21-6
**Localisation**

built 2026-11-29, removes GA-24, closes TD-20: a String Catalog in every module that shows text (16 package modules), the app, widget and Share extensions, App Shortcuts and the permission texts (about 1,500 strings, English plural forms). HaloCore looks strings up with `coreString` / `coreCount` (D129). `scripts/check_localisation.py` (15 unit tests) runs in `prepush.sh` and `boundaries.yml`; `scripts/sync-strings.py` rebuilds the catalogs. Places that branched on English text use typed state (recovery-key buttons, placeholder-row icons, media, emoji and theme titles, Matrix-link errors). Found on the way: iOS ignores a catalog whose only written values are plural forms ("1 unread messages"), and the theme names were made from code names. `testPseudoLanguageShowsNoHardcodedOrClippedText` walks sign-in, or the chat list and Settings, with doubled strings. The project turns on `SWIFT_EMIT_LOC_STRINGS` (checked by `check_localisation.py`): without it an Xcode build marked the app and extension entries stale and emptied `AppShortcuts.xcstrings`

## M21-7
**Copy**

built 2026-11-29, closes TD-22: every sentence chosen from a `HaloError` moved to `HaloErrorCopy` (HaloDomain) — the maps in the
profile, room-details, new-chat, room-lifecycle, sign-in, recovery, sticker, media, search, timeline, share and Matrix-link code
and `RoomModerationPolicy.errorMessage`. One voice for offline ("Can't reach the server…"), no "you appear to be offline", no
sentence built from a verb fragment in the moved code, no error code on screen (recovery, sign-in, sticker, media gallery and
verification alerts showed one); `SessionCoordinator`, `EncryptionCoordinator`, the sticker panel and the media gallery log the
code. A rejected session outside sign-in no longer says the password was wrong. Two "action" alert titles now read "That didn't
work". `check_localisation.py` keeps it that way. Found on the way: `SessionCoordinator.start()` could take a finished restore
for a timeout (the cancelled timer answered first), which was the long-known `SessionCoordinatorTests` flake (2 of 20 runs on
the old code, 0 of 100 after the fix). And homeserver discovery waited for the SDK's call past its 20 s limit (about a minute on
an unreachable address in the simulator): a task group waits for a child that ignores cancellation. It now answers at the limit.

## M21-9
**First run without an account**

built 2026-11-29 (D130, the founder's answer to Q-SIGNUP): the server screen has "No account yet?" under "Continue", saying that
accounts come from a provider and that Halo doesn't create them, with a link to `servers.joinmatrix.org` that is labelled as a
community website Halo doesn't run. Opening it puts the keyboard away: the accessibility audit first failed on the link and the
note because the keyboard covered them. `testSignInExplainsWhereToGetAnAccount` failed before the change. The pseudo-language
walk's signed-out branch had never run (it looked for a title reading just "Halo"); it now passes on a signed-out simulator and
also opens the account help.

## M21-5
**VoiceOver, Voice Control, full keyboard**

part built 2026-11-29: audits of Chats, a chat, the sticker panel, Settings and the sticker library, run on the simulator and the
iPhone 16 (opt-in, `TEST_RUNNER_HALO_RUN_AUDITS=1`). Fixed, tests first: composer symbols outgrew their buttons and panel tab
titles were cut at the largest text sizes; the empty sticker panel's button sat under the floating tabs at every size. Findings
still open, not yet judged real or system-drawn: small hit areas in the timeline (no element named); the toolbar avatar initial
(contrast, Dynamic Type) over photos; "partially unsupported" Dynamic Type and "may be clipped" on Settings rows and navigation
titles; contrast on "Set up recovery key", "Jump to unread" and some timestamps; the capped panel tabs report "partially
unsupported". Not done: VoiceOver, Voice Control and hardware keyboard by hand 👤📱.

second step 2026-11-30 (iPhone 16 and simulator): fixed, tests first. Timeline sender names, times, the failed-status text and the
sending/sent/failed marks count as no interaction (`timelineMetadata()`): the row's double tap and long press made them tiny tap
targets (6 "Hit area is too small" findings); the "Seen by" receipt avatars button has a 45 pt tap area. "Jump to unread" is
`textPrimary` on an opaque `bgElevated` capsule in every mode (blue on a see-through pill over a lavender own bubble failed
contrast). New `haloToolbarTitle()` (min height 44, header trait, large content viewer) for the glass titles of Settings,
Acknowledgements, the sticker library, a sticker pack and the media gallery; the audit still reports "Dynamic Type partially
unsupported" for it because the bar clamps it. New `testTimelineTextAndMarksAreNotTinyTapTargets` (not gated; failed first with 6
findings on the device and with the receipt button on the simulator); audits wait until the screen is still. Still open: Settings
pages report many contrast, Dynamic Type and clipped findings, often with `element == nil` and frames that don't match the
screenshot, even on black text on white rows: probably an audit artefact (the Dynamic Type part reflows the List before contrast
is measured). Next experiment: run the `.contrast` audit alone first, then the other types. Also open: "photo check …" and
"contractpeer" contrast under the top bar glass in the timeline and the sticker panel; the panel tabs Emoji/GIFs/Stickers are capped
on purpose; "may be clipped" on plain Label rows (Profile, Sessions, Change password, Sticker library) judged system forecasts, not
proven; toggle labels "partially unsupported" at normal size only.

audit passes 2026-11-30 (iPhone 16, founder, D96 amended, D131, D132): `audit` now measures contrast alone first, then the other types,
then (largest-text run only) `.dynamicType`/`.textClipped`; the screen is still between passes and a pass that times out
(code -56) is retried once. Contrast alone cut the Settings contrast findings from 26 to 6, so most were the Dynamic Type reflow.
Contrast under the top bar's glass, under a floating pill or outside the window is skipped. The title capsule and panel tabs keep
bar size with the Large Content Viewer (D132). Result: the default-size audit passes everywhere; at AX5 only Settings fails:
"may be clipped" on Profile, Sessions ("Ses-sions" breaks mid-word), Change password, Sticker library, plus element-less
text-size findings on settings-2, -3, -4, -6, -11, -12, -13. Next: identify them (`app.debugDescription` at AX5), then the hand checks.

third step 2026-11-30 (iPhone 16, founder, D96 amended again): cause found. At accessibility text sizes the Settings List's labels
put the icon above the title (`AccessibilityStackedLabels`/`StackedLabelStyle`) and the Diagnostics row puts its "N unexplained"
count under the title; side by side the titles were squeezed and broke mid-word ("Ses-sions", "Di-agnostics"), which the AX5 audit
reported as "may be clipped" on Profile, Sessions, Change password and Sticker library; the element-less findings on settings-2 to -14
went away with the same fix. Normal sizes are unchanged. D96: "Potentially inaccessible text" findings without an element are
skipped (one came and went on a different Settings page in each iPhone 16 run, with or without a change); with an element they still
fail. Result on the iPhone 16: `testSignedInRootScreensPassAccessibilityAudit` and `...AtLargestText` both passed (Chats, a chat,
the sticker panel, every Settings page, the sticker library); sign-in and launch audits passed in every run. One earlier
AtLargestText run had the test runner exit unexpectedly 44 s in (before Settings); the rerun alone passed. The two tests pass but stay
opt-in (`TEST_RUNNER_HALO_RUN_AUDITS=1`): each takes about 3 minutes and needs a signed-in device. AC-UX-8 is met by tests on the
signed-in root screens on the iPhone 16. Only the hand checks of AC-UX-9 remain 👤📱: VoiceOver-only golden path (sign in, open a
room, send, react, leave), Voice Control, a full hardware keyboard; plus a look at the new "Jump to unread" capsule.

## M21-8
**iPad and large screens**

landscape media on iPhone built 2026-11-29: the project allowed an iPhone only portrait, so the viewers never turned. The app
delegate now answers per `MediaOrientation`: portrait on an iPhone except while the photo viewer or video player is up.
`testMediaViewersTurnWithTheIPhone` (failed first) passed on an iPhone 16: both viewers turn, the chat list and chat stay
portrait, closing with the phone still sideways returns to portrait and the chat's lowest picture or video is where it was.
Seen on the recording: while a viewer closes sideways, the chat shows sideways for under a second before it turns back. The
dev account's videos are 25-byte fakes, so only the player's error screen was seen in landscape. iPad checks of HANDOFF §5
are open 👤📱.

## M22-8
**Store presence: review account**

Built 2026-12-01 (D146, replaces D143's dedicated server): `infra/review/seed.py` seeds a reviewer account, four sample accounts and
five sample rooms on the founder's existing homeserver; `check.py` is the acceptance ("a fresh reviewer can sign in and see
messages"). Runbook: [infra/review/README.md](../../infra/review/README.md). Verified on the local `infra/dev` Synapse only (seed
twice, check once; both account-creation routes); not yet run against the founder's server 👤. The encrypted sample room is created
empty (no device keys over HTTP). Screenshots and metadata are open 👤.

## Re-plan 2026-11-25
**Where the previous M17–M19 items went (D121)**

room-open and thumbnails → M19-4, M19-5 · crash safety and silent errors → M18-8 · accessibility and motion → M21-3, M21-5 ·
state coverage → M21-1 · file sizes → M21-10 · localisation → M21-6 · forward → M20-6 · in-room search and jump → M20-1, M20-11 · rendering and previews → M20-10, M20-17 ·
voice and video → M20-2, M20-3 · multi-select → M20-16 · message details → M20-9 · Spaces, roles editor, QR → §10 · moderation → M20-12 · links → M18-9 · App Lock → M20-15 ·
storage → M20-13 · keywords → M20-14. The 1.0/post-launch split is D122.
