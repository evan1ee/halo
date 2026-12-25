# Halo Badge — Architecture Proposal (Level 3, awaiting approval)

Status: **Proposal; D1–D4 decided 2026-12-06, awaiting approval of the full design.** No production code is written until it is approved ([FEATURE_WORKFLOW.md](../development/FEATURE_WORKFLOW.md), Level 3: custom `one.mbm.halo.*` events, authorization, sync).

Badge = recognition and honor, scoped to one room. Coin = value. Card = rights. Badge shares *infrastructure* with them (canonical JSON, SHA-256, SDK send queue, `ClientServerAPI`, derived index, notify `m.text`), never business logic.

## 1. What the repository already gives us (Phase 1 findings)

| Need | Existing piece | Reuse? |
|---|---|---|
| Queued custom timeline sends, survive restart | `Timeline.sendRawQueued` (patched FFI, `ios/SDKVERSION.md`) | Yes |
| Custom room state send/read | `Room.sendStateEventRaw`, `Room.stateEvents(eventType:)` (used by `MatrixCoinTransport` discovery markers) | Yes |
| Power-level capability check | `RoomPowerLevels.canUserSendState(userId:stateEvent: .custom(value:))` (used in `MatrixRoomPort`) | Yes |
| Related events of a root | `/relations/{id}/m.reference` via `ClientServerAPI` (allow-listed direct HTTP) | Yes |
| Fetch one event, decrypted | `Room.loadOrFetchEvent` | Yes |
| Deterministic bytes + hashing | `CanonicalJSON`, `HaloSHA256` (HaloDomain) | Yes |
| Live custom events in a timeline | `TimelineFilter::IncludeCustom` + extractor pattern (`CoinEventExtractor`) | Yes, own extractor |
| Recipient alert that degrades in Element | Notify `m.text` + `m.mentions` (Cards ADR-0030, `CoinNotice`) | Yes |
| Derived, rebuildable index | `search-index.sqlite` (`card_event`, Coin tables) | Yes, own tables |
| Explicit local intent (multi-step send) | `CoinOutbox` pattern | Yes, own outbox |
| Member list, roles, power levels | `RoomDetails`, `RoomPowerLevel`, `RoomModeration` | Yes |
| Reducer for interactive messages | IMP (`InteractiveReducer`, `CardModule`) | **No**: see §8 |
| Pinned-coordinator chain | Coin chain | **No**: see §8 |

**Naming clash.** `Badge` already means the app-icon unread count in this codebase (`BadgePort`, `BadgeCalculator`, `FakeBadgePort`, `SystemBadge.swift`, AGENTS.md invariant 2). The product stays "Halo Badge" and the wire namespace stays `one.mbm.halo.badge.*`; Swift types and modules use the **`HaloBadge`** prefix (`HaloBadgeDefinition`, `HaloBadgeService`, `FeatureHaloBadges`, `HaloBadgeRendering`), never a bare `Badge*`, so read-state code and lints never get confused with this domain. *(D1, decided.)*

## 2. The core problem: who is allowed?

Matrix lets any joined member send any **timeline** event type. Custom timeline types carry no authorization; only the sender is authenticated (by the homeserver, and by Megolm `sender_device` in E2EE rooms). The homeserver *does* enforce `m.room.power_levels` on **state** events, but at send time only, and state is cleartext (no MSC4362) and last-writer-wins. The SDK also exposes no "state at event", so a reader cannot ask "was Alice an admin when she sent this award?" (`RoomStateEvent` gives type, state key, sender, content: no event ID, no timestamp).

**Proposal: encrypted content, cleartext authority anchors.** *(D2, decided.)*

- Everything meaningful (badge name, description, artwork, recipients, recognition message, revocation reason) travels as **encrypted timeline events** in E2EE rooms.
- Every *administrative* event (definition revision, award, revocation) is paired with a write-once **anchor state event** `one.mbm.halo.badge.anchor`. The homeserver only accepts it from a sender whose power level covers that state type. Its content is just `{v, event_id, hash}`: a random ID and a salted hash. The homeserver learns "this room uses Halo Badge, N admin actions happened", nothing about names, people or messages.
- A reader accepts an administrative event **only if** an anchor exists whose `sender` equals the event's sender, whose `event_id` names it, and whose `hash` matches `SHA256(canonical(type, content, sender, room))`. So authority is enforced by the homeserver at send time, and history is not rewritten by a later demotion (the anchor stays).
- **Recipient actions need no anchor.** Accept/decline is valid only from `sender == recipient`, which the homeserver authenticates; and the homeserver rejects any send from a non-member, so **a non-member can never accept**. An award to a non-member stays pending forever and never enters a collection.

Who counts as "Room Administrator" = whoever `canUserSendState(.custom("one.mbm.halo.badge.anchor"))`. Unset, Matrix falls back to `state_default` (usually 50, moderators). Halo's one-time **"Set up Badges"** action (by someone who can edit power levels) writes `events["one.mbm.halo.badge.anchor"] = 100` so only admins qualify; the room can lower it later. Halo never shows admin controls when the check fails (fail-closed, like `MatrixRoomPort`).

## 3. Event schema (`one.mbm.halo.badge.*`, v1)

All content is canonical JSON (`CanonicalJSON`). IDs are random 128-bit, base64url. `v` is the protocol version; unknown higher versions are shown as "needs a newer Halo", never guessed.

**Timeline events** (sent with `sendRawQueued`; encrypted in E2EE rooms):

```jsonc
// one.mbm.halo.badge.definition — one revision of a badge (create, edit, archive)
{ "v": 1, "badge_id": "b_…", "rev": 3, "status": "active" | "archived",
  "name": "Night Owl", "description": "…",
  "artwork": { "template": { "shape": "medal", "material": "gold", "symbol": "moon.stars", "tint": "#…" } }
          // or { "image": { EncryptedFile (encrypted rooms) | "url": mxc (plain rooms), "w", "h", "blurhash" }, "frame": { "shape", "material" } }
  "salt": "…" }

// one.mbm.halo.badge.award — one award action, one or more recipients
{ "v": 1, "award_id": "a_…", "badge_id": "b_…", "definition": "$defRevisionEventID",
  "recipients": ["@bob:x", "@carol:y"], "message": "Thank you for…", "salt": "…" }

// one.mbm.halo.badge.response — recipient's answer, m.reference → award
{ "v": 1, "m.relates_to": { "rel_type": "m.reference", "event_id": "$award" }, "answer": "accept" | "decline", "op_id": "…" }

// one.mbm.halo.badge.revoke — m.reference → award, for one recipient
{ "v": 1, "m.relates_to": { "rel_type": "m.reference", "event_id": "$award" }, "recipient": "@bob:x", "reason": "…", "salt": "…" }
```

**State event** (cleartext, power-level gated, never overwritten by Halo):

```jsonc
// type one.mbm.halo.badge.anchor, state_key "def:<badge_id>:<rev>" | "award:<award_id>" | "revoke:<award_id>:<user_id>"
{ "v": 1, "event_id": "$…", "hash": "<base64 sha256>" }
```

**Notify** (`m.room.message`/`m.text` with `m.mentions.user_ids` = recipients, plus `one.mbm.halo.badge.notify: { award: "$…" }`): *"Alice awarded you a badge in Design Guild."* No badge name or message in the body, so a notify never carries more than the room already shows, and Element users get a readable line. Push comes from the mention through normal push rules (Invariant 2: a push is a hint, never truth).

Why the salt: anchors are cleartext; without a random salt a homeserver could brute-force a short message or a guessable recipient list from the hash.

## 4. Lifecycle and reducer rules (pure, `HaloDomain/HaloBadge`)

Inputs per room: anchors (from room state), administrative events fetched by ID, responses/revokes (from `/relations` of each award + live timeline), current membership, current anchor capability. Output: definitions, award records, per-recipient state. Deterministic order `(origin_server_ts, event_id)`; duplicates by `event_id` are dropped (replay-safe).

Per (award, recipient) state machine:

```
          accept (sender == recipient)
pending ───────────────────────────────▶ accepted ──revoke──▶ revoked
   │  decline (sender == recipient)                              ▲
   └───────────────────────────────────▶ declined                │
   └──────────────────────────────────────────── revoke ─────────┘
```

| Rule | Enforced by |
|---|---|
| Definition / award / revoke valid only with a matching anchor from the same sender in the same room | homeserver (PL at send) + every reader |
| Award's `definition` must be an anchored revision of `badge_id` **in this room**, not archived at the award's time | readers (cross-room assignment rejected) |
| Response valid only from the recipient, only from `pending`; the **first** valid response wins, later ones (any device, any replay) are ignored | homeserver (sender) + readers → idempotent accept |
| Revoke applies to `pending` or `accepted`; second revoke is a no-op | readers → idempotent revoke |
| Duplicate: a recipient with an active (`pending`/`accepted`) award of the same badge; the issuing client refuses, readers keep the earliest and mark later ones `duplicate` | client + readers |
| Editing creates a new revision; awards pin the revision they were issued with, so history is never rewritten | schema |
| Archive = revision with `status: archived`; "delete" = archive + hidden from management. Awards survive both | schema |
| No expiry of pending awards | — |
| In an encrypted room a definition, award, revocation or response counts only when its sender can be told (`EventOrigin`, ADR-0028 item 5); a record that can't is listed as *can't be verified*, an answer that can't is ignored | readers; an unverified device sends none |

Self-award: an admin *can* award themselves through any client; the homeserver allows it because they hold the power level. The spec's "cannot award themselves through client-side manipulation" holds for **non-admins** (no anchor is possible). Halo's UI excludes the issuer from the picker; readers mark self-awards as such. *(Flagged: true prevention for admins is not enforceable in Matrix.)*

## 5. Sync, offline, multi-device

- **Discovery:** `stateEvents("one.mbm.halo.badge.anchor")` from the device's room state (as Coin markers do) lists every administrative event, so no timeline scan. Unknown event IDs are fetched with `loadOrFetchEvent`; responses/revokes come from `/relations` of each award plus a live timeline lane with `IncludeCustom`.
- **Pending never disappears:** anchors are cleartext room state, so a fresh device knows every record exists before its keys arrive and shows it as *"Waiting for keys"* (honest UI) in award history; the recipient sees the award once key backup or a key share decrypts it. Anchors deliberately do not name recipients, so a device without keys cannot yet tell whom an award is for.
- **Two-step issue:** send the award with `Room.sendRaw` (encrypted in E2EE rooms; returns the event ID the anchor needs) → anchor → notify. Each step is recorded in `halo_badge_outbox` in `halo.sqlite` (an explicit local intent, Invariant 1; content encrypted with the account's `FieldCipher`) and `HaloBadgeService.resume()` finishes it after a crash or offline. A write the SDK fails without a Matrix error is retried; a refusal from the server (`M_FORBIDDEN`) drops it. Until the anchor lands, the issuer sees *"Issuing…"*, never "awarded".
- **No stored index (implemented, diverges from the first draft):** a room read pages one live timeline back until every anchored event was seen. Responses and revocations always follow their award, so they are covered too, without `/relations`, and the read works offline from the SDK's event cache. A derived table in `search-index.sqlite` would have forced every account's search index to rebuild; it can be added later if reads prove slow.
- **Responses** go straight through the SDK send queue; two devices accepting at once produce two events, and the first-wins rule makes that harmless.

## 6. Membership and room lifecycle

| Situation | Behavior |
|---|---|
| Member leaves | Records stay. Collection shows them under **"Past membership"**, not as current honors. No new awards can be accepted (server rejects the send). |
| Member rejoins | Nothing to restore: the same events reduce to the same accepted badges, original issuer and date. No duplicates. |
| Room left / archived / upgraded (tombstone) | Local index keeps a snapshot labelled with the old room; never merged into another room or a global collection. After leaving, only history up to the leave is readable (Matrix limit). Upgrades do not migrate badges in v1. |
| Room forgotten / purged on the server | Only the local derived snapshot remains; Halo labels it "archived room" and does not claim it is verifiable. |

## 7. Security and privacy limits (stated honestly)

1. **Homeserver trust.** Power levels are enforced by homeservers. A malicious homeserver can forge anchors, as it can forge any power-level decision in Matrix. In an encrypted room it can't write the record an anchor names: that has to come from a device signed by its sender's identity. In a room without encryption the homeserver's word is all there is. We claim no cryptographic authority beyond that.
2. **Room members can decrypt everything in the room.** In E2EE the encryption boundary is the member set: any member's client can decrypt a recognition message or see another member's pending award. Halo's UI shows pending awards and messages only to the recipient and admins, but that is UI policy, not cryptography. *(D3, decided: accepted for v1; the UI says plainly who can see a message. Per-recipient encryption is a possible later extension.)*
3. **Anchors are last-writer-wins.** An admin could overwrite an anchor with raw API calls. Halo never does; readers treat a changed hash as an invalid record ("record changed"), so tampering shows up and is never silently accepted.
4. **Redaction.** An admin or the sender can redact an award event. The anchor remains, so Halo shows "record removed" instead of silently dropping it.
5. **Unencrypted rooms.** Content is cleartext there, like everything else in that room. *(D4, decided: allowed. The anchor/hash rules are the same; only the transport differs.)*
6. **MSC4268** stays DEBUG-only (ADR-0032): production keeps `sender_device` on decrypted events.
7. **State growth.** One anchor per admin action (~150 bytes). Batch awards share one anchor. Budget: 1,000 actions ≈ 150 KB of room state, checked in the scale gate.

## 8. Rejected alternatives

| Alternative | Why not |
|---|---|
| IMP kind `give.badge` (like Cards) | No authority model (any member could "award"), last-writer-wins reducer, and it makes Badge a Card variant, which the brief forbids. |
| Coin-style chain pinned to one coordinator device | Badge authority must follow room admins, not one device; badges need no total order or balances. |
| Full definitions/awards as room state | The homeserver enforces it, but names, recipients and messages would be cleartext in E2EE rooms (same reason as ADR-0032). |
| Encrypted timeline only, readers check *current* power levels | A demoted or departed admin's past awards would vanish, breaking historical integrity. |
| Per-event "state at event" via `/context` | Works, but costs one HTTP request per event and trusts the homeserver just as much. Kept as a fallback if anchors prove too costly in state. |
| Account data for the collection | A second source of truth, invisible to the room (Invariant 1). |
| Backend service | New infrastructure and a new trust root for no gain. |

No new third-party dependencies.

## 9. Modules

| Layer | New | Integration |
|---|---|---|
| HaloDomain | `HaloBadge/`: models, `HaloBadgeWire` (codec, hash), `HaloBadgeReducer` (anchor checks and lifecycle), `HaloBadgeCollection` (sort/filter, past membership, visibility, eligibility); ports `HaloBadgeTransportPort`, `HaloBadgeOutboxPort` | `CanonicalJSON`, `HaloSHA256` |
| HaloApplication | `HaloBadgeService` actor: set up, define, edit, archive, award, accept, decline, revoke; outbox driver; queries | room routes, notification routing |
| HaloMatrixAdapter | `MatrixHaloBadgeTransport`, `HaloBadgeEventExtractor`, live timeline lane | `sendRawQueued`, `sendStateEventRaw`, `stateEvents`, `ClientServerAPI` |
| HaloPersistence | `HaloBadgeOutboxStore` (`halo_badge_outbox`) | `halo.sqlite` migration `v11-halo-badge-outbox` |
| HaloBadgeRendering | Medal renderer (shapes × materials × engraving), custom-artwork frame, light/dark material palettes, small-size simplification | design tokens |
| FeatureHaloBadges | Screens in §10 | — |
| FeatureRoomDetails / FeatureProfile / FeatureTimeline | Entry rows, member indicator, profile section, notify-row rendering | via HaloApplication routes (features never import each other) |
| HaloPlatform | Notification category "View award", haptics | existing `NotificationActions` |

## 10. UI plan

Design system first (Phase 3a): a parametric **medal**: shape (round medal, shield, hexagon, rosette), material (gold, silver, bronze, rose gold, graphite, enamel colours), engraved SF Symbol or monogram, rim with knurling, a soft specular highlight that tracks device tilt (off with Reduce Motion). At 28 pt the renderer drops the rim detail and keeps silhouette + symbol so the badge still reads. Around 16 built-in templates. Custom images always sit inside a medal frame so every badge looks like part of one family. Artwork is drawn in SwiftUI, with no bitmaps for templates, so it renders the same on every device.

Screens: (1) Room Badge Collection: grid, count, sort newest/oldest, filter by badge, "Past membership" section. (2) Badge Detail: large medal, name, description, room, awarded by, date, message, status, revision note if the badge has since changed. (3) Pending Awards. (4) Award notification row + push. (5) Acceptance: full-screen reveal, medal turns in with a light sweep; Accept settles it into its grid slot (matched geometry, success haptic); Decline is quiet and confirms once. (6) Room Badge Management. (7) Create/Edit with live preview. (8) Member picker: excludes self, non-members, and members who already hold the badge (shown, disabled, with reason). (9) Award History: issued, accepted, declined, revoked, duplicate, "record changed/removed". (10) Revoke confirmation with optional reason.

As built in Phase 3 (`FeatureHaloBadges`, entered from a "Badges" row in Room info → `ChatsRoute.roomBadges`): the collection groups by recency only (sort and filter controls wait for Phase 5's scale work); the reveal is a simple scale-in, and the full reveal, collect and tilt motion is Phase 4; the editor offers templates, shapes, finishes and symbols, and **custom image upload is not built yet** (the wire format and renderer support it; an edited image badge would be saved as a template). The member strip (`HaloBadgeMemberStrip`) is ready for the room member profile but not yet placed there. The page refreshes when the room's summary changes and every 20 s while open, because responses and revocations don't move the summary.

As built in Phase 4: the notice shows in the chat as a compact chip ("Alice awarded you a badge", or "awarded a badge" for everyone else, never the badge or message) that checks its award against the room's anchored records and says "couldn't be verified" otherwise, since anyone can send a notice. Its plain body is neutral ("A badge was awarded in this room"), because every member sees it. A push whose raw event shows the notify key reads "Alice awarded you a badge"; in encrypted rooms where the push only has ciphertext, the neutral body shows. Tapping a push opens the chat at the notice; there is no separate push category. The reveal turns the medal in from edge-on with a sweep of light and a halo; Accept collects it (the medal drops away, a success haptic plays, VoiceOver announces it, and the tile lands with a glow in the collection); Decline is quiet. Large medals follow device tilt (CoreMotion, one shared stream, only while on screen). Under Reduce Motion every one of these is a fade or a still medal.

As built in Phase 5 (hardening): the room reader keeps the badge timeline of the last 4 rooms open, so a refresh costs only what arrived since and each read pages at most 50 × 100 events further back, continuing next time (a very old award shows "Not on this device yet" until reached; the SDK's single-event fetch has no raw JSON to check a hash against). The reducer handles a room with 2,000 answered awards in about 0.15 s in a release build (`HaloBadgeScaleTests`, gated at 3 s in debug) and gives the same state in any arrival order. A queued write that keeps failing is given up once it has failed 20 times and is 3 days old (`halo_badge_outbox.failures`, `created_at`, migration v12), so nothing shows "Sending…" forever. The collection shows its count, sorts newest or oldest, and filters by badge; the detail says when the badge was changed or archived after the award. At accessibility text sizes the grid uses fewer columns, medals scale with text (up to 140 pt), the pending row stacks, and fact rows put values under labels.

Every animation has a Reduce Motion fallback (cross-fade). VoiceOver: "Night Owl badge, gold medal, awarded by Alice on 3 December". Unconfirmed states ("Issuing…", "Accepting…", "Waiting for keys") look visibly different from confirmed ones (Invariant 3). Before implementing, I will produce mockups of the 10 screens for review.

## 11. Phases (one branch `feat/halo-badge`, staged commits that each build and pass)

1. **Feasibility (this doc)** → approval; then ADR-0033 in [ARCHITECTURE_RATIONALE.md](../ARCHITECTURE_RATIONALE.md).
2. **Domain + protocol:** wire codec, reducer, authority, collection logic; adapter transport and reader; outbox; index. Contract tests against local Synapse (`scripts/contract-test.sh`): anchor rejected for non-admin (real server 403), non-member cannot respond, replay/duplicate, two-device accept, offline outbox recovery, leave/rejoin.
3. **Visual system + UI:** renderer, design tokens, 10 screens, room/profile entry points.
4. **Notifications + motion:** notify rendering, push category, reveal/accept/collect animations, haptics, Reduce Motion.
5. **Hardening:** scale gate for state growth, accessibility audit, full prepush, targeted UI tests.

## 12. Test map (brief §14)

| Area | Where |
|---|---|
| Create / edit / archive, award (single, batch), accept, decline, revoke, collection, history | `HaloDomainTests/HaloBadge` (pure reducer, injected clock), `HaloApplicationTests/HaloBadgeServiceTests` |
| Non-admin cannot define/award (server 403 + reader rejects unanchored), non-member cannot accept, recipient-only responses, cross-room definition rejected | reducer tests + `HaloBadgeContractTests` (Synapse) |
| Duplicate prevention, idempotent accept/revoke, replay, history preserved across edit/archive/redaction, multi-device, offline outbox, leave/rejoin | reducer + service + contract tests |
| Rendering, small-size legibility, light/dark | `HaloBadgeRenderingTests` |
| View models | `FeatureHaloBadgesTests` |

## 13. Decisions (2026-12-06)

- **D1** Swift prefix `HaloBadge`; wire namespace `one.mbm.halo.badge.*`.
- **D2** Encrypted content + cleartext power-level-gated anchors.
- **D3** Recognition messages and pending awards are visible to members' clients; Halo's UI limits them to the recipient and admins and says so.
- **D4** Badges work in encrypted and unencrypted rooms.

Still open for approval: the full design above (event schema, reducer rules, "Set up Badges" raising the anchor power level to 100, self-award limitation, phases).
