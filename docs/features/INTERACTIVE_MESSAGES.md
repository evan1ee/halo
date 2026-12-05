# Feature: Interactive Messages

> Priority: C (D122) · Milestone: M23 · Owner modules: `HaloDomain/Interactive`, `HaloMatrixAdapter` (send, extract),
> `FeatureTimeline` (cards, hidden updates) · Decisions: D152 / ADR-0027 (patched SDK), ADR-0028 (protocol, D153), D154 (5th attachment tab), D155 (in 1.0) ·
> Design: [../interactive-message/](../interactive-message/PRODUCT_OVERVIEW.md)

## 1. Purpose
Shared objects inside a chat — dice, effects, checklists and todo lists, shared expenses — as native cards, end-to-end
encrypted, built only from room events, readable as text in every other Matrix client. They replace bot cards (M23-9).
Polls stay native Matrix polls (M20-4).

## 2. User stories
See [PRODUCT_OVERVIEW](../interactive-message/PRODUCT_OVERVIEW.md) §5.

## 3. Functional requirements
- FR-IM-1 A root is an `m.text` message with an English fallback `body`, `m.mentions` and the `one.mbm.halo.interactive`
  object; Halo sends it through the send queue (`TimelineSession.sendInteractive`, role `.root`).
- FR-IM-2 An update is a `one.mbm.halo.interactive.update` event with `m.reference` to its root, sent through the send queue
  (patched `Timeline.sendRawQueued`); it has no row of its own.
- FR-IM-3 A notify-update (assigning someone else) is an `m.text` message that mentions the person and references the root.
- FR-IM-4 Timelines open with the `includeCustom` filter listing the update type, so updates are loaded with the history.
- FR-IM-5 The adapter reads the object from each remote text/notice/update item's raw JSON once per event (cache); an item
  without raw JSON yet (an own message just confirmed by the server) is read again when its synced copy arrives.
- FR-IM-6 State per object is a pure reduction of loaded events (PROTOCOL §6), recomputed per snapshot
  (`InteractiveTimelineState`, built in `TimelineViewModel.buildRows` only when the snapshot holds an interactive event)
  and set on the root's row as `TimelineRow.interactive`.
- FR-IM-7 An unknown kind, a newer major version or invalid data shows the fallback text (newer version: "Update Halo").
- FR-IM-8 Updates never become the unread marker.
- FR-IM-9 Dice and effect roots draw a card instead of their text (`TimelineRow.showsInteractiveCard`); a root from a newer Halo
  shows its text with "Update Halo to see this message as it was meant." (`needsNewerHalo`).
- FR-IM-10 Effects are played by the Halo Effects Engine ([EFFECTS_ENGINE](../interactive-message/EFFECTS_ENGINE.md), D158):
  full-screen ones in `EffectsOverlay` one at a time with up to three waiting, inline ones (sparkles) over their own card;
  one `Canvas`, ≤ 5 s, not hit-testable; `EffectPlaybackCoordinator` decides what plays.

## 4. Non-functional requirements
- At most 2 hitches while an effect plays on the iPhone 16 (M23-5; `HaloPerformanceTests.test7EffectHitches`, a tap on an effect
  card replays it, 5 times).
- Room open and memory stay within the M19 budgets with 100 interactive items loaded (IMV-4; `scripts/perf.py --accounts scaleim`,
  measured against a plain control room with the same events).
- No content in logs (AGENTS §4.6).

## 5. User flows
- **Dice (M23-4):** attachment button → More → Play: count, sides, Roll. The panel closes; the roll shows as a card (faces, and the
  total for more than one die); a roll that just arrived tumbles once (not with Reduce Motion). VoiceOver: "Rolled 3 and 5, total 8,
  with 6-sided dice".
- **Effects (M23-4, D158, D159):** the attachment panel's **Express** tab offers every effect (63, seven categories, featured,
  favourites, recents, collections, search); a tile opens its preview. In the timeline, an effect renders as a text-free floating
  emoji emblem over a soft semantic radial glow (no bubble, text, play icon, or outer ring); it plays by itself, once per device,
  when it arrives live (under two minutes old) or the first time its emblem comes on screen within 24 hours, so a celebration sent
  while the reader was away plays when they open the chat (D157; calm static overlay for messages under Reduce Motion). A tap on
  the emblem plays it again, or stops it while it plays (D158). Every device plays the same show: the sender's `seed` in the root
  drives the particles, the synthesised sound (follows the Ring/Silent switch, never interrupts other audio) and sparse haptics,
  which all start together.
- **Effect preview (M23-5, D158, D159):** a tile in Express opens a sheet with a pinned looping silent preview (compacts while
  typing so you see the animation above the keyboard; star it to make it a favourite), its description, the other effects in its
  category to switch to, intensity (Subtle · Normal · Epic), an optional message (capped at 30 characters in the composer so
  element-formed letters stay sharp; wire decoding keeps 200 for compatibility), and Send. Text is typed in sheets, never in the
  panel, which sits where the keyboard goes. A message replaces the default sentence in the fallback ("🎉 Well done") and forms
  directly on screen out of the effect's native elements (Style A, `EffectTextFormation`) instead of appearing as a chat text
  bubble; effects without text play the original choreography untouched. Settings → Effects turns effect sounds and haptics off.
- **Send back (D159):** someone else's effect emblem offers an icon-only circular Liquid Glass **Send back** button beside it that
  sends the same effect as a new message.
- **Poll (M23-6):** More → Create → Poll opens the native poll form (`PollComposer`, M20-4); Poll is no longer duplicated in the attachment tab bar (D154 amended 2026-12-02).
- **Lists (M23-7):** More → Create → List: title, Checklist or To-do, items. The card shows a progress bar and the first six items
  as full-width tappable rows; a tick shows at once, looks pending until its update is in the timeline, and offers Retry/Discard if it fails.
  Open list (sheet hosted at `TimelineView` via `TimelineInteractiveModel.activeSheet` so row updates never dismiss it):
  add (text field), remove (swipe), assign (to-do: take it, unassign, assign to a member, which notifies them), close/reopen.
  Items assigned to the reader show a highlighted "You" (IMV-7).
- **Shared expenses (M23-8):** More → Create → Expenses: a name and a currency (the reader's own first). In a chat that isn't
  encrypted the form says so and the first ledger there asks once (D156). The card shows the currency badge, "You're owed / You owe /
  Settled up" and total in a summary card, and the first payments to settle up. Open ledger (sheet hosted at `TimelineView`):
  settle-up with Record (a payment made outside Halo), every entry (swipe to void: whoever added it or the ledger's creator),
  Add expense (amount, what for, who paid, split equally with per-person preview or by amounts). Halo never moves money.

## 6. State transitions
Own root: sending (fallback text, "Sending…") → sent (card). Own op: pending (spinner) → applied when its update item
arrives, or failed with Retry/Discard (ARCHITECTURE §6.4).

## 7. Data models
`InteractiveEnvelope`, `InteractiveEvent`, `OutgoingInteractive`, `InteractiveCodec`, `InteractiveReducer`, `DiceModule`,
`EffectModule`, `ListModule`, `InteractiveTimelineState` (HaloDomain/Interactive); `TimelineEvent.interactive`.

## 8. API boundaries
`TimelineSession.sendInteractive(_:)` (default `.unsupported("INTERACTIVE")`); only `HaloMatrixAdapter` knows the SDK calls
(`sendWithExtraContent`, `sendRawQueued`, `latestJson`, `debugInfo().originalJson` for roots edited elsewhere).

## 9. Error scenarios
Send failures reuse the existing send states (`retrySend`, `abortSend`). Encoding failures are `.invalidInput`.

## 10. Edge cases
Root edited by another client (original payload kept); redacted root (object gone); redacted update (not applied);
duplicate `op_id` (applied once); ops on a closed list (ignored); focused timelines (may be out of date, M23-7).

## 11. Acceptance criteria
- AC-IM-1 Any permutation of the same events gives the same state (property test).
- AC-IM-2 Random bytes and random objects never crash decoding or reduction (fuzz test).
- AC-IM-3 A sent root, update and notify-update have the shapes of PROTOCOL §3 on the server (contract test).
- AC-IM-4 An update item has no row and doesn't break message grouping.

## 12. Test requirements
Unit: `InteractiveMessageTests` (HaloDomainTests, Linux). View model: `TimelineViewModelTests.interactiveUpdatesAreHidden`,
`interactiveRootsCarryTheirState`, `InteractiveTimelineTests` (effects play once per device; playback queue, inline effects,
tap to stop, cancel; catalog = engine registry; cards replace text; sending with intensity and its errors). Engine:
`EffectScriptTests` (HaloDesignSystemTests: golden D157 shows, determinism, scaling, budgets per intensity, sound, haptics). Visual: `component-interactive-cards` (six modes). UI: `testExpressTabSendsEffectsAndMoreTabRollsDice` (fixture room, needs
`TEST_RUNNER_HALO_UI_TEST_*` for the simulator's account).
Contract (`infra/test/run.sh interop`): `sendInteractiveContract`, `customEventTypeInTimeline`, `queuedRawSend`,
`queuedRawSendSurvivesKill`, `interactiveRootsAfterRestart` (IMV-1), `interactiveRelations` (IMV-2), `interactiveInThread` (IMV-8).

## 13. Open questions
IMQ-1…IMQ-9 in [RISKS_AND_DECISIONS](../interactive-message/RISKS_AND_DECISIONS.md); IMV-1…IMV-8.
