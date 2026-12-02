# Interactive Messages — Risks and Decisions

> Status: proposal for review (2026-12-01; revised after D152 / [ADR-0027](../adr/0027-patched-sdk-ffi-build.md)). IDs here are local
> to this proposal: **IMD** = proposed decision, **IMQ** = question for the founder, **IMV** = validation item. On acceptance
> they become `D`, `Q-` and `V-` rows in [DECISION_LOG](../DECISION_LOG.md) and [OPEN_QUESTIONS](../OPEN_QUESTIONS.md), with
> an ADR for IMD-1…IMD-7. The SDK build items are already there: D152, Q-SDK-HOST, V-SDKPATCH-1…3.

## 1. Decisions

### Taken
| ID | Decision | Source |
|---|---|---|
| D152 | Build the SDK's FFI from source with a bindings-only Halo patch: timeline filter admitting listed custom types and msgtypes, queued raw send | Founder, 2026-12-01 ("I don't want to wait"); [ADR-0027](../adr/0027-patched-sdk-ffi-build.md) |
| (direction) | Interactive Messages replace bot cards | Founder, 2026-12-01; formal ADR at IM-7 (IMD-8, IMQ-3) |

### Proposed (each needs approval)

| ID | Decision | Why | Alternatives considered |
|---|---|---|---|
| IMD-1 | Namespace `one.mbm.halo.interactive` (content key) and `one.mbm.halo.interactive.update` (event type) | D63/D54: one project-owned root; AGENTS §4.5 | `com.halo.interactive` (requested; not a namespace Halo owns) |
| IMD-2 | Roots: `m.room.message`/`m.text` + Halo object (via `sendWithExtraContent`). Updates: custom event type with `m.reference` (via the patched queued raw send). Assignment: `m.text` notify-update with mentions | Roots must be visible in every client, including Element X (same SDK, drops custom msgtypes); updates should be silent (no unread, no preview, no push in unencrypted rooms) — [audit](SDK_CAPABILITY_AUDIT.md) §3.1 | Updates as `m.notice` (works on the prebuilt FFI but marks chats unread; kept as contingency, readers accept it); custom msgtype roots (invisible in Element X); reactions, edits, state events, `sendRaw` (audit §3.1) |
| IMD-3 | `m.reference` relation; object identity = root event ID; idempotency by `op_id`; order `(origin_server_ts, event_id)`; per-kind LWW / tombstone / additive rules | Deterministic on every client with no server | Client UUIDs as object IDs (redundant); CRDT library (dependency, over-engineered); vector clocks |
| IMD-4 | State recomputed per timeline snapshot; no Halo persistence until IM-7 | Single source of truth (AGENTS §4.1); `BotTaskTracker` precedent | GRDB cache of state (second truth); live-listener store (not rebuildable) |
| IMD-5 | Update items are hidden; the card shows the latest change | They are silent events now; showing them would add noise the transport avoids | Activity rows for every update (the earlier design, when updates had to be messages) |
| IMD-6 | No new Swift module in IM-1…IM-6: `HaloDomain/Interactive`, `HaloApplication/Interactive`, cards in `FeatureTimeline` | AGENTS §4.8 small surface; `PollCardView` precedent | `HaloInteractive` module now; cards in `HaloBotRendering` (being retired) |
| IMD-7 | Polls stay native MSC3381 | Cross-client voting already works (M20-4) | A Halo poll kind (breaks interop) |
| IMD-8 | Bot cards are replaced through a superseding ADR (bot sends IMP roots and updates); legacy parsers render old history read-only until a cutoff | Founder direction; one interaction model | Keep both systems; drop old history rendering at once |

## 2. Questions for the founder

| ID | Question | Options | Recommendation |
|---|---|---|---|
| IMQ-1 | Namespace | `one.mbm.halo.interactive` · `com.halo.interactive` | `one.mbm.halo.interactive` (IMD-1) — **Answered 2026-12-02 (D153):** `one.mbm.halo.interactive` |
| ~~IMQ-2~~ | ~~Accept that updates mark chats unread~~ | — | **Resolved by D152**: updates use a custom event type |
| IMQ-3 | Bot-card replacement: approve changing D18/D21/D22 and AGENTS §17 for the founder's bot; legacy cutoff | ADR at IM-7 · keep bots on legacy cards | ADR at IM-7, cutoff one release after the bot ships IMP |
| IMQ-4 | Composer entry point | 5th attachment tab (changes D100) · a "+" sheet · long-press on send | a 5th tab "More" opening the category sheet; Poll stays where it is — **Answered 2026-12-02 (D154):** a 5th attachment tab "More" |
| IMQ-5 | Roadmap slot | before 1.0 · after the M22 launch (D122 "smaller 1.0") | IM-0/IM-0b now (they also close GA-31); IM-1+ per founder; the patched SDK must pass V-SDKPATCH-3 before any release ships it — **Answered 2026-12-02 (D155):** M23-4 onwards before 1.0 |
| IMQ-6 | Spend in unencrypted rooms | allow with warning · block | allow with a one-time warning — **Answered 2026-12-02 (D156):** warn once per chat |
| IMQ-7 | Effects | live arrivals only, Reduce Motion respected · also trigger on emoji-only messages | live arrivals only — **Amended 2026-12-02 (D157):** also the first time the card is seen within 24 h (once per device), with sound and haptics from a sender-chosen seed |
| IMQ-8 | Offer the patch upstream | yes (extend #7512 to event types; new PR for queued raw send) · no | yes: every upstream merge removes part of the carry |
| IMQ-9 | Dice trust model | sender's client rolls · commit–reveal | sender rolls; no fairness claim |
| ~~Q-SDK-HOST~~ | ~~Where the patched XCFramework is hosted~~ | — | **Decided (founder, 2026-12-01):** private copy of `matrix-rust-components-swift` ([OPEN_QUESTIONS](../OPEN_QUESTIONS.md)) |

## 3. Validation items

SDK build: V-SDKPATCH-1 (filter shows custom types and nothing new otherwise), V-SDKPATCH-2 (queued raw send: echo, retry,
encryption, kill), V-SDKPATCH-3 (patched build = prebuilt for existing behaviour) — defined in [OPEN_QUESTIONS](../OPEN_QUESTIONS.md).

Interactive Messages (contract tests against `infra/dev` unless noted):

| ID | What must be shown | How | Blocks |
|---|---|---|---|
| IMV-1 | `latestJson()` of a remote root holds the `one.mbm.halo.interactive` object, unencrypted and encrypted, own and peer, after restart | Contract test with a client restart (**passed 2026-12-02**, three runs: `interactiveRootsAfterRestart`) | IM-1 |
| IMV-2 | An update event's `m.reference` arrives intact (cleartext wrapper in encrypted rooms; `/relations/$root/m.reference` lists it); a notify-update's injected relation too, with no duplicate row after its echo | Contract test + raw event via the Synapse admin API (**passed 2026-12-02**, three runs: `interactiveRelations`, clear and encrypted; the encrypted wrapper is checked by `queuedRawSend`) | IM-1 |
| IMV-3 | Element Web and Element X show roots and notify-updates as readable text and show nothing for update events | Interop checklist 👤 | IM-2 |
| IMV-4 | `latestJson()` + check + decode per item and per-snapshot reduction fit room-open p95 and memory with 100 interactive items | `perf.py` scenario, iPhone 16 and simulator (**simulator first pass 2026-12-02**: `scripts/perf.py --accounts scaleim`, interactive room median 0.21 s / p95 0.46 s / peak 84 MB against its plain control's 0.48 / 0.72 s measured just before it: no cost visible. **iPhone 16 2026-12-02** (`perf.py --device … --tests test6aPlainRoomOpen test6bInteractiveRoomOpen`, rooms from `infra/dev/interactive-rooms.py`): interactive median 0.299 s / p95 0.327 s / peak 79 MB, control 0.306 / 0.43 s: **no cost from the objects**; both over the 250 ms NFR-11 budget, but the phone heated from nominal to serious during the run and the control's first, cool opens were 0.21 s: rerun on a cool phone before the release candidate) | IM-1 exit |
| IMV-5 | Encrypted room: an update event changes neither `unreadMessages` nor `unreadNotifications`; the NSE suppresses it (passive placeholder without V-PUSH-3) | Contract test + device check 📱 (**[VERIFIED 2026-12-02, contract]** `interactiveListTickAndAssignment` (3/3): after a peer's tick the reader's SDK `unreadMessages`, `unreadNotifications` and the preview don't change; the server's own count does rise (it can't read encrypted events), which the chat list ignores in encrypted rooms (ReadState E3b/E3c, as for poll votes). Device check open) | IM-5 |
| IMV-6 | Live-timeline contiguity: a loaded root has all later updates loaded, also after a limited-sync gap and a restart | Contract test with 200 filler events and a forced gap (**[VERIFIED 2026-12-02, encrypted]** `interactiveListConvergesAfterAGap`, 3/3: after the gap the SDK reset the live timeline, so the root was unloaded rather than loaded with a hole; scrolling back brought it and every update, and both accounts reduced to the same list, the reader's offline tick included. Restart: IMV-1) | IM-5 |
| IMV-7 | A notify-update's `m.mentions.user_ids` highlights the assignee, unencrypted and encrypted | Contract test with the peer account (**[VERIFIED 2026-12-02, encrypted]** the assignee's SDK `unreadMentions` rises by one and the preview is marked as mentioning them; the server can't highlight an encrypted mention (E3b uses the SDK's count). Unencrypted (`interactiveListTickAndAssignmentClear`, 3/3): the server's count stays the same for a tick and its highlight rises by one for the assignment) | IM-5 |
| IMV-8 | Interactive events sent by another client inside a thread don't break thread timelines | Contract test (**passed 2026-12-02**, three runs: `interactiveInThread`) | IM-1 |

## 4. Risks

| ID | Risk | Likelihood / impact | Mitigation |
|---|---|---|---|
| R1 | Raw-JSON reads slow the timeline | M / H | Read only candidate items, `contains` pre-check, cache by event ID (IMV-4); fallback: read lazily per visible row |
| R2 | Patched build diverges from the prebuilt package (behaviour, size, crashes) | M / H | Same commit, features and profile; full regression (V-SDKPATCH-3) before any release uses it |
| R3 | Each SDK bump costs more (re-apply, rebuild, publish, re-pin) and the patch may conflict | H / M | Bindings-only, ~2 small additions with Rust tests; BUILD_AND_RELEASE §3 steps; upstream the patch (IMQ-8) |
| R4 | The dev Mac has ~17 GB free; a build needs ~30–40 GB and 30–60 min | certain / M | Free space before IM-0b; keep the build directory outside the repo; one target pair (device + Apple-silicon simulator) |
| R5 | Supply chain: the binary is now built on Halo's machine | M / M | Build from a clean checkout at the pinned commit; record patch SHA-256 and package checksum in `ios/SDKVERSION.md`; licence inventory check; hosting decision (Q-SDK-HOST) |
| R6 | Encrypted-room updates wake the NSE; without V-PUSH-3 suppressed events show passive placeholders | M / M | Already true for every non-displayed event; request the entitlement (HANDOFF R-14) before IM-5 ships |
| R7 | ~~Queued raw sends may produce no local echo item~~ They do: one `other` echo item without raw JSON (V-SDKPATCH-2, 2026-12-01); pending state still comes from the coordinator, which knows the op | L / L | Pending state from the coordinator + `subscribeToSendQueueStatus` (ARCHITECTURE §6.4) |
| R8 | Other clients see roots as first sent, not live state | certain / L | Stated in the product; owner snapshots later (ARCHITECTURE §9) |
| R9 | Focused timelines show stale state | M / L | "May be out of date" label, actions disabled |
| R10 | Clock skew reorders near-simultaneous ops | L / L | Total order keeps all clients identical |
| R11 | Malicious or buggy ops | M / L | Validation in the reducer; authority from `sender`; fuzz tests |
| R12 | Large lists/ledgers | L / M | Limits (PROTOCOL §7) |
| R13 | Bot-card replacement conflicts with accepted decisions and AGENTS §17 | certain / M | Superseding ADR before IM-7 (IMQ-3) |
| R14 | Effects harm accessibility or battery | L / M | Reduce Motion, once per device and only within 24 h, ≤ 5 s, one at a time; Low Power Mode thins particles; sound follows the Ring/Silent switch and can be turned off, as can haptics (D158); every show cancelled when the app leaves the foreground; 0 hitches per show on the iPhone 16 |
| R15 | Financial data in unencrypted rooms | M / M | Warning (IMQ-6); no payment data in the protocol |
| R16 | Scope creep into a mini-app platform | M / H | Closed set of kinds; no third-party kinds; no WebViews |

## 5. What would change the plan
- **V-SDKPATCH-1 or -2 fails** (custom types don't appear, or queued raw sends don't work): updates fall back to `m.notice`
  + `m.reference` via `sendWithExtraContent` on the prebuilt or patched FFI (readers already accept it, PROTOCOL §3); the
  unread/preview cost returns and updates become visible activity rows.
- **V-SDKPATCH-3 fails** (patched build regresses something): stay on the prebuilt package; same fallback as above.
- **IMV-1 fails** (no decrypted raw JSON on items): an FFI accessor for item content JSON joins the patch.
- **IMV-4 fails:** read raw JSON lazily per visible row instead of in the mapper.
- **Upstream ships equivalents:** drop the patch, return to the prebuilt package, supersede ADR-0027.
