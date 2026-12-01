# Feature: Messaging (Composer, Sending, Interactions)

> Priority: P1 · Milestone: M2 · Modules: FeatureTimeline (incl. the composer, D127), `TimelinePort` · Requirements: R-P1-MSG

## 1. Purpose
Send, reply, edit, delete and react reliably, online or offline.

## 2. User stories
- I type with Markdown, mention people, and send; the message appears immediately and shows when it's sent.
- I reply, edit and delete my messages; I react with emoji.
- Offline, my messages wait and go out automatically later.
- I see who is typing.

## 3. Functional requirements
- FR-1 Composer: multiline text, Markdown → HTML (`formatted_body`), mentions picker (`@` → members) producing pills and `m.mentions`. A display name is set by its owner, so in the link text every ASCII punctuation character is backslash-escaped (no HTML, emphasis or nested link from a name) and the user ID is percent-encoded outside the user-ID grammar.
- FR-2 Send via `Timeline.send` / `send_reply` / `edit` / `redact_event` / `toggle_reaction` **[VERIFIED F-FFI-8]**.
- FR-3 Send queue enabled (`enable_all_send_queues`); local echo states: sending → sent → failed (retry / delete via `retry_send` / `abort_send`).
- FR-4 Typing notices: `typing_notice(true)` while typing (throttled 4 s), false on send/clear; show typing users from `subscribe_to_typing_notifications` **[VERIFIED F-FFI-6]**.
- FR-5 Drafts per room kept locally (P2: synced via `ComposerDraft` API).
- FR-6 After sending → read intent at the own event (E1b).
- FR-7 Emoji reactions: quick bar (6 recents) + full picker; custom emoticons from image packs (P2).
- FR-8 Forward text, media, files, stickers and locations to one or more chats, re-encrypted for the target; warns when the target isn't encrypted and the source is. **Built** (M20-6): `ForwardPayload`/`ForwardTarget`/`ForwardPolicy`/`ForwardOutcome` in `HaloDomain`, `ForwardCoordinator` in `HaloApplication` (downloads/decrypts source media once, streams videos/audio/files to disk, sends freshly through each target `TimelineSession` so encrypted destinations get new keys/IVs per AC-M4), searchable multi-target `ForwardSheet` with encryption badges, explicit confirmation alert when leaving an encrypted room, and partial-failure retry for failed destinations. Verified by `ForwardingTests`, `ForwardCoordinatorTests`, `ForwardSheetTests`, Light/Dark/AX5 snapshots, and live Synapse `InteropTests.forwardEncryptedPhotoAndTypes`.
- FR-9 A failed send carries the SDK's reason (`QueueWedgeError`, F-FFI-24): network, refused by the server, or an encryption refusal naming the people or devices **Built** (M18-2): `TimelineEvent.sendFailure` (`SendFailure`) says unverified devices, changed identity, device not verified, session expired, file gone, or other; the status line names the people, and "Send anyway" (SDK `ignoreDeviceTrustAndResend` / `withdrawVerificationAndResend`) is offered only for the first two. Nothing is ever sent unencrypted instead. The SDK default recipient strategy (D117) seldom refuses, so no real-server test makes it refuse; each reason is covered by a mapping test.
- FR-10 Polls: vote, change the vote, end an own poll, and see live disclosed results (or hidden counts for undisclosed polls until ended). **Built** (M20-4): `PollDetails` / `PollOption` / `PollVisibility` in `HaloDomain`, `TimelineSession.votePoll` & `endPoll` via SDK `sendPollResponse` / `endPoll`, and interactive `PollCardView` with pending-vote indicator until server confirmation (AC-M5), single-choice and multi-select support, error feedback on failure/offline, and confirmation before ending own polls. Verified by `PollDetailsTests`, `PollInteractionTests`, and two-account `InteropTests.pollsTwoAccounts`.
- FR-12 Report a message (M20-7, D141): the message action sheet shows "Report…" (destructive, `exclamationmark.bubble`) on another person's sent message. The sheet offers Spam, Harassment or hate, Inappropriate content and Other (optional text); a message report may go without a reason. A switch "Also block <name>" (off by default) ignores the sender (`ProfilePort.ignore`, D120) only after the report was accepted. The footer and the confirmation read "Your report goes to the admin of <homeserver>. Halo doesn't see reports." plus, when `HALO_SUPPORT_ADDRESS` is set, "If the admin doesn't act, write to <address>." Failure keeps the sheet open with a `HaloErrorCopy` sentence. Identifiers `reportMessage`, `reportSubmit`. Verified by `ReportModelTests`, `ReportMessageTests`, `AdapterContractTests.report` (against infra/dev), UI test `testReportSheetNamesWhoReceivesTheReport`.
- FR-13 Link previews (M20-17, D148, D57). Off until Settings → Link previews is on; encrypted chats need the second switch too (both off by default; a room whose encryption isn't known counts as encrypted). The homeserver fetches the page (`LinkPreviewPort` → `Client.getUrlPreview`, authenticated `preview_url`), Halo shows a compact card under the bubble: the site name (else the host), the title (two lines), the description (two lines) and a 64 pt picture (the homeserver's `mxc://` copy). Which link: the first `http(s)` address in a confirmed plain text message (`LinkPreviewLinks.firstLink`); never a notice (bots write those), a bot card, an emote, a caption, a KLIPY GIF, a `matrix.to` link (Halo opens those itself, M18-9), an address with a password, or a message still sending. Tap opens the address through the app's own link handling (`openURL`). While loading, when the page has nothing to show and on any failure the row shows nothing (no spinner, no error). It appears without animation, so Reduce Motion needs nothing; VoiceOver reads "Link preview: title, site. description" as a link. In-memory cache per address (`LinkPreviewCoordinator`); the card appears when the preview arrives, so a row can grow once. Tests: `LinkPreviewTests`, `LinkPreviewCoordinatorTests`, `LinkPreviewTimelineTests`, `LinkPreviewContractTests`, UI `testLinkPreviewAppearsOnlyAfterOptIn`.
- FR-11 Multi-select for copy, forward and delete (M20-16, D151). "Select" in a message's action sheet starts it with that message ticked; tapping a message ticks or unticks it; the bar that replaces the composer shows Cancel, "N selected", Copy, Forward and Delete. Only confirmed messages, notices and emotes can be selected (not state events, day separators, deleted or unreadable placeholders, or messages still sending). At most 50 messages (a further one is refused with a sentence saying so). The selection is a set of event IDs, so it survives scrolling and new messages; every action reads the rows in timeline order. **Copy** puts the text on the pasteboard: one sender's messages joined by a line break, more than one sender with a "Name, time" line above each message and a blank line between; photos without a caption and files have no text and are skipped (Copy is off if nothing has text). **Forward** is on only if every selected message can be forwarded (a poll can't); the same `ForwardSheet` sends them in timeline order with `ForwardCoordinator.forward(_:to:only:)`, a failed message doesn't stop the rest, the sheet says how many failed and to which chats, and Forward again sends only what didn't arrive. **Delete** is on only if every selected message may be deleted: own messages need `canRedactOwn`, other people's `canRedactOther` from the room's power levels (`TimelineSession.redactionPermissions()`, read when selecting and again before the confirmation); a confirmation says how many; each is redacted in timeline order; failures are reported in one sentence ("Couldn't delete 1 of 3 messages. The others were deleted."), the failed ones stay selected. A refused redaction isn't reported by the SDK (it is sent from the room's queue and a 403 holds that queue up), so Halo never sends one: the power-level check is what protects the user. Verified by `TimelineSelectionTests`, `ForwardCoordinatorTests`, `MessageSelectionTests`, `HaloErrorCopyTests`, `HaloUITests.testSelectTwoMessagesAndCopy`, and live Synapse `AdapterContractTests.multiRedaction`.

## 4. Non-functional requirements
Local echo appears in < 100 ms; no message lost across app kill (V-SYNC-2).

## 5. User flows
Type → send → local echo → server echo replaces it. Long-press → reply / edit / delete / react / copy / view source.

## 6. State transitions
`Draft → Sending → Sent`; `Sending → Failed(retryable) → Sending`; `Failed(nonRetryable) → Deleted`.

## 7. Data models
`MessageDraft { text, mentions, replyTo? }`, `SendState`.

## 8. API boundaries
`TimelinePort` session methods; `RoomPort.members` for mentions.

## 9. Error scenarios
Rate limited (auto-retry after `retry_after`) · unknown/unverified devices in an E2EE room (`withdraw_verification_and_resend`, `ignore_device_trust_and_resend` exist — UI prompt *not built*, FR-9) · forbidden (power levels).

## 10. Edge cases
Editing while the original is still sending · deleting a failed local echo · a reaction toggled twice quickly · a very long message · pasted rich text.

## 11. Acceptance criteria
- AC-M1 Text/reply/edit/reaction/delete show as a local echo immediately and survive an app kill (sent on relaunch).
- AC-M2 Mentions produce `m.mentions` and pills that render in Element Web.
- AC-M3 Typing indicator appears within 2 s on the other side.
- AC-M4 A forwarded encrypted photo opens for the new recipients and isn't readable by the server.
- AC-M5 A vote shows as pending until the server has it; changing it leaves one vote per person.
- AC-M6 A send refused because an identity changed names the person, and sending works after the user accepts.

## 12. Test requirements
Unit: composer formatting (Markdown → HTML subset), mention extraction, typing throttle. Integration: S-MSG-1..5. UI: send + reply smoke.

## 13. Open questions
—
