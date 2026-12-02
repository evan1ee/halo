# ADR-0028: Interactive Message Protocol (IMP v1)

- **Status:** Accepted (founder, 2026-12-02): IMQ-1 `one.mbm.halo.interactive`, IMQ-4 a 5th attachment tab (D154), IMQ-5
  before 1.0 (D155). IMD-1…IMD-7 are D153 in DECISION_LOG.
- **Decision IDs:** D153 (IMD-1…IMD-7) ([../interactive-message/RISKS_AND_DECISIONS.md](../interactive-message/RISKS_AND_DECISIONS.md))
- **Depends on:** D152 / [ADR-0027](0027-patched-sdk-ffi-build.md) (custom event types in the Timeline, queued raw send)
- **Validation:** IMV-1…IMV-8; V-SDKPATCH-1, V-SDKPATCH-2

## Context
Halo wants shared, interactive objects in a chat — dice, effects, checklists, ledgers — that are end-to-end encrypted, need
no Halo server, render as native SwiftUI cards, stay readable in other Matrix clients, and replace bot cards (founder,
2026-12-01). Polls already exist as native Matrix polls (M20-4). The full design is in
[../interactive-message/PROTOCOL.md](../interactive-message/PROTOCOL.md) and
[../interactive-message/ARCHITECTURE.md](../interactive-message/ARCHITECTURE.md).

## Problem
Which Matrix events carry an interactive object and its changes, and how does every client derive the same state from them
without a server?

## Considered alternatives
1. **Spec root message + namespaced object; changes as a custom event type with `m.reference`; state as a pure reduction.**
2. Changes as `m.notice` messages with `m.reference` (works on the prebuilt SDK, but every change marks chats unread, becomes
   the room preview and shows in other clients).
3. Custom msgtypes for roots (invisible in Element X, which runs the same SDK).
4. Edits of the root (`m.replace`) for changes (only the sender may edit; last edit wins, losing concurrent changes).
5. Room state events per object (needs power levels for ordinary members; state is not per-message).
6. A Halo server or CRDT library (against "no new backend"; a dependency for little gain).

## Decision
Option 1, as specified in PROTOCOL.md:
- **Namespace (IMD-1):** content key `one.mbm.halo.interactive`, update event type `one.mbm.halo.interactive.update` (D63).
- **Roles (IMD-2):** root = `m.room.message`/`m.text` with an English fallback `body` and the namespaced object
  `{kind, v, data}`; update = the custom event type with `m.relates_to: {rel_type: m.reference, event_id: <root>}` and
  `{kind, v, op, op_id, data}`; notify-update (when a person must be told) = `m.text` with `m.mentions` and the same relation.
  Readers also accept an `m.notice` update form.
- **State (IMD-3, IMD-4):** identity = root event ID; collect → drop invalid/unauthorised → de-duplicate by `op_id` → order by
  `(origin_server_ts, event_id)` → fold. Per-kind last-writer-wins, tombstones, additive ledgers. Recomputed per timeline
  snapshot; no Halo storage before the cross-room index.
- **Presentation (IMD-5):** update items are hidden; the card shows the folded state and its latest change.
- **Placement (IMD-6):** `HaloDomain/Interactive`, `HaloApplication/Interactive`, cards in `FeatureTimeline`; no new module.
- **Polls (IMD-7):** stay native MSC3381.

## Rationale
Roots are ordinary text everywhere; updates are silent (no unread, preview or push in unencrypted rooms) because the
default unread and preview rules only count known types; `m.reference` keeps the root ID in clear in encrypted rooms so
relations work; a pure, ordered fold gives the same state on every device without coordination.

## Trade-offs
- Other clients see a root's text as first sent, not its live state.
- Depends on Halo's patched SDK build (ADR-0027); without it updates fall back to `m.notice` (alternative 2).
- Senders are trusted for their own data (a dice value can be forged by a modified client; no fairness claim).
- Clock skew between homeservers can reorder near-simultaneous ops (all clients still agree).

## Consequences
- New domain types (`InteractiveEnvelope`, `InteractiveCodec`, `InteractiveReducer`, kind modules) in `HaloDomain`; one new
  port method `TimelineSession.sendInteractive`; timelines open with the `includeCustom` filter.
- Feature spec `docs/features/INTERACTIVE_MESSAGES.md` from M23-3.
- Bot-card replacement needs its own superseding ADR (IMQ-3, M23-9).

## Verified facts and assumptions
- [VERIFIED 2026-12-01, V-SDKPATCH-1] A listed custom event type appears as an `other` item whose `latestJson()` holds the
  payload and relation; edits and reactions don't.
- [VERIFIED 2026-12-01, V-SDKPATCH-2] A queued custom event shows one local echo item, is encrypted in an encrypted room
  with the relation in clear, and is delivered once.
- [VERIFIED 2026-12-02, IMV-1] Remote roots expose the namespaced object through `latestJson()`, own and peer, clear and
  encrypted (decrypted), also after a restart (`InteropTests.interactiveRootsAfterRestart`, three runs in a row). An own
  root confirmed by the server has its event ID before its raw JSON, so the extractor doesn't cache an item without JSON.
- [VERIFIED 2026-12-02, IMV-2] An update's and a notify-update's `m.reference` reach the server intact (relations API),
  clear and encrypted; a notify-update's local echo and remote copy are one row (`InteropTests.interactiveRelations`).
- [VERIFIED 2026-12-02, IMV-8] A root another client sent inside a thread shows its object in the thread timeline; its
  update (main timeline, one relation per event) and later messages keep both timelines going (`interactiveInThread`).
- [ASSUMPTION IMV-5] An update event changes neither unread count in encrypted rooms. [VERIFIED 2026-12-02 for the SDK's counts and the preview (`interactiveListTickAndAssignment`); the server's count rises, as for any encrypted event, and Halo ignores it there.]
