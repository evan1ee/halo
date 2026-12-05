# Feature: Halo Cards

> Status: built on `feat/cards` (M25, D176) · Decision: [ADR-0030](../adr/0030-cards.md) · Wire: [cards/PROTOCOL](../cards/PROTOCOL.md) ·
> Base: [INTERACTIVE_MESSAGES](INTERACTIVE_MESSAGES.md)

## 1. Purpose
A **Card** is a digital promise, privilege, gift, service or experience one person gives another ("Breakfast in bed",
"One day off chores"). The recipient accepts it into their **Card Collection**, redeems it when they want, the issuer fulfils
it, and the recipient confirms. Matrix events are the only record; the collection is a derived view.

## 2. User stories
- As Alice I design a card and send it to Bob in our chat, so he holds my promise.
- As Bob I accept (or decline) it, find it later in my collection with the others I received, and redeem it when I want.
- As Alice I'm told when Bob redeems, and I mark it fulfilled once I've kept my promise.
- As Bob I confirm it was kept (or say "not yet"); used cards move to Used, and the whole history stays readable.

## 3. Functional requirements
- **FR-C1 Create:** Chat → attachment panel → More → **Card** opens the designer: a pinned live preview stage over an
  artwork-tinted studio backdrop (scrolls inline at accessibility text sizes), a miniature-card template gallery, grouped
  promise fields with character counters (title ≤ 80, description ≤ 500), Look controls (category picker with semantic
  `FeatureIconBadge`, named artwork swatches, emoji picker with quick remove), and a Details card for recipient (direct-chat
  avatar row or group member picker) and optional expiry (with `1 week` / `1 month` / `3 months` presets and date picker).
  Send queues the root. Unencrypted chats show an amber notice banner.
- **FR-C2 Collection:** chat list More → **Cards**. Received / Sent switch; tabs **All · Available · Pending · Used · Expired**
  (`CardCollectionTab`); a badge counts cards waiting for the person (accept/decline, confirm, fulfil). Cards from every room,
  newest activity first, loaded a page at a time. A card opens its detail: the big card, its actions (sent into the card's room
  without opening it), the history, and "Open in chat".
- **FR-C3 Rules:** only the recipient accepts, declines, redeems, confirms or disputes; only the issuer withdraws (before
  acceptance) and fulfils. Expired cards can't be accepted or redeemed; completed, declined and withdrawn cards take no more
  steps. A card to oneself is invalid. The UI offers only what `CardModule.State.allowedOperations` allows; every reader
  checks each received step again (PROTOCOL §5).
- **FR-C4 In the chat:** the root renders as a card with actions for the signed-in person only:

  | Status | Recipient sees | Issuer sees | Others see |
  |---|---|---|---|
  | issued | Accept · Decline | Withdraw | status |
  | accepted | Redeem · View in Collection | "Accepted" | status |
  | redeemed | "Waiting for <issuer>" | Mark fulfilled | status |
  | fulfilled | Confirm · Not yet | "Waiting for <recipient>" | status |
  | completed | "Used" · History | "Used" · History | status |
  | rejected / cancelled / expired | status | status | status |

  Each step is a message in the chat (a compact card-step row in Halo, a sentence elsewhere). A step the rules didn't apply
  (wrong sender, wrong phase, a duplicate, after expiry) is struck through and marked "Not applied", so a forged step never
  reads like a real one in Halo. Redeem, Mark fulfilled and Not yet take an optional note; Decline and Withdraw ask first.
- **FR-C5 History:** the applied steps in protocol order (who, what, when, note), plus a count of ignored events.
- **FR-C6 Index:** rows of `card_event` in the account's search index file (ADR-0030), written by the search lanes from
  decrypted events, deleted with the message (redaction, leaving the room, sign-out, rebuild); reduced with `CardModule` on
  each load. The collection refreshes when the indexer writes and after own steps. **Resync (D177):** after each load the
  cards that can still change are compared with the server's list of each root's steps (relations), at most once per card per
  10 minutes and 25 cards a pass; opening a card and pull to refresh compare at once. Missing steps are read and indexed,
  steps the server no longer has (redacted) are removed, so the collection ends where the chat is after a sync gap, a restart,
  being offline or using a second device.
- **FR-C7 Notifications:** the root and every step mention the other party, so Matrix push rules notify them on every device
  (the NSE shows the body); reading on one device clears the others through the normal read state. Expiry: one local
  reminder per available received card, keyed by the root event ID, a day before its expiry, or an hour before when less than
  a day was left at acceptance (none below an hour). The time comes from the card's events, so loading the collection again
  replaces the reminder with the same one and never fires it again; one already delivered isn't added again. Each of the
  person's devices schedules its own (Matrix has no shared local-notification state).

## 4. Non-functional requirements
- No new database, backend or SDK change (ADR-0030); the index is derived and rebuildable.
- Collection loads in pages of 100 roots; reduction is linear in a card's steps. Measured: 1,000 cards with four steps each
  read and reduced in 0.12 s (debug build, simulator, `CardResyncTests.loadTime`).
- Encrypted rooms stay encrypted (the SDK send queue); no card content in logs (AGENTS §4.6).
- Accessibility: every card has one VoiceOver label (title, status, from/to, expiry) and named actions; Reduce Motion drops
  shimmer and stamps' animation.

## 5. User flows
Create → send → (recipient) accept → redeem (+ note) → (issuer) fulfil → (recipient) confirm → Used. Branches: decline,
withdraw, not yet (back to waiting for the issuer), expiry.

## 6. State transitions
[PROTOCOL §4](../cards/PROTOCOL.md): `issued → accepted → redeemed → fulfilled → completed`; `issued → rejected | cancelled`;
`fulfilled → redeemed` (dispute); `expired` derived for issued/accepted cards after `expires_at`.

## 7. Data models
`CardModule.Root`, `.State`, `.Phase`, `.Status`, `.HistoryEntry` (HaloDomain); `CollectedCard`, `IndexedCardEvents`,
`CardCollectionTab`; `card_event` table ([DATA_MODELS](../data/DATA_MODELS.md) §3b).

## 8. API boundaries
Ports `InteractiveSendPort` (`MatrixInteractiveSendPort`), `CardIndexPort` (`SearchIndexStore`), `CardReminderPort`
(`UserNotificationCardReminders`); `CardCoordinator` (HaloApplication); views in `HaloCardRendering`, screens in
`FeatureCards`, chat rows in `FeatureTimeline`.

UI as built: `HaloCardRendering` holds `CardArtwork` (ten drawn artworks, unknown IDs fall back to the category's default),
`CardTemplate` (twelve presets whose English title and description are what is sent; the gallery shows them localised),
`HaloCardFace` (status treatments), `HaloCardStepChip`, `CardActionPlan` + `CardActionsView` (the buttons of §3 FR-C4, built only from
`allowedOperations`; Redeem, Mark fulfilled and Not yet ask for a note, Decline and Withdraw confirm) and `CardHistoryView`.
`FeatureTimeline` draws the root as the face with the signed-in person's buttons (`TimelineCardModel` sends through
`CardCoordinator.perform` and shows sending/failed with Retry until the step arrives in the timeline), draws each step as a chip
(tap: history sheet) and offers the designer from More → Give → Card. `FeatureCards` has the designer, the collection (wallet stack,
zoom to detail, refreshes on `MessageSearchEngine.indexWrites()` and after own steps, reschedules expiry reminders per load) and the
detail. The app wires them in `CardsAssembly.swift`; the chat list's Cards row (ROOM_LIST FR-9) pushes `ChatsRoute.cards`; "View in Collection" pushes it
from a chat; "Open in chat" opens the room focused on the root. Not built: a badge count on the Cards row.

## 9. Error scenarios
- Send fails (offline, forbidden): the step shows its error with Retry; the queue retries network errors by itself.
- Index unavailable (phone locked, file damaged): the collection says so and loads after unlock / refill.
- A step this device thought allowed is ignored by readers (a race): the card shows the state the events give.
- Offline: the collection shows what the index holds; the resync fails quietly and runs at the next load or pull to refresh.

## 10. Edge cases
Duplicate taps or retries (same `op_id` or wrong phase → applied once); out-of-order and delayed events (protocol order);
steps before their root is loaded (nothing shown until it is); redacted root or step; a party leaving the room; homeserver
clock skew (PROTOCOL §8); a card from a newer Halo (fallback text with "update Halo"); an edited card or step (the original
payload counts); a sync gap made only of steps (resync).

## 11. Acceptance criteria
- AC-CARD-1 Alice sends Bob a card; Bob accepts; it is in Bob's collection under Available.
- AC-CARD-2 Bob redeems; Alice is notified; only Alice can mark it fulfilled; Bob is notified and confirms or disputes.
- AC-CARD-3 After confirmation the card is under Used for Bob and the history shows every step.
- AC-CARD-4 The same events in any order, duplicated, or with invalid senders give the same state.
- AC-CARD-5 Works in encrypted and unencrypted rooms (V-CARD-1).
- AC-CARD-6 Existing interactive kinds render and behave as before.

## 12. Test requirements
`CardModuleTests` (every op × sender × phase, permutations, duplicates, races, expiry, redaction), `CardCoordinatorTests`,
`SearchIndexCardTests`, `CardResyncTests` (gap of only steps, restart, duplicates, missed redaction, offline and keys, two
devices, load time), `CardFaceRenderTests` (every status, light and dark, default and AX5 text), `CardTimelineTests` (not
applied steps), `UserNotificationCardRemindersTests`, FeatureCards view-model tests, UI test
`testCardDesignerSendsCardAndCollectionShowsIt`, interop `cardLifecycleEncrypted`/`cardLifecycleClear` (V-CARD-1).

## 13. Open questions
V-CARD-2 (Element shows each step, 👤). Limits: one-time cards and drawn artwork only in v1; client-side authorisation
(PROTOCOL §8, which lists what Matrix guarantees and what only Halo enforces); other clients show forged or edited steps as
ordinary sentences.
