# Interactive Messages — SDK Capability Audit

> Status: research for review (2026-12-01; revised the same day after **D152 / [ADR-0027](../adr/0027-patched-sdk-ffi-build.md)**:
> the founder chose a bindings-only SDK patch instead of waiting for upstream) · No app code changed · Companion docs:
> [PRODUCT_OVERVIEW](PRODUCT_OVERVIEW.md), [ARCHITECTURE](ARCHITECTURE.md), [PROTOCOL](PROTOCOL.md),
> [IMPLEMENTATION_ROADMAP](IMPLEMENTATION_ROADMAP.md), [RISKS_AND_DECISIONS](RISKS_AND_DECISIONS.md)

This audit answers: **can Halo build Interactive Messages without forking the Matrix Rust SDK?**
Answer: **yes.** The SDK crates (`matrix-sdk`, `-ui`, `-base`, `-crypto`) are used unmodified. With the prebuilt package
everything works except custom event types in the Timeline and queued raw sends; both are blocked only in the FFI
bindings crate, which Halo now patches (D152). No core SDK crate is changed.

## 1. What was inspected

| Source | Version | How it was read |
|---|---|---|
| `matrix-rust-components-swift` (the binary package Halo ships) | `26.11.17`, checkout commit `d766cb9` ("Bump to version 26.11.17 (matrix-rust-sdk/main b93751e…)") | Generated `Sources/MatrixRustSDK/matrix_sdk_ffi.swift` (63,377 lines), `matrix_sdk_ui.swift`, `ruma_events.swift` in `ios/Packages/HaloApple/.build/checkouts/` |
| `matrix-rust-sdk` Rust source | commit `b93751e93da6949a6a8ef8ff0b2c1c8faacaf677` ([ios/SDKVERSION.md](../../ios/SDKVERSION.md)) | `bindings/matrix-sdk-ffi/src/{timeline/mod.rs,room/mod.rs}`, `crates/matrix-sdk-ui/src/timeline/{builder.rs,controller/mod.rs,event_handler.rs,event_filter.rs,event_item/mod.rs,event_item/remote.rs,mod.rs}`, `crates/matrix-sdk/src/send_queue/{mod.rs,upload.rs}`, `crates/matrix-sdk/src/event_cache/caches/read_receipts.rs`, `crates/matrix-sdk/src/latest_events/latest_event/builder.rs`, `crates/matrix-sdk/src/room/futures.rs`, `crates/matrix-sdk-crypto/src/olm/group_sessions/outbound.rs` |
| Upstream work | — | matrix-org/matrix-rust-sdk#7512 (draft, open, last updated 2026-11-18): "Allow UI and FFI consumers to opt-in to custom msgtypes" |
| Halo code | `main` at `768135e` | `HaloMatrixAdapter/Timeline/{MatrixTimelinePort,TimelineMapper}.swift`, `Notifications/MatrixNotificationPort.swift`, `Search/MatrixMessageIndexSource.swift`, `RoomList/MatrixRoomListPort.swift`; `HaloDomain/Timeline/TimelineModels.swift`, `ReadState/ReadState.swift`, `Bots/*`; `FeatureTimeline/TimelineViewModel*.swift`, `TimelineRow.swift` |
| Halo records | — | [M20-19 notes](../development/ROADMAP_NOTES.md#m20-19) (custom `msgtype`s dropped, verified on live Synapse) |

**[VERIFIED]** below means read in one of these sources (path or symbol given). Behaviour only a homeserver can prove is
**[ASSUMPTION]** with an item: `IMV-n` ([RISKS_AND_DECISIONS](RISKS_AND_DECISIONS.md) §3) or, for the patch, V-SDKPATCH-1…3
([OPEN_QUESTIONS](../OPEN_QUESTIONS.md)).

## 2. Capability matrix

**Layer:** **SDK** = existing capability used as is · **App** = Halo Domain/Application/Feature code · **Adapter** = new code in
`HaloMatrixAdapter` · **Patch** = Halo's bindings-only patch (ADR-0027) · **Fork** = change to an SDK crate (none needed).

| # | Capability | Prebuilt `26.11.17` | With the patch | Layer | Evidence |
|---|---|---|---|---|---|
| 1 | Send `m.room.message` (`m.text`/`m.notice`) with Halo metadata through the send queue | ✅ | ✅ | SDK + Adapter | **[VERIFIED]** `Timeline.sendWithExtraContent(msg:extraContentJson:)` — "merges the given additional top-level fields … into the outgoing event's content" (FFI `timeline/mod.rs` → UI `send_with_extra_content` → `upload::merge_extra_content`) |
| 2 | Extra fields can't clobber Matrix fields | ✅ | ✅ | SDK | **[VERIFIED]** `merge_missing_fields`: an existing key wins (warning); nested objects merge |
| 3 | Add `m.relates_to` to such a message | ✅ via extra content | ✅ | Adapter | **[VERIFIED]** FFI strips the typed relation, so `m.relates_to` comes from extra content; the crypto layer lifts it into the cleartext wrapper (`outbound.rs`). End to end: **[VERIFIED 2026-12-02, IMV-2]** (`InteropTests.interactiveRelations`: `/relations` lists the notify-update, clear and encrypted, and its echo stays one row) |
| 4 | Read metadata of received events | ✅ | ✅ | Adapter | **[VERIFIED]** `lazyProvider.latestJson()` ("full raw JSON … of the latest version … `None` for local echoes"), `debugInfo().originalJson` |
| 5 | Raw JSON of encrypted events is decrypted | ✅ | ✅ | SDK | `original_json` drives `latest_json`; it holds the *decrypted* event, also after a restart: **[VERIFIED 2026-12-02, IMV-1]** (`InteropTests.interactiveRootsAfterRestart`); an own event confirmed by the server has no JSON until its synced copy arrives. **[VERIFIED]** `Room.subscribeToMessageLikeEvents` delivers raw content "decrypted if it was encrypted" (Halo's search index relies on it) |
| 6 | `m.room.message` with standard msgtype in the Timeline | ✅ | ✅ | SDK | **[VERIFIED]** `default_event_filter` keeps it (`controller/mod.rs` l.288ff) |
| 7 | Custom **msgtype** in the Timeline | ❌ | ✅ | Patch | **[VERIFIED]** `default_event_filter` rejects other msgtypes; Halo saw it live (M20-19, GA-31). Past the filter the UI handler builds a message item (`TimelineItemContent::message(msg.msgtype, …)`) → FFI `MessageType.other(msgtype:body:)` |
| 8 | Custom **event type** in the Timeline | ❌ | ✅ | Patch | **[VERIFIED]** `default_event_filter` ends `_ => false`; FFI `TimelineFilter.all` = builder default, `.eventFilter` is AND-ed with it (`ffi room/mod.rs` l.263–291), so `anyCustomMessageLikeEvent` can never include one. `TimelineBuilder::event_filter` (UI, public) *replaces* the default; past it the handler adds `MsgLikeKind::Other` (`event_handler.rs` l.523) → FFI `MsgLikeKind.other(eventType:)` with `MessageLikeEventType.custom` |
| 9 | Queue a **custom event type** (local echo, retry, survives kill) | ❌ (`Room.sendRaw` bypasses the queue) | ✅ | Patch | **[VERIFIED]** `RoomSendQueue::send_raw(content, event_type)` is public in `matrix-sdk`; no FFI exposes it. FFI `Room.sendRaw` encrypts but has no queue (R-21). Local echo item for a raw custom event: **[ASSUMPTION V-SDKPATCH-2]** |
| 10 | Custom event types outside the Timeline | ⚠️ live only | ⚠️ live only | SDK | **[VERIFIED]** `Room.subscribeToMessageLikeEvents` — decrypted, sync only, no pagination. Used later for the cross-room index only |
| 11 | Local echo of `m.room.message` roots | ✅ (body only) | ✅ (body only) | SDK + App | **[VERIFIED]** local echoes have no `latestJson()`; typed local content drops extra fields; `SendHandle` exposes no transaction ID |
| 12 | Send / failure states, retry, abort, "send anyway" | ✅ | ✅ | SDK (reused) | **[VERIFIED]** `EventSendState` → `SendState`/`SendFailure`, `retrySend`, `abortSend`, `SendHandleStore` |
| 13 | Associate updates with a root | ✅ | ✅ | Adapter + App | `m.reference` in raw JSON (rows 3/4); typed content surfaces only replies/threads |
| 14 | Fetch a root's related events with payloads | ❌ | ❌ | — | **[VERIFIED]** `loadOrFetchEventWithRelations` returns typed `TimelineEvent` content, no raw JSON, no custom case. Not needed (§3.3) |
| 15 | Reconstruct state after restart | ✅ | ✅ | SDK + App | Timeline items come back from the event cache; state recomputed (§3.3) |
| 16 | Duplicate / out-of-order events | ✅ | ✅ | App | SDK de-duplicates items; Halo de-duplicates `op_id`, orders by `(origin_server_ts, event_id)` ([PROTOCOL](PROTOCOL.md) §6) |
| 17 | Encrypted rooms | ✅ | ✅ | SDK | Same queue/decryption; the send queue encrypts raw custom events too (**[ASSUMPTION V-SDKPATCH-2]**) |
| 18 | Redactions | ✅ | ✅ | SDK + App | **[VERIFIED]** redaction clears `original_json` and makes the item `.redacted`; recomputation drops it |
| 19 | Edits of a root by another client | ✅ handled | ✅ handled | App | Payload read from `debugInfo().originalJson` when the latest JSON is an edit |
| 20 | Cross-device sync | ✅ | ✅ | SDK | State is a function of room events |
| 21 | Mentions (task assignment) | ✅ | ✅ | SDK | **[VERIFIED]** `withMentions(mentions:)` |
| 22 | Notifications (NSE) | ✅ | ✅ | SDK (reused) | **[VERIFIED]** `MatrixNotificationPort` shows `roomMessage` bodies; any other type → `.suppressed` |
| 23 | Room-list preview | roots and updates both | roots only | SDK | **[VERIFIED]** latest event accepts `RoomMessage` (not `m.replace`); custom types are "not suitable" (`latest_event/builder.rs`) |
| 24 | Unread counting | updates count | roots only | SDK | **[VERIFIED]** `marks_as_unread` counts `RoomMessage`, `RoomEncrypted` (UTD), polls, stickers — not custom types |
| 25 | Native polls | ✅ in Halo | ✅ | SDK (reused) | **[VERIFIED]** `createPoll`, `sendPollResponse`, `endPoll`, `MsgLikeKind.poll`, `PollCardView` (M20-4) |

## 3. Limitations and how the design answers them

### 3.1 Custom types are blocked in the bindings, not in the SDK (rows 7–9)
The prebuilt FFI can neither show nor queue custom event types. Everything below the bindings already can. The patch
(ADR-0027) therefore adds, in `bindings/matrix-sdk-ffi` only: a `TimelineFilter::IncludeCustom` that keeps
`default_event_filter` and also admits listed custom event types and msgtypes, and a queued raw send over
`RoomSendQueue::send_raw`. Upstream #7512 covers custom msgtypes only; nothing upstream covers the queued raw send.

What Halo uses it for ([PROTOCOL](PROTOCOL.md) §3):
- **Updates** become `one.mbm.halo.interactive.update` events: not unread, no preview change, invisible to other clients.
- **Roots stay `m.room.message` / `m.text`**, not a custom msgtype: Element X runs the same SDK and would drop a custom
  msgtype, so its users would never see the message.
- The msgtype half of the filter closes GA-31/M20-19 (other clients' unknown msgtypes show their fallback text).

Alternatives considered for update transport:

| Alternative | Why not |
|---|---|
| `m.notice` + `m.reference` on the prebuilt FFI | Works, but each update marks the chat unread for others and becomes its preview (rows 23/24). Kept as the contingency if V-SDKPATCH-1/2 fail |
| Custom msgtype for updates | Same unread/preview cost as notices, plus Element X drops it |
| `Room.sendRaw` without a queue | No local echo, retry or offline survival (R-21) |
| Reactions with extra content | Receivers see only the key; in encrypted rooms the key is cleartext metadata; other clients show odd chips |
| Edits (`m.replace`) | Only the original sender's edits apply; FFI `edit` can't carry extra fields |
| Room state events | Room-wide, power-level-gated, wrong granularity |
| Fork of SDK crates / Halo-owned FFI (ADR-0003) | Not needed: the change is in the bindings |

### 3.2 Local echo (row 11, row 9)
Roots: the local echo shows the fallback body; the sender's client pairs it with the payload it just sent (in memory) to
draw the card in its sending style ([ARCHITECTURE](ARCHITECTURE.md) §6.4). Updates: whether a raw custom event gets a
local echo *item* is V-SDKPATCH-2; either way the coordinator keeps the op pending (by `op_id`) until its remote event
appears, and shows failures from the send state of the local item or, if none exists, from
`subscribeToSendQueueStatus`.

### 3.3 State from the Timeline, not from relation fetches (row 14)
State is computed from Timeline items. In a live timeline items are contiguous from the newest event back and updates are
newer than their root, so a loaded root has all its updates loaded (**[ASSUMPTION IMV-6]**, verified 2026-12-02 by `interactiveListConvergesAfterAGap`, including after a limited-sync
gap). Focused timelines can miss later updates; the card says so ([ARCHITECTURE](ARCHITECTURE.md) §6.3).

### 3.4 Notifications in encrypted rooms (rows 22–24)
With custom-type updates, unencrypted rooms get no push (no default push rule matches a custom type) and no unread count.
In encrypted rooms the server only sees `m.room.encrypted`, so `.m.rule.encrypted` still pushes and wakes the NSE, which
fetches the event and suppresses it; without the filtering entitlement (V-PUSH-3) the suppression becomes a passive
placeholder notification. The SDK's own counts stay correct (row 24).

### 3.5 Raw-JSON reads cost an FFI call per item (row 4)
Read `latestJson()` only for remote `m.text`/`m.notice` items and for custom-type items whose type is
`one.mbm.halo.interactive.update`; check `contains("one.mbm.halo.interactive")` before decoding; cache by event ID.
Budget: **[ASSUMPTION IMV-4]**.

## 4. API inventory

| API | Status | Use |
|---|---|---|
| `Timeline.sendWithExtraContent(msg:extraContentJson:)` | in prebuilt | Roots, and notify-updates (assignment) |
| `messageEventContentNew(msgtype:)`, `withMentions(mentions:)` | in prebuilt | Standard part of roots |
| `LazyTimelineItemProvider.latestJson()`, `.debugInfo().originalJson` | in prebuilt | Read payloads |
| `Timeline.retrySend`, `abortSend`, `redactEvent`; `subscribeToSendQueueStatus` | in prebuilt | Failures and deletion |
| `Timeline.createPoll`, `sendPollResponse`, `endPoll` | in prebuilt | Polls |
| `TimelineFilter.includeCustom(msgtypes:eventTypes:allUnknownMsgtypes:)` | **patch** | Open timelines that show update events (and unknown msgtypes) |
| `Timeline.sendRawQueued(eventType:contentJson:) -> SendHandle` | **patch** | Send update events through the queue |
| `Room.subscribeToMessageLikeEvents` | in prebuilt | Cross-room index live lane (IM-7) |

Not used: `Room.sendRaw` (no queue), `toggleReactionWithExtraContent`, `Timeline.edit` on interactive events,
`Room.sendStickyDelayedEvent` (MSC4354). Final FFI names are settled in the patch review (IM-0b).
