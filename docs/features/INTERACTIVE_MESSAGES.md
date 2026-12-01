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

## 4. Non-functional requirements
- Room open and memory stay within the M19 budgets with 100 interactive items loaded (IMV-4; `scripts/perf.py --accounts scaleim`,
  measured against a plain control room with the same events).
- No content in logs (AGENTS §4.6).

## 5. User flows
Built per kind in M23-4…M23-8.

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
`interactiveRootsCarryTheirState`.
Contract (`infra/test/run.sh interop`): `sendInteractiveContract`, `customEventTypeInTimeline`, `queuedRawSend`,
`queuedRawSendSurvivesKill`, `interactiveRootsAfterRestart` (IMV-1), `interactiveRelations` (IMV-2), `interactiveInThread` (IMV-8).

## 13. Open questions
IMQ-1…IMQ-9 in [RISKS_AND_DECISIONS](../interactive-message/RISKS_AND_DECISIONS.md); IMV-1…IMV-8.
