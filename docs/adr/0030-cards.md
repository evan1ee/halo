# ADR-0030: Halo Cards — a card kind on the Interactive Message Protocol, a derived cross-room index in the search file

- **Status:** Accepted (founder brief, 2026-12-03) · **Date:** 2026-12-03
- **Decision IDs:** D176, D177 (release review: resync, original payload of edits)
- **Validation:** V-CARD-1 (two-account round trip, encrypted and clear, contract test), V-CARD-2 (Element shows each step as a sentence, 👤)

## Context
The founder asked for **Halo Cards**: one person gives another a card (a promise, privilege, gift, service or experience);
the recipient accepts it into a **Card Collection**, redeems it later, the issuer fulfils it and the recipient confirms. The
brief fixes: Matrix events are the only source of truth; no new database, backend or persistence infrastructure; build on the
Interactive Message System without a parallel event infrastructure; the original card is immutable and every step is a new
event related with `m.reference`; authorisation from the authenticated `sender`; a cross-room collection that is a derived
view, preferring SDK capabilities.

What exists **[VERIFIED in the code, 2026-12-03]**:
- IMP v1 (ADR-0028, [PROTOCOL](../interactive-message/PROTOCOL.md)): `m.text` roots with a `one.mbm.halo.interactive`
  object, silent `one.mbm.halo.interactive.update` events and **notify-updates** (`m.text` + `m.reference` + `m.mentions`);
  a shared reducer (`InteractiveReducer`: collect, drop redacted, order by `(origin_server_ts, event_id)`, de-duplicate by
  `op_id`) and per-kind pure modules; `TimelineSession.sendInteractive`; per-room state recomputed from each snapshot.
- The SDK's per-room live listeners (`subscribeToMessageLikeEvents`) hand Halo the decrypted **content JSON** of every
  `m.room.message`; event-focused history timelines give `EventTimelineItem`s whose raw JSON `InteractiveEventExtractor`
  reads (`latestJson`). The message search indexer (ADR-0024) already runs both lanes over every joined room, back to each
  room's start, and keeps a derived, rebuildable SQLite file per account (`search-index.sqlite`).
- The SDK has **no cross-room event query** and no index over custom content: its event cache is per room and queried by
  event ID; `loadOrFetchEventWithRelations` returns typed `TimelineEvent`s without raw JSON, so it can't read a card object.

## Problem
How do cards travel, change state, notify and get collected across rooms without a new persistence system, a parallel event
pipeline, or trusting what a client puts in content?

## Considered alternatives
1. **New event types `one.mbm.halo.card` / `one.mbm.halo.card.event`** (the brief's suggestion): a second protocol next to
   IMP (codec, reducer, adapter filter, SDK patch for a second custom type); a custom root type is invisible in other clients.
   Rejected: duplicates IMP (brief: "do not introduce a parallel event infrastructure").
2. **A card kind in IMP (`give.card`) whose every lifecycle step is a notify-update.** (chosen)
3. Card kind with **silent** updates: no notification reaches the other party, Element shows nothing, and Halo's search and
   collection lanes (which listen to `m.room.message`) wouldn't see steps. Rejected.
4. **Collection from the SDK alone** (scan each room's event cache on open): needs every room's timeline paged on each
   refresh. Rejected by the brief ("avoid scanning the entire timeline").
5. **Account data or room state as the collection:** a second, mutable copy of the lifecycle that clients must keep in step.
   Rejected (AGENTS §4.1).
6. **A separate Halo SQLite table and its own listeners:** duplicates the search lanes (a listener per room costs ~7 KB).
   Rejected.
7. **A derived `card_event` table inside the search index file, filled by the existing search lanes.** (chosen)

## Decision
- **Wire:** IMP kind **`give.card`**, `v` 1 ([../cards/PROTOCOL.md](../cards/PROTOCOL.md)). The root is an `m.text` with the
  card object and `m.mentions` of the recipient; it is never edited. Steps `accept`, `reject`, `cancel`, `redeem`, `fulfill`,
  `confirm`, `dispute` are **notify-updates** mentioning the other party. Content key and update shapes are IMP's; nothing
  new on the wire outside the `data` object.
- **State machine:** `CardModule` (HaloDomain), a pure fold over IMP's ordered operations: `issued → accepted → redeemed →
  fulfilled → completed`, with `rejected`, `cancelled`, and `dispute` (fulfilled → redeemed). `expired` is derived at read
  time from `expires_at`. Issuer = root `sender`; recipient = named in the root; every step checked against the step's
  `sender` and the current phase; non-parties' events are dropped before `op_id` de-duplication.
- **Collection index:** `search-index.sqlite` gains a `card_event` table (schema 3: the old file is deleted and refilled, as
  MIGRATIONS §1b already does for this file). The search adapter attaches the decoded IMP envelope of `give.card` events to
  the entries it already makes (live lane: content JSON; history lane: `latestJson`); the store writes them to `card_event`
  and deletes them with the message (redaction, leaving the room, sign-out, rebuild). The collection reads `card_event` by
  party and re-runs `CardModule` on every load. It is derived: losing it costs a refill; "Rebuild search index" rebuilds it.
- **In a room:** cards render from the open timeline's own events (IMP per-snapshot state), not from the index, so a chat
  always shows exactly what its events say.
- **Sending from the collection:** a new `InteractiveSendPort` queues an IMP message into any room through the SDK's send
  queue (same content as `TimelineSession.sendInteractive`), like `LifeShareSendPort`.
- **Notifications:** Matrix push rules (the mention) and the NSE's normal message path; no Halo-generated push. Expiry
  reminders are local notifications scheduled per device from the collection, at a time derived from the card's events (a day
  before expiry; an hour before when less than a day was left at acceptance), so loading again never fires one again.
- **Resync (D177):** the index is repaired from the server, not only from sync. The server keeps every card step as an
  `m.reference` relation of its root, in the clear even in encrypted rooms, and lists them
  (`GET /_matrix/client/v1/rooms/{room}/relations/{root}/m.reference`). After each collection load, `CardCoordinator.resync`
  sends the cards that can still change (not completed, declined or withdrawn; any card when the person opens it or pulls to
  refresh) with the step IDs the index holds to `CardIndexRepairPort`, implemented by the search indexer, the index's only
  writer: it reads each missing step through the history path (`history(from: step, pages: 0)`, decrypted like any history
  slice; without a key it waits in the key-retry queue) and removes indexed steps the server no longer relates once a recheck
  says they are gone. Once per card per 10 minutes, at most 25 cards a pass, never two passes at once; offline it changes
  nothing and the next load tries again. This covers a sync gap made only of steps, a write lost to a crash, a restart, a
  redaction missed offline and a second device that saw different parts of the room.
- **Edits:** an edited interactive event is read from its original payload only (`debugInfo().originalJson`); the edit's own
  content is never the object, so an `m.replace` can't change a card after the other party acted on it.

## Rationale
Every requirement maps onto something that already works: send queue, E2EE, sync, local echo, NSE and push rules (via
mentions), event cache, search's live and history lanes with their coverage, gap repair, undecryptable retry, locked-phone
holding file and sign-out deletion. The only new storage is a table of derived rows in a file that is already derived and
already deleted and refilled on schema changes. Other clients see a sentence for each step, so the audit trail is readable
anywhere.

## Trade-offs
- **Lifecycle steps are visible messages** (they count as unread for room members, like any message) — the price of
  notifications and of an audit trail other clients can read.
- **Client-side authorisation only.** The homeserver accepts any event from a member; Halo ignores invalid ones, but a
  modified client can *send* them (they show as ignored text). Concurrent steps are resolved by IMP order
  (`origin_server_ts`, `event_id`): two devices that each saw "accepted" and sent "redeem" produce one redemption (the second
  is ignored); an issuer's `cancel` racing a recipient's `accept` is decided by that order, which a wrong server clock can
  shift. Matrix gives no atomic compare-and-set for room events (PROTOCOL §8).
- **Redaction:** a redacted step no longer counts (its content is gone); a room moderator can redact either party's step.
  The redaction itself stays in the room's history.
- The collection fills as fast as the search lanes read: live cards at once; cards in old history once the history lane
  reaches them (MESSAGE_SEARCH FR-10). While the phone is locked the file is closed (D124): the collection opens after
  unlock.
- Cross-device duplicates of the expiry reminder (each device schedules its own).
- **Resync costs a request per card that can still change** (once per 10 minutes, 25 cards a pass) and reveals nothing new to
  the server (it already holds the relations). Finished cards are checked only when opened or on pull to refresh: a moderator's
  redaction of a finished card's step can stay unseen in the collection until then. The search lanes' own gap check still
  leaves `m.reference` events out (poll answers would look missing forever), so the resync, not the gap check, is what brings
  steps from a gap of only steps.

## Consequences
- New: `CardModule`, `CardCollection` (HaloDomain); `CardIndexPort`, `InteractiveSendPort` (ports); `CardCoordinator`
  (HaloApplication); `card_event` in `SearchIndexStore`; `MatrixInteractiveSendPort` (adapter); `HaloCardRendering` (shared
  views); `FeatureCards` (collection, designer, history); card rows in `FeatureTimeline`.
- `InteractiveTimelineState.Object` gains `.card`.
- The cross-room index is a first slice of M23-9's index, for cards only; IMQ-3 (bot-card replacement) is unaffected.

## Verified facts and assumptions
- [VERIFIED] SDK APIs named above, in `matrix_sdk_ffi.swift` of the pinned build `26.11.17-halo.2` (D152).
- [VERIFIED, V-CARD-1] Synapse lists every step of a card through the relations endpoint in encrypted and clear rooms, and a step
  read on its own through the history path comes back decrypted with its card object; two devices of one account see every
  step, race a redeem (one applies) and agree; an edit with a forged card object leaves the card unchanged.
- [ASSUMPTION, V-CARD-2] Element Web/X show notify-update sentences as normal text (IMV-3 already showed this for list assignment).
