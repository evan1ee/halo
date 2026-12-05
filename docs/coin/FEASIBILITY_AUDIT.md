# Halo Coin Protocol (HCP) v1.0 — Feasibility & Architecture Audit

> Status: **closed** (2026-12-04): the founder answered §K; the decisions are D185–D187 and [ADR-0032](../adr/0032-halo-coin.md), the
> normative spec is [PROTOCOL.md](PROTOCOL.md). Where this audit's recommendations differ from §K's answers (notably K1: separate
> event types, not an IMP kind), §K and the PROTOCOL win; the audit is kept as the evidence record.
>
> Original status: research for review (2026-12-04) · Read-only: no source, schema, migration, dependency or project change ·
> Branch read: `feat/multi-account` at `bb441d3` · SDK read: Halo build `26.11.17-halo.2` (SDK `b93751e`, patch
> `ios/SDKPatches/0001-ffi-include-custom-filter-and-queued-raw-send.patch`), generated bindings in
> `ios/Packages/HaloApple/.build/checkouts/matrix-rust-components-swift/Sources/MatrixRustSDK/` · Prior decision: D181 on the multi-account branch
> ("Halo Coin … future features, nothing to scope now").

Labels follow AGENTS §15: **[VERIFIED]** = read in Halo source, the pinned bindings or an earlier recorded test (path given);
**[ASSUMPTION spec]** = Matrix specification behaviour, not exercised by a Halo test; **[ASSUMPTION]** = not verified, needs the
V-item named; **[OPEN]** = a decision for the founder.

---

## A. Executive summary

**HCP is feasible on Halo's existing infrastructure, but not as written.** Halo already contains almost everything HCP asks
for, under another name: the **Interactive Message Protocol** (IMP, ADR-0028) is an event-sourced, Matrix-native object
protocol with roots, silent custom-type updates, `m.reference` relations, `op_id` idempotency, a deterministic order and pure
reducers in `HaloDomain`; it already has a money-shaped kind (`manage.ledger`, integer minor units); and **Halo Cards**
(ADR-0030) already added sender-based authorisation, a derived cross-room index in `search-index.sqlite` and a resync from the
server's relations. HCP's proposal of four new top-level event types repeats the parallel-protocol choice that ADR-0030
explicitly rejected.

Five of HCP's assumptions are wrong or unsupported by the evidence:

1. **"Room Admin with one active coordinator" cannot be enforced.** Matrix has no lock, no compare-and-set and no client-visible
   DAG. Several admins, or one admin's two devices, can always settle at the same time. A fork can only be **detected**
   (hash-chain predecessor collision) and then **frozen**; it cannot be prevented without a central service, which the brief
   forbids.
2. **Historical power levels cannot be validated** with the current SDK surface: Halo reads only the room's *current* cached
   power levels (`Room.getPowerLevels()`), and the bindings have no "state at event" API. In encrypted rooms the server cannot
   enforce per-event-type power levels either, because it sees only `m.room.encrypted`.
3. **Ordering by Matrix is not deterministic enough for a ledger.** The only client-visible order Halo uses is
   `(origin_server_ts, event_id)`, and timestamps are set by each sender's homeserver. Settlement order must come from an
   explicit sequence and predecessor hash written by the coordinator, not from Matrix.
4. **The rebuild pipeline does not see custom event types today.** The search lanes listen only to `m.room.message`,
   `m.room.encrypted` and `m.room.redaction`, and the history lane uses the default timeline filter that drops custom types.
   Coin events would be invisible to the "existing Index Rebuild" until those lanes are extended.
5. **Per-account sequential nonces and Merkle checkpoints add cost without adding protection** under a single-coordinator trust
   model; nonces also force cross-device coordination on the *payer*, the exact problem the design is trying to avoid.

Also material: RFC 8785 numbers are IEEE doubles, so `Int64` amounts above 2^53 − 1 can't be hashed canonically; `HaloDomain`
must build on Linux and has no SHA-256 (CryptoKit is Apple-only and swift-crypto would be a new dependency); state events are
never encrypted, so a state-event config would leak in E2EE rooms; and a coordinator that is a phone running iOS has poor
liveness.

**Recommendation: simplify the protocol before implementation** (§J): HCP as an IMP kind, one coordinator identity per epoch
(user + device), a coordinator-written hash chain with explicit sequence numbers, fork ⇒ freeze, intent identity by event ID
(no nonces), no Merkle trees in v1, and Coin projections as derived tables refilled by the existing lanes once those lanes
admit the new types. Nine decisions are needed before Phase 1 (§K).

---

## B. Existing architecture map

```mermaid
flowchart LR
  subgraph Domain["HaloDomain (pure Swift, Linux-buildable, imports HaloFoundation only)"]
    IC[InteractiveCodec\nenvelope decode/encode]
    IR[InteractiveReducer\nfilter · dedupe op_id · order ts,event_id]
    LM[LedgerModule\nmanage.ledger, Int64 minor units]
    CM[CardModule\nsender-based authz, phases]
    CC[CardCollection\ncross-room view]
    IIP[InteractiveIndexPolicy\nindexedKinds = card]
  end
  subgraph App["HaloApplication (actors)"]
    IMC[InteractiveMessageCoordinator]
    CCo[CardCoordinator\nresync every 10 min]
    SI[SearchIndexer actor\nlive lane · history lane · rebuild · repair]
  end
  subgraph Adapter["HaloMatrixAdapter (only MatrixRustSDK importer)"]
    MTP[MatrixTimelinePort\nincludeCustom filter]
    ISend[InteractiveSend\nsendWithExtraContent · sendRawQueued]
    IEE[InteractiveEventExtractor\nlatestJson / originalJson]
    MIS[MatrixMessageIndexSource\nsubscribeToMessageLikeEvents · /relations · /event]
    SHC[SearchHistoryClients\nsecond client, no sync]
    MRP[MatrixRoomPort\ngetPowerLevels current]
    MSP[MatrixSessionPort actor\nclassic sync loop]
  end
  subgraph Persist["HaloPersistence (GRDB 7.12.0)"]
    HDB[(halo.sqlite\nmigrations v1–v10, App Group,\nshared with NSE)]
    SIS[(search-index.sqlite\nschema 3, derived, app only,\ncard_event table)]
  end
  SDK[[matrix-rust-sdk FFI\n26.11.17-halo.2 + bindings patch]]
  IMC --> IR --> LM & CM
  CCo --> CC
  CCo --> SI
  SI --> MIS --> SDK
  MIS --> SHC --> SDK
  SI --> SIS
  MTP --> IEE --> IC
  ISend --> SDK
  MTP --> SDK
  MRP --> SDK
  MSP --> SDK
  IMC --> HDB
```

Relationships that matter for Coin:
- **Write path:** `InteractiveSend.send` (`HaloMatrixAdapter/Timeline/MatrixInteractiveSendPort.swift:27`) chooses
  `sendWithExtraContent` for roots/notify-updates and the patched `Timeline.sendRawQueued` for custom-type updates (line 45).
- **Read path (open chat):** `MatrixTimelinePort` opens timelines with `TimelineFilter.includeCustom(eventTypes:
  [InteractiveCodec.updateEventType], …)` (`MatrixTimelinePort.swift:37`); `InteractiveEventExtractor` reads decrypted raw JSON
  (`latestJson()`, or `debugInfo().originalJson` for edited events, lines 43–76); `InteractiveReducer` + the kind module fold.
- **Read path (cross-room, rebuild):** `SearchIndexer` (`HaloApplication/Search/SearchIndexer.swift:8`) is the single writer of
  `search-index.sqlite`; `MatrixMessageIndexSource` feeds it; `CardCoordinator.resync` → `SearchIndexer.repair`
  (`SearchIndexer.swift:383`) → `MatrixMessageIndexSource.references` (`/v1/rooms/…/relations/…/m.reference`, line 266).

---

## C. Capability matrix

| # | HCP feature | Class | Why (evidence in §D) |
|---|---|---|---|
| 1 | Hybrid Ledger | **ADAPTABLE** | Room ledger = an IMP object (root event ID = identity); personal ledger = a cross-room projection like `CardCollection`. D1, D4, D11 |
| 2 | Room-scoped independent currencies | **ADAPTABLE** | Any number of IMP roots per room, each isolated by root event ID; immutability of IDs comes free (event IDs). D1 |
| 3 | Personal Ledger aggregation | **ADAPTABLE** | `card_event` + `CardCollection` already aggregate one person's objects across rooms per account. D11 |
| 4 | Matrix-event transaction storage | **ADAPTABLE** | Custom types send (queued) and show in timelines via the patch, but the index lanes don't see them. D2, D3, D10 |
| 5 | Admin-authorised settlement | **NEW IMPLEMENTATION**, historical part **BLOCKED** | Only current power levels are readable; no state-at-event API; E2EE hides type from server auth. D6 |
| 6 | Intent and Settlement events | **NEW IMPLEMENTATION** (on IMP) | Shapes exist (update / notify-update); kinds and rules are new. D1 |
| 7 | Nonce-based double-spend protection | **NEW IMPLEMENTATION — redesign advised** | Redundant with a serialised chain; creates payer-side multi-device coordination. §F.4 |
| 8 | Hash chain | **NEW IMPLEMENTATION** | No SHA-256 or canonical JSON in `HaloDomain`; dependency/porting decision needed. D9 |
| 9 | Merkle checkpoints | **NEW IMPLEMENTATION — defer** | No added protection under one-authority trust. §F.10 |
| 10 | SQLite balance projections | **ADAPTABLE** | Derived tables beside `card_event`; which file is a decision. D8 |
| 11 | Index Rebuild integration | **ADAPTABLE** | Lanes and mapper admit only `m.room.message` interactive content; repair path caps at 500 relations. D10 |
| 12 | E2EE room support | **READY** (transport, decryption) · **UNVERIFIED** (history for new members) | IMV-1, V-SEARCH-3 recorded; shared-history keys for late joiners not tested. D5 |
| 13 | Cross-homeserver transactions | **UNVERIFIED** | Nothing Halo-specific blocks it, but `infra/dev` runs one Synapse; never tested. D7 |
| 14 | Multi-device settlement coordination | **BLOCKED** (exclusive) · **ADAPTABLE** (detect + freeze) | No lock or CAS in Matrix or Halo. §F.1 |
| 15 | Interactive Message integration | **READY** | HCP *is* best built as IMP kinds. D1 |

Rebuild statuses Complete / Rebuilding / Incomplete / Degraded / Frozen: **NEW IMPLEMENTATION**: `SearchIndexStatus.Phase` has
only `stopped / indexing / paused / done / unavailable` (`HaloDomain/Search/SearchIndexPolicy.swift:101`), and is index-wide,
not per ledger.

---

## D. Source code references (verified facts)

### D1. Interactive Message Protocol — the reusable core
- **[VERIFIED]** Envelope `one.mbm.halo.interactive` with `kind`, `v`, `op`, `op_id`, `data`; roles root / update /
  notify-update — `HaloDomain/Interactive/InteractiveEnvelope.swift`, `InteractiveCodec.swift` (`contentKey`, `updateEventType =
  "one.mbm.halo.interactive.update"`, `maximumContentBytes = 16 KB`). Kind names must be `<category>.<type>` (`isValidKind`).
- **[VERIFIED]** Shared reduction: same root, same kind, same major `v`, not redacted, sorted by `(timestamp, event_id
  bytewise)`, first `op_id` wins — `InteractiveReducer.operations(for:in:)` and `precedes` (`InteractiveReducer.swift`).
- **[VERIFIED]** Edits are never read as objects: `decode` returns nil for `m.replace` (`InteractiveCodec.swift:38`); edited items
  are read from `originalJson` (`InteractiveEventExtractor.swift:69`) — D177.
- **[VERIFIED]** Money precedent: `LedgerModule` (`manage.ledger`), `Int64` minor units, `maximumAmountMinor = 10^12`, additive
  entries with tombstone voids, ≤ 500 entries (`LedgerModule.swift:6–15`; PROTOCOL §5, §7).
- **[VERIFIED]** Authority precedent: `CardModule.reduce` takes authority only from `sender`, filters non-parties **before**
  `op_id` de-duplication so a third member can't suppress an op by copying its `op_id` (`CardModule.swift:193`; cards PROTOCOL §5).
- **[VERIFIED]** ADR-0030 chose "an IMP kind, not the brief's suggested new event types: no parallel protocol" (HANDOFF §2).

### D2. Custom event sending and timeline visibility
- **[VERIFIED]** Patched `Timeline.sendRawQueued(eventType:contentJson:) -> SendHandle` (bindings `matrix_sdk_ffi.swift:20591`):
  local echo, retry, offline survival, encryption — V-SDKPATCH-2 recorded in RISKS_AND_DECISIONS R7.
- **[VERIFIED]** `TimelineFilter.includeCustom(eventTypes:msgtypes:allCustomMsgtypes:)` (`matrix_sdk_ffi.swift:47654`): admits
  only listed custom types; Halo lists only the interactive update type (`MatrixTimelinePort.swift:37`). A new Coin type is
  hidden until added there.
- **[VERIFIED]** Prebuilt `Room.sendRaw` bypasses the queue (no echo, fails offline); Halo uses it only for stickers
  (`MatrixTimelinePort.swift:406–410`).
- **[VERIFIED]** Custom types don't count as unread, don't become previews, get no default push in unencrypted rooms; encrypted
  rooms wake the NSE which suppresses them (SDK_CAPABILITY_AUDIT rows 22–24; IMV-5). Element and other clients show nothing.

### D3. Live listeners
- **[VERIFIED]** `Room.subscribeToMessageLikeEvents(eventType:listener:)` delivers decrypted content and `encryptionInfo`
  (`matrix_sdk_ffi.swift:11419`, `RoomMessageLikeEvent` fields at ~28080); custom types are built with
  `messageLikeEventTypeFromString` (`ruma_events.swift:3338`). Live only: no pagination (audit row 10).
- **[VERIFIED]** Halo subscribes only `.roomMessage`, `.roomEncrypted`, `.roomRedaction` (+ polls for 200 rooms)
  (`MatrixMessageIndexSource.swift:101–104`).

### D4. Historical retrieval and recovery
- **[VERIFIED]** History lane: event-focused timelines in a separate SDK client, `filter: .all` (`MatrixMessageIndexSource.swift:319`),
  waits for backup keys (`waitForKeys`). `.all` uses the SDK's default filter, which drops custom event types (audit row 8).
- **[VERIFIED]** `SearchMapper` attaches an interactive envelope only for `.message` content (`SearchMapper.swift:59`);
  `InteractiveIndexPolicy.indexedKinds = [.card]`.
- **[VERIFIED]** Relations repair: `/v1/rooms/{room}/relations/{event}/m.reference`, 100 per page, `referencePages = 5`
  (`MatrixMessageIndexSource.swift:266–286`): at most 500 related events; each missing one is read through an event-focused
  timeline (`SearchIndexer.repair`, `SearchIndexer.swift:403`). Cheap for a card (≤ 10 steps), expensive for a ledger with
  thousands of settlements.
- **[VERIFIED]** Deletions are rechecked against the server's `/event` (`recheck`, line 336), because a redaction inside a sync gap
  never reaches the SDK cache (ADR-0024).
- **[VERIFIED]** `loadOrFetchEventWithRelations` returns typed content without raw JSON and without a custom case (audit row 14).

### D5. E2EE
- **[VERIFIED 2026-12-02, IMV-1]** Decrypted raw JSON of interactive events is available after restart (`interactiveRootsAfterRestart`).
- **[VERIFIED 2026-11-25, V-SEARCH-3]** 400/400 old messages decrypted on a new device after recovery via key backup.
- **[VERIFIED]** `EventEncryptionInfo.senderDeviceId` is "as claimed by the sender"; `senderId` is the attested user; `sessionId`
  is the Megolm session (`matrix_sdk_ffi.swift:22909–22927`).
- **[VERIFIED]** In encrypted rooms only `m.relates_to` stays in the clear (cards PROTOCOL §7; `outbound.rs` in the audit).
- **[VERIFIED F-SDK-STATE-1]** State events are encrypted only with the SDK feature `experimental-encrypted-state-events` (MSC4362)
  in a room with encrypted state; Halo's build doesn't enable it. A Coin config sent as *state* would be readable by every
  homeserver in the room (resolved by D186: the config is an encrypted timeline event).
- **[ASSUMPTION V-COIN-E2EE-1]** A member who joins later receives no Megolm keys for earlier messages unless the sender shares
  history (MSC3061-style); then they cannot verify a ledger from genesis. Not tested in Halo.

### D6. Membership and power levels
- **[VERIFIED]** Halo reads current power levels from the SDK's cached state: `Room.getPowerLevels()`
  (`matrix_sdk_ffi.swift:10739`), used in `MatrixRoomPort.swift:25` and `MatrixTimelinePort.swift:402`, fail-closed.
- **[VERIFIED]** No bindings function returns room state *at* an event: the state readers are `getPowerLevels`, `stateEvents(eventType:)`
  (current; for custom types "empty unless … sliding sync `required_state`", `matrix_sdk_ffi.swift:11150–11156`) and
  `subscribeToStateEvents` (live).
- **[VERIFIED]** Custom state isn't readable through `stateEvents` on Halo's classic sync; the sticker port reads
  `m.room.image_pack` with a direct GET (`MatrixStickerPorts.swift:49`) and writes with `sendStateEventRaw` (lines 255, 355).
- **[ASSUMPTION spec]** The server authorises every event against the power levels in its auth state, including `events[<type>]`. In an
  encrypted room the type it sees is `m.room.encrypted`, so a per-type requirement for `…coin.settlement` cannot be enforced
  there.
- **[ASSUMPTION, not pursued: K7 reads authority from the chain]** Power-level changes appear as state items in the timeline with their content, so a client can
  fold them in order; prerequisite: the client has every power-level event since room creation (history visibility, gaps).

### D7. Federation
- **[VERIFIED]** `infra/dev/docker-compose.yml` runs one Synapse (`halo.localhost`); no test in the repository crosses homeservers.
- **[VERIFIED]** Cards and IMP already treat timestamps as foreign-server data (cards PROTOCOL §8 "dishonest homeserver could
  backdate"; RISK_REGISTER T-SKEW).
- **[ASSUMPTION spec]** A homeserver can create events for its own users; a compromised homeserver can therefore forge a coordinator's
  settlement (except in E2EE rooms, where it lacks the device's Megolm keys and the SDK shows an authenticity warning).
- **[ASSUMPTION spec]** After a federation outage servers backfill missing events; a client sees them later and out of timestamp order.

### D8. SQLite
- **[VERIFIED]** `HaloDatabase` (`HaloPersistence/HaloDatabase.swift`): one `DatabasePool` per process, WAL, `busyMode =
  .timeout(5)`, suspension notifications observed; append-only `DatabaseMigrator` migrations `v1-meta` … `v10-life-share`
  (lines 115–189); every table has an `account` column (`deleteAccount`, line 94); shared by app and NSE (App Group).
- **[VERIFIED]** `halo.sqlite` may not hold Matrix events as truth (AGENTS §4.1, §17).
- **[VERIFIED]** `SearchIndexStore` (`search-index.sqlite`): derived, no migrations, `PRAGMA user_version`; `schemaVersion = 3`;
  any other version is deleted and refilled (`SearchIndexStore.swift:13, 123–127`); `card_event` table (line 154); protection
  `complete` (unavailable while locked, app only, not the NSE); one writer (`SearchIndexer`). Per account (`search/<hash>/`).
- **[VERIFIED]** Repository pattern: ports in `HaloDomain/Ports/*` (`CardPorts.swift`: `CardIndexPort`, `CardIndexRepairPort`,
  `InteractiveSendPort`), GRDB stores in `HaloPersistence`, `async` methods.

### D9. Hashing and canonical JSON
- **[VERIFIED]** `HaloDomain` depends only on `HaloFoundation` and must build on Linux (`HaloCore/Package.swift:20`; AGENTS §5);
  no SHA-256 exists in `HaloCore`. CryptoKit is used only in `HaloApple` (`FieldCipher.swift`, `KeychainStore.swift`, …).
- **[VERIFIED]** `InteractiveCodec.encode` uses `JSONSerialization` with `.sortedKeys` — not RFC 8785 (escaping, number
  formatting and UTF-16 key order differ).
- **[ASSUMPTION spec]** RFC 8785 serialises numbers as IEEE-754 doubles; Matrix canonical JSON limits integers to ±(2^53 − 1).

### D10. Indexer, rebuild, dedup and ordering
- **[VERIFIED]** Full rebuild = `SearchIndexer.rebuild()` (empties and refills, `SearchIndexer.swift:160`); incremental = live
  lane `receive` + history lane `step`; targeted = `repair` for cards. Coverage per room, gaps by event ID, no timestamp
  watermark (ADR-0024).
- **[VERIFIED]** De-duplication: SDK de-duplicates timeline items; Halo de-duplicates `op_id`; index rows are unique by
  `(room, event_id)`.
- **[VERIFIED]** Contiguity of a live timeline after a limited-sync gap (IMV-6, `interactiveListConvergesAfterAGap`).

### D11. Concurrency, multi-device, multi-account
- **[VERIFIED]** Coordinators are actors; `SearchIndexer` is the single index writer; long tasks owned and cancelled
  (CONCURRENCY §2, §4). Multi-account: one `AccountScope` per account with its own index ([ADR-0031](../adr/0031-multi-account.md)).
- **[VERIFIED]** Multi-device handling today is "same events, same reducer": a second device's duplicate step is the same `op_id`
  or the wrong phase (cards PROTOCOL §8). There is **no** cross-device lock, leader election or coordination anywhere.
- **[VERIFIED]** The send queue's transaction ID makes a retry one event **per device** only.

---

## E. Technical limitations

| Area | Limitation | Consequence for HCP |
|---|---|---|
| Matrix ordering | Clients see no `prev_events`; timeline order differs per server; `origin_server_ts` is set by the sender's server | Matrix order can't define a ledger; the chain must carry its own sequence |
| Matrix concurrency | No conditional write, no lock, no CAS (PERSISTENCE §6 notes this for account data too) | Exclusive settlement impossible; only fork detection |
| Power levels | Current only; no state-at-event; server can't check per-type levels in E2EE | Authority must be pinned in the ledger's own chain, not re-derived from room history |
| Redaction | Moderators (PL ≥ `redact`) and the sender can redact; content is stripped, event ID stays | A redacted settlement breaks the chain irrecoverably ⇒ Degraded/Frozen |
| History visibility / keys | Late joiners may not see or decrypt earlier events | They can't verify from genesis; need a trusted checkpoint or must be told "Incomplete" |
| Custom types in index | Not listened, not admitted by `.all`, not mapped | Lanes, filter and mapper must change (ADAPTABLE) |
| Relations repair | 500-event cap; one event-focused timeline per missing event | Too slow for large ledgers; needs a bulk read |
| State events | Unencrypted; custom state unreadable via `stateEvents` on classic sync | Config must be a message-like root, not state |
| JSON numbers | RFC 8785 / Matrix canonical JSON ≤ 2^53 − 1 | Cap amounts and supply at 2^53 − 1 or encode as strings |
| Linux build | No SHA-256 in `HaloDomain` | Pure-Swift SHA-256 or a new dependency (decision) |
| iOS execution | A phone runs Halo only in foreground / short BG windows | A phone coordinator settles late; intents can wait hours |
| `search-index.sqlite` | `complete` protection, app only, deleted on schema bump | No balances in NSE/widget while locked; every schema change refills all history |
| Federation tests | One homeserver in `infra/dev` | Cross-server behaviour is unverified |

---

## F. HCP v1.0 protocol review and gap analysis

### F.1 Single-authority settlement does not prevent concurrent writers
Two admins, one admin's two devices, or an old coordinator after failover can each read the same head and append a settlement.
Matrix accepts both. **Fix:** each settlement carries `seq` and `prev` (hash of settlement `seq − 1`). Two valid settlements with
the same `prev` = **fork** ⇒ the ledger is Frozen on every client until an explicit reconcile entry chooses one branch. Pin the
coordinator as **(user ID, device ID)** per epoch: in E2EE rooms the device comes from `EventEncryptionInfo.senderDeviceId`
(claimed, but bound to a Megolm session the SDK checks); in unencrypted rooms there is no device identity in the event
**[ASSUMPTION spec]**, so device pinning only works in E2EE rooms (an argument for allowing Coin only in encrypted rooms).

### F.2 Authority changes and failover
"Room Admin" re-evaluated against current power levels gives different answers on different clients over time (an admin demoted
later would retroactively invalidate settlements). **Fix:** authority is ledger state, not room state: the genesis (config root)
names the issuer and first coordinator; an `authority.transfer` is a chain entry written by the current coordinator; a
`authority.takeover` by the issuer (root sender) starts a new epoch whose first entry names the last head it accepts. Old-epoch
entries after that head are a fork ⇒ Frozen until reconciled. Room power levels are only a *send-time* precondition (server
enforces them in unencrypted rooms; the UI checks current levels), never a *read-time* validity rule.

### F.3 Settlement events can be authorised — but only by `sender` comparison
Authorisation = `sender == coordinator of the epoch` (+ device in E2EE) + valid `prev` + valid `seq` + valid content, applied by
every client on read, exactly as Cards do. A modified client can send invalid settlements but can't make any Halo apply them.
A compromised coordinator homeserver can forge settlements in unencrypted rooms (§D7).

### F.4 Account nonces are unnecessary and harmful
Double spending is prevented by **serialisation in one chain + balance check at settlement time**, not by nonces. Replay is
prevented by settling each intent **event ID** at most once (and `op_id` de-dup). A sequential per-account nonce forces every
device of the payer to agree on the next nonce — a coordination problem Matrix can't solve — and raises the question of whether
rejections consume nonces. **Fix:** drop nonces. Optionally add `expires_at` to intents so a stale intent can't be settled weeks
later. If nonces are kept, rejections must **not** consume them only if intents can't be resubmitted; simpler to not have them.

### F.5 Ordering of concurrent intents
Intents need no total order: the coordinator chooses the order by settling them; insufficient balance ⇒ a `reject` entry in the
chain (rejections are chain entries too, so every client agrees which intents are dead). Deterministic settlement ordering
therefore = `seq`, not `(origin_server_ts, event_id)`.

### F.6 Historical configuration versions
Config as a message-like **root** (immutable: currency ID = root event ID; ledger ID = root event ID) and config changes as
chain entries (`config.update` with the fields that may change, e.g. display name or cap rules). Then every historical version
is replayable from the chain. A state event would be unencrypted, last-writer-wins, unreadable via `stateEvents`, and
unversioned.

### F.7 Redactions and replacements
Replacements: ignore, read original (existing D177 rule). Redactions: a redacted intent can still be settled only if the
settlement copies the intent's terms (amount, from, to) — **recommended: settlements are self-contained**, so a redacted intent
doesn't change history. A redacted **settlement** breaks the hash chain: the ledger becomes Degraded (balances up to the gap are
known; after it, only if a later checkpoint by the coordinator re-anchors them). This must be stated in the product: moderators
can freeze a ledger by redaction.

### F.8 Independent verification of completeness
A user can verify the **prefix** they hold (genesis → head: every link present). They cannot prove they hold the **latest**
head: withholding the tail is undetectable by design in Matrix. Late joiners without old keys can't verify the prefix. So:
"Complete" must mean "contiguous from genesis to the newest head this device has seen and no fork", and the UI must not claim more.

### F.9 Hash chain value
Useful: makes forks, gaps and reorderings detectable and gives every client the same order. Not a security boundary against the
coordinator (it signs nothing beyond Matrix `sender`).

### F.10 Merkle checkpoints
Under one trusted coordinator, a Merkle root signed by the same coordinator proves nothing the chain head doesn't already prove.
Merkle trees pay off only for **partial** verification (proving one balance without the full history), which v1 doesn't need.
**Fix:** v1 checkpoints (if any) = `{seq, head_hash, balances}` written by the coordinator, used to speed rebuilds and to give late
joiners a *trusted* starting point (shown as "Verified from checkpoint", not "Complete"). Merkle structure: defer.

### F.11 Incorrect assumptions in the brief
| Brief says | Evidence says |
|---|---|
| "One active settlement coordinator per ledger epoch" (enforced) | Can't be enforced; only detected (F.1) |
| "Room Admin" authority | Re-derivation from room history isn't available; pin authority in the chain (F.2) |
| "Reuse … Index Rebuild" as is | Lanes don't see custom types; repair caps at 500 (D3, D4) |
| "Sequential account nonces" needed for double-spend | Chain serialisation suffices (F.4) |
| "RFC 8785" with integer amounts | Only exact up to 2^53 − 1 (D9) |
| "Reuse Halo's existing SQLite database" (singular) | Two files with different rules; derived Coin data fits `search-index.sqlite`, not `halo.sqlite` (D8) |
| Four top-level `one.mbm.halo.coin.*` event types | IMP already provides the shape; ADR-0030 rejected parallel protocols (D1) |
| "Merkle checkpoints" add security | Not under single-authority trust (F.10) |
| "Support cross-Homeserver from the beginning" | Unverified; no federation test infra (D7) |

### F.12 Reuse / modify / new
| Reuse as is | Modify | New |
|---|---|---|
| IMP envelope, `InteractiveCodec` roles, `InteractiveSend` (queued sends, encryption), `InteractiveEventExtractor`, edit rule (D177), `SearchIndexer` single-writer model, relations repair pattern, per-account scopes, GRDB pool, ADR-0027 patch | `includeCustom` event-type lists (timeline + history lane), live-lane listeners for the Coin type, `SearchMapper`/`InteractiveIndexPolicy` (index `.other` items of Halo types), `references` paging cap, `search-index.sqlite` schema 4, status per ledger, `InteractiveReducer` order (Coin uses `seq`) | `CoinModule` (pure reducer), JCS encoder, SHA-256, chain verifier, fork/freeze rules, authority epochs, ledger status model, projection tables, personal aggregation, tests |

---

## G. Recommended architecture

> Superseded in part by §K and [PROTOCOL.md](PROTOCOL.md): the founder chose separate event types (K1), so items 1 and 5 below
> describe the alternative not taken; items 2–4 and 6–8 are carried into the PROTOCOL.

1. **Protocol = IMP kinds, not new top-level event types.** One kind, e.g. `economy.coin` (name **[OPEN]**), under the existing
   content key `one.mbm.halo.interactive`:
   - **Root** (`m.room.message`/`m.text`, readable sentence): genesis — `currency` (symbol, decimals ≤ 6), `supply_cap`,
     `issuer` = root sender, `coordinator` = `{user, device}`; ledger ID = currency ID = root event ID.
   - **Intent** = IMP update (`one.mbm.halo.interactive.update`, silent) or notify-update when it must reach a person:
     `op: intent`, `data: {type: transfer|burn|…, to, amount}`, `op_id`; author = `sender`.
   - **Chain entry** = IMP update written only by the coordinator: `op: settle|reject|config|authority|checkpoint`,
     `data: {seq, prev, epoch, …}`; settlements copy the terms of the intent they settle and name its event ID.
   - Mint/reward/system transfer are coordinator-originated chain entries (no intent).
2. **Rules (pure, `HaloDomain/Coin/CoinModule`):** fold chain entries by `seq`; reject any entry whose sender/device isn't the
   epoch coordinator, whose `prev` doesn't match, whose arithmetic overflows (`addingReportingOverflow`) or exceeds the cap, or
   that settles an intent twice; two valid entries with one `prev` ⇒ **Frozen**; gap in `seq` ⇒ **Incomplete**; redacted entry
   ⇒ **Degraded**; history not back to genesis and no checkpoint ⇒ **Incomplete**. Amounts `Int64` ≤ 2^53 − 1.
3. **Hashing:** `entry_hash = SHA-256(JCS({room, root, seq, prev, epoch, op, data, sender}))` — includes Matrix-authoritative
   `sender`, excludes timestamps and event IDs of itself. JCS subset (no floats) and SHA-256 in `HaloDomain` (decision K3).
4. **Projection:** derived tables in `search-index.sqlite` schema 4 (precedent: `card_event`), e.g. `coin_event` (raw entries:
   room, event_id, root_id, role, sender, device, seq, prev, data) and `coin_ledger_status`; balances computed by `CoinModule` from
   `coin_event`, optionally cached in `coin_balance` (derived, dropped on any doubt). Nothing in `halo.sqlite` except, if needed,
   pending outgoing intents (an intent store like `life_share_record`).
5. **Ingestion:** add the Coin event type (if a separate type is chosen) or rely on the interactive update type to
   `includeCustom` for the history lane, a live listener per room for the update type, and index `.other` items whose type is a
   Halo type; `InteractiveIndexPolicy.indexedKinds += coin`. Targeted rebuild per ledger via relations to the root (remove the
   500 cap for Coin; read missing events in bulk with one event-focused timeline paging forward rather than one per event —
   **[ASSUMPTION V-COIN-REBUILD-1]**).
6. **Coordinator runtime:** an actor `CoinSettlementCoordinator` that runs only on the pinned device, settles in FIFO of first
   seen, re-reads the head before each append, and stops (does not retry) when it sees a fork. Liveness problem (phone asleep)
   ⇒ decision K6 (a bot account as coordinator is a Matrix user, not a Coin backend).
7. **Personal ledger:** query `coin_event` across rooms per account, like `CardCoordinator.collection`.
8. **Rooms:** Coin only in encrypted rooms (device pinning, privacy, D156 precedent warns for ledgers) — decision K5.

---

## H. Implementation roadmap

| Phase | Scope | Depends on | Acceptance criteria |
|---|---|---|---|
| 0 | ADR-0032 "Halo Coin" (this audit's decisions), PROTOCOL doc, founder answers K1–K9 | — | ADR accepted; DECISION_LOG rows; OPEN_QUESTIONS V-items listed |
| 1 | Pure domain: models, JCS subset, SHA-256, `CoinModule` reducer, chain verifier, statuses, `InteractiveIndexPolicy` entry | 0 (K1–K4) | Linux `swift test` green; JCS and SHA-256 against RFC 8785 / FIPS 180-4 vectors; property tests: same entries in 200 random arrival orders ⇒ same state; duplicate, fork, gap, redaction, overflow, cap, unauthorised sender/device matrices; no Foundation `Double` anywhere in amounts |
| 2 | Adapter: send via `InteractiveSend`; timeline + history filter lists; live listener; mapper; contract tests on `infra/dev` (clear + encrypted, restart, second device, two coordinators racing ⇒ Frozen on both accounts) | 1 | Contract tests pass 3/3; existing `interop` suite and unread suite (P1–P10, S01–S22) unchanged |
| 3 | Projection: `search-index.sqlite` schema 4, `coin_event`, per-ledger status, targeted rebuild via relations, removal on leave/sign-out | 2 | Full rebuild and incremental produce identical state (golden test); a 5,000-entry ledger rebuilds within a budget set in the ADR |
| 4 | Coordinator actor + liveness decision (K6), authority transfer/takeover | 3 | Kill mid-append ⇒ no duplicate entry; failover produces either a clean epoch or a detected fork |
| 5 | Federation validation: second Synapse in `infra/dev`, cross-server ledger, outage and backfill | 2 | V-COIN-FED-1…3 pass; clock-skew test proves order independence |
| 6 | UI (wallet, personal ledger) — out of the brief's Phase 1 | 3, 4 | Honest UI: every non-Complete status visible |

---

## I. Risk register

| Sev | ID | Risk | Mitigation |
|---|---|---|---|
| Critical | CR-1 | Concurrent coordinators fork the ledger (multi-admin, multi-device, failover) | `seq`+`prev` chain, fork ⇒ Frozen, device-pinned epochs, explicit reconcile entry |
| Critical | CR-2 | Users treat Coin balances as money; regulatory exposure (stored value, rewards) | Product/legal decision before ship (K9); no fiat exchange; no transfer of value outside Halo |
| High | HR-1 | Redaction by a moderator breaks the chain | Degraded status; coordinator checkpoints; document that moderators can freeze a ledger |
| High | HR-2 | Late joiners / new devices without key backup can't decrypt history ⇒ permanent Incomplete | Require key backup for coordinators; trusted checkpoints; V-COIN-E2EE-1 |
| High | HR-3 | Coordinator phone offline ⇒ intents wait for hours | K6 (bot coordinator or accept latency); intent expiry |
| High | HR-4 | Index lanes miss Coin events (custom types) ⇒ projections silently wrong | Phase 2 lane changes + golden rebuild test; status never "Complete" with unknown gaps |
| High | HR-5 | Compromised homeserver forges coordinator settlements in unencrypted rooms | E2EE-only Coin (K5); authenticity warnings surface as Degraded |
| Medium | MR-1 | Rebuild cost for large ledgers via per-event reads and 500-relation cap | Bulk read path; V-COIN-REBUILD-1 |
| Medium | MR-2 | `search-index.sqlite` schema bump refills all message history | Bundle Coin tables into one bump; consider a separate derived file only if refill cost is unacceptable (K2) |
| Medium | MR-3 | JCS/SHA-256 implementations diverge across platforms | Shared test vectors in repo; byte-exact golden hashes |
| Medium | MR-4 | Patched SDK carry grows (more custom types) | Keep Coin under the existing interactive update type (no patch change) |
| Medium | MR-5 | Other Matrix clients can't see silent Coin events; notify-update sentences can be forged there | Same accepted limit as Cards (PROTOCOL §8) |
| Low | LR-1 | Clock skew | Irrelevant to chain order; used only for display and intent expiry |
| Low | LR-2 | Room upgrade (tombstone) strands a ledger | Out of v1; ledger is bound to its room |
| Low | LR-3 | Balances unreadable in NSE/widget while locked (`complete` protection) | Accept for v1 |

---

## J. Final recommendation

**Simplify the protocol before implementation.** Build Halo Coin as IMP kind(s) on the existing transport, with a
coordinator-written hash chain ordered by explicit sequence numbers, authority pinned in the chain (user + device per epoch),
fork ⇒ freeze, intent identity by event ID instead of nonces, no Merkle trees in v1, projections as derived tables refilled by
the existing indexer once its lanes admit the Coin events, and Coin limited to encrypted rooms. Do not start Phase 1 until the
decisions below are recorded in an ADR (AGENTS §0.3–0.4).

What was not done: no build, test or homeserver run (read-only audit); federation, late-joiner key sharing, power-level state
items in the timeline, and bulk relation reads are unverified and listed as V-items.

---

## K. Engineering decisions required before Phase 1

### Founder answers (2026-12-04)
| Item | Answer | Consequence |
|---|---|---|
| K1 Transport | **New event types** `one.mbm.halo.coin.{config,intent,settlement,checkpoint}` (not an IMP kind) | Needs an ADR stating why Coin departs from ADR-0030's "no parallel protocol". **Correction to §A/§C:** the Rust patch needs no change: `includeCustom(eventTypes:)` takes the list at run time, so only Halo's Swift lists change (`MatrixTimelinePort.swift:37`, the history lane's `filter: .all` at `MatrixMessageIndexSource.swift:319`), plus live listeners built with `messageLikeEventTypeFromString`. `InteractiveSend` hard-codes the update type (`MatrixInteractiveSendPort.swift:45`), so Coin needs a sibling send path over the same `sendRawQueued`. All four are custom types: no fallback text in other clients, no unread, no push in unencrypted rooms, so a recipient isn't told about a transfer unless Halo adds a separate notify message. `config` is a message-like event, never state (§F.6). Relation to the genesis stays `m.reference` so the `/relations` repair works |
| K7 Authority | **Pinned coordinator (user + device) per epoch in the chain; fork ⇒ Frozen** | As §F.1–F.2 |
| K5 Rooms | **Encrypted rooms only** | Device pinning through `EventEncryptionInfo.senderDeviceId`; the composer refuses Coin in unencrypted rooms |
| K6 Coordinator | **Either:** the genesis names the issuer's device or a bot account | Bot coordinator = an ordinary Matrix user with its own device; same rules. The bot itself is outside this repository |

| (D186) Config | **Encrypted message-like event**, never state | State is plaintext in Halo's build (F-SDK-STATE-1); the genesis and every config version are chain events sent through `sendRawQueued` |
| K2 Storage | **`search-index.sqlite` schema 4** (derived Coin tables beside `card_event`) | One full re-index of message history on upgrade; app only, unavailable while locked; nothing Coin-related in `halo.sqlite` except, if needed, pending outgoing intents |
| K3 Hashing | **swift-crypto** for SHA-256 | New dependency: AGENTS §11 applies (justification, licence file read — Apache-2.0 expected, verify — exact version pin, DEPENDENCY_INVENTORY row). `HaloDomain` today imports only `HaloFoundation` (AGENTS §5, MODULE_BOUNDARIES, `check-boundaries.sh`): the ADR must amend that rule for `Crypto`. On Apple platforms swift-crypto forwards to CryptoKit, on Linux it builds BoringSSL. RFC 8785 canonical JSON is not in swift-crypto: Halo still writes its own JCS subset |
| K4 Amounts | **Integers, 0 … 2^53 − 1** | `Int64` in code with checked arithmetic; the decoder rejects larger values and any non-integer number |
| K8 Nonces / Merkle | **Dropped from v1**; intent identity = event ID, settled at most once; checkpoint = `{seq, head_hash, balances}` by the coordinator | Brief's "sequential account nonces" and "Merkle checkpoints" requirements are withdrawn for v1 |
| K9 Scope | **Community points only**: no cash value, no exchange, no cash-out, no transfer outside Halo | Product copy and App Review notes must say so; no fiat amounts in the protocol |

All K-items are answered and recorded: D185 (K1, K2, K4–K9), D186 (config encryption), D187 (K3), [ADR-0032](../adr/0032-halo-coin.md),
[PROTOCOL.md](PROTOCOL.md), ROADMAP M27. Phase 1 = M27-1.

1. **K1 — Transport:** HCP as an IMP kind under `one.mbm.halo.interactive` (recommended) or four new `one.mbm.halo.coin.*` event
   types (needs a patch-list change and a superseding argument against ADR-0030's "no parallel protocol").
2. **K2 — Storage file:** Coin projections in `search-index.sqlite` schema 4 (recommended; derived, app-only, refilled) or new
   derived tables in `halo.sqlite` (shared with NSE but governed by "no Matrix events as truth" and append-only migrations).
3. **K3 — Hashing in `HaloDomain`:** pure-Swift SHA-256 + JCS subset in `HaloDomain` (recommended; no dependency) or swift-crypto
   (new dependency, AGENTS §11) or a hash port (breaks determinism tests on Linux).
4. **K4 — Amount range:** `Int64` capped at 2^53 − 1 (recommended) or decimal strings.
5. **K5 — Room types:** encrypted rooms only (recommended) or also unencrypted with a warning (no device pinning, forgeable by a
   homeserver).
6. **K6 — Coordinator runtime:** the issuer's phone (accept latency), a bot account the founder runs (a Matrix user, not a Coin
   backend — but it is an always-on service), or either.
7. **K7 — Authority model:** authority pinned in the chain with transfer/takeover entries (recommended) vs. re-derived from room
   power levels (not implementable with current SDK surface).
8. **K8 — Drop sequential account nonces and Merkle checkpoints from v1** (recommended), keeping optional coordinator checkpoints
   `{seq, head, balances}`.
9. **K9 — Product/legal scope:** what Coin may represent (points only, non-transferable outside Halo, no cash-out) before any
   wire format is frozen.
