# Interactive Messages — Architecture

> Status: proposal for review (2026-12-01; revised after D152 / [ADR-0027](../adr/0027-patched-sdk-ffi-build.md)) · Protocol:
> [PROTOCOL](PROTOCOL.md) · [EFFECTS_ENGINE](EFFECTS_ENGINE.md) · Evidence: [SDK_CAPABILITY_AUDIT](SDK_CAPABILITY_AUDIT.md) · Binding rules: [AGENTS.md](../../AGENTS.md)
> §4, §8, §9, §17; [MODULE_BOUNDARIES](../architecture/MODULE_BOUNDARIES.md).

## 1. Summary
Interactive Messages are **timeline messages with a typed payload, plus silent update events**. They reuse Halo's whole
messaging path — send queue, local echo, E2EE, sync, the SDK's event cache, the timeline diff pipeline, read state, NSE,
search — and add:

1. **SDK (bindings patch, ADR-0027):** a timeline filter that also shows `one.mbm.halo.interactive.update` events, and a
   queued raw send for them. No SDK crate changes.
2. **Adapter:** open timelines with that filter; read the `one.mbm.halo.interactive` object and `m.relates_to` from raw JSON;
   send roots with `sendWithExtraContent` and updates with the queued raw send.
3. **Domain:** a pure, Linux-tested protocol layer: envelope codec, kind registry, a generic reducer and one module per kind.
4. **Application:** one coordinator that turns user intents into events.
5. **Feature:** cards in timeline rows, hidden update items, a composer entry point and an effects overlay.

No new dependency, no new Halo persistence before IM-7, no new Swift module until a second screen needs the cards.

## 2. Where it sits

```mermaid
flowchart TB
  subgraph Feature["FeatureTimeline (SwiftUI + @Observable VM)"]
    Cards["Card views<br/>Dice · Effect · List · Ledger"]
    Effects["EffectsOverlay (GlobalEffectsEngine)"]
    Composer["Interactive composer entry"]
    VM["TimelineViewModel<br/>+ InteractiveTimelineState per snapshot<br/>(update items hidden)"]
  end
  subgraph App["HaloApplication"]
    Coord["InteractiveMessageCoordinator<br/>(InteractiveMessageSender)"]
    TC["TimelineCoordinator (existing)"]
  end
  subgraph Domain["HaloDomain/Interactive (pure, Linux)"]
    Env["InteractiveEnvelope · InteractiveCodec"]
    Reg["InteractiveRegistry (resolver)"]
    Red["InteractiveReducer"]
    Mods["DiceModule · EffectModule · ListModule · LedgerModule"]
    Port["TimelineSession.sendInteractive (port)"]
  end
  subgraph Adapter["HaloMatrixAdapter"]
    Open["MatrixTimelinePort.open<br/>(filter: includeCustom)"]
    Map["TimelineMapper + InteractiveEventExtractor"]
    Send["MatrixTimelinePort.sendInteractive"]
  end
  SDK[("MatrixRustSDK<br/>built from b93751e + ADR-0027 patch")]
  VM --> TC
  VM --> Red
  Composer --> Coord
  Coord --> Env
  Coord --> Port
  Red --> Reg --> Mods
  Port -. implemented by .- Send
  Send -->|"roots: sendWithExtraContent<br/>updates: sendRawQueued"| SDK
  Open --> SDK
  SDK -->|TimelineDiff + latestJson| Map --> TC
  Cards --> VM
  Effects --> VM
```

Boundaries are unchanged: only the adapter imports `MatrixRustSDK`; payloads cross the port as `Data` inside domain values;
Feature depends on Application/Domain/DesignSystem only. The patched SDK is a build input, invisible above the adapter.

## 3. Components and responsibilities

The brief's names map to fewer, smaller types. "Engine" means a pure module in `HaloDomain`, not a service.

| Brief name | Halo type (location) | Responsibility | Why this shape |
|---|---|---|---|
| InteractiveMessage | `InteractiveEnvelope` (HaloDomain/Interactive) | `kind`, `v`, `op`, `opID`, `data: Data`, `relatesTo: EventID?`, `role` (root / update / notify-update); attached to `TimelineEvent` as `interactive` | A `Sendable`, `Equatable` value; raw `data` keeps the domain free of a JSON type until a module decodes it |
| InteractiveMessageProtocol | `InteractiveCodec` (HaloDomain) | Encode/decode the namespaced object, limits, version check | One place for [PROTOCOL](PROTOCOL.md) §4/§9; `JSONDecoder` works on Linux |
| InteractiveMessageResolver + Registry | `InteractiveRegistry` (HaloDomain) | `kind` → module; unknown kind / newer `v` → fallback | A separate resolver would be a one-line wrapper |
| InteractiveMessageStateReducer | `InteractiveReducer` (HaloDomain) | PROTOCOL §6: collect, drop, de-duplicate, order, fold | Shared by every mutable kind |
| PlayEngine | `DiceModule` | Validate and roll (injected RNG), fallback text | Immutable |
| Lucky Wheel (D197) | `WheelModule` + `HaloSHA256` (HaloDomain); `LuckyWheelView`, `LuckyWheelMotion`, `LuckyWheelFeedback` (HaloDesignSystem); `WheelCardView` (inline-expandable), `WheelComposer` (FeatureTimeline) | Root validation, spin fold with per-person limits, the event-ID draw (PROTOCOL §11); the wheel's drawing, easing and sound | Results come from server-assigned event IDs, not a client RNG |
| ExpressEngine | `EffectModule` | Effect names, fallback text | Immutable |
| TodoEngine | `ListModule` | Root decode, op fold, permissions | Checklist, todo and assignment share one list model |
| SpendEngine | `LedgerModule` | Splits (deterministic remainder cents), balances, fewest-transfer settle-up, voids | Pure integer math |
| InteractiveMessageSender | `InteractiveMessageCoordinator` (HaloApplication) | Intent → envelope, `op_id`, fallback, mentions → `TimelineSession.sendInteractive`; permission pre-check; tracks own pending roots and ops | Same pattern as `ForwardCoordinator` |
| InteractiveMessageEventAdapter | `InteractiveEventExtractor` (adapter, internal) + `MatrixTimelinePort` changes | Timeline filter; read `latestJson`/`originalJson` (cached by event ID); send through the right SDK call | All FFI knowledge stays in the adapter (AGENTS §4.3) |
| (state per room) | `InteractiveTimelineState` (HaloDomain) | Per snapshot: root event ID → object state; which items are updates | Same approach as `BotTaskTracker`: recomputed, never stale |
| GlobalEffectsEngine | Halo Effects Engine ([EFFECTS_ENGINE](EFFECTS_ENGINE.md), D158): `EffectCatalog`/`EffectResolver` (HaloDomain), `EffectPlaybackCoordinator` + `EffectsOverlay` (FeatureTimeline), `EffectPlayer`/`EffectRegistry` and its renderer, audio and haptics (HaloDesignSystem) | When an effect plays (D157) and the same show on every client | Presentation and its policy only |
| Persistence integration | none before IM-7; then `InteractiveIndexStore` (HaloPersistence) | Cross-room Activity index, derived and rebuildable | Not needed until a cross-room screen exists |

`InteractiveModule` (HaloDomain), sketch for review:
```swift
public protocol InteractiveModule: Sendable {
    associatedtype Root: Sendable & Equatable
    associatedtype State: Sendable & Equatable
    static var kind: InteractiveKind { get }
    static var version: Int { get }
    static func decodeRoot(_ data: Data) throws(InteractiveError) -> Root
    /// Pure fold over de-duplicated, ordered, permission-checked ops (PROTOCOL §6).
    static func reduce(_ root: Root, creator: UserID, ops: [InteractiveOp]) -> State
}
```

## 4. Send path

```mermaid
sequenceDiagram
  participant V as Card / Composer (Feature)
  participant C as InteractiveMessageCoordinator
  participant A as MatrixTimelinePort (adapter)
  participant Q as SDK send queue
  V->>C: check(item "Milk", list $root)
  C->>C: permission pre-check, op_id = UUID, mark op pending
  C->>A: sendInteractive(OutgoingInteractive{role: update, relatesTo: $root, payload})
  A->>Q: timeline.sendRawQueued("one.mbm.halo.interactive.update", {"m.relates_to":…, "one.mbm.halo.interactive":…})
  Note over Q: encrypts in encrypted rooms, retries, survives app kill (V-SDKPATCH-2)
  Q-->>A: SendHandle; remote echo later arrives as a timeline item
  V->>C: create list "Groceries"
  C->>A: sendInteractive(OutgoingInteractive{role: root, body, payload})
  A->>Q: timeline.sendWithExtraContent(msg: text(body).withMentions([]), extra: {"one.mbm.halo.interactive":…})
```

`OutgoingInteractive` (HaloDomain): `role`, `body` (roots and notify-updates), optional `formattedBody`, `mentions`,
`relatesTo: EventID?`, `payload: Data`. One new port method, `sendInteractive(_:) async throws(HaloError)`, with a default
`throw .unsupported` in the protocol extension (like `votePoll`). Port change → contract test first, fake updated (AGENTS §12).
Failures reuse `SendState.failed`, `SendFailure` ("send anyway"), `retrySend`/`abortSend`.

## 5. Receive path

```mermaid
sequenceDiagram
  participant S as SDK Timeline (includeCustom filter)
  participant M as TimelineMapper
  participant X as InteractiveEventExtractor
  participant T as TimelineCoordinator
  participant VM as TimelineViewModel
  participant R as InteractiveReducer + modules
  S->>M: [TimelineDiff]
  M->>X: remote text/notice item, or MsgLikeKind.other(custom "one.mbm.halo.interactive.update")?
  X->>X: cache hit by event ID? else latestJson() → contains key? → decode
  X-->>M: InteractiveEnvelope? (+ relatesTo)
  M-->>T: HaloDomain.TimelineDiff (TimelineEvent.interactive set; update items get kind .interactiveUpdate)
  T-->>VM: snapshot
  VM->>R: InteractiveTimelineState(items)
  R-->>VM: state per root
  VM->>VM: buildRows: roots → card rows; update items → no row
```

Timelines are opened with `timelineWithConfiguration(filter: .includeCustom(eventTypes: ["one.mbm.halo.interactive.update"],
…))` and the same focus, read-receipt tracking and date dividers as today's `room.timeline()` (checked in IM-0b). Thread and
focused timelines get the same filter. With `allUnknownMsgtypes` on, the same change closes GA-31 (M20-19).

**Hidden items:** update items are in the SDK timeline but produce no row. `buildRows` and the passes that zip rows with
items (`groupingRuns`, `collapsingStateRuns`) must drop them from both lists together. Read receipts already cover a trailing
hidden event by targeting `latestEventID()` (`TimelineViewModel`, R-06).

## 6. State
### 6.1 Per-snapshot computation
`TimelineViewModel.apply(_:)` already recomputes `botState` from `snapshot.items`; `InteractiveTimelineState` is computed
next to it. Linear in loaded items; rows of roots whose state didn't change keep their cached row (the P-5 row
fingerprint gains the root's state hash).

### 6.2 Restart and devices
No Halo storage: after a restart the SDK's event cache gives back the items (updates included, since the filter admits
them); the state is the same function of the same events on every device and for every member.

### 6.3 Partial windows
- **Live timeline:** a loaded root has all its updates loaded (IMV-6).
- **Focused timeline** (search hit, pin, reply jump): later updates may be missing; the card says "May be out of date — open
  in chat", actions disabled, until the window reaches the live end.
- **Updates without their root loaded:** nothing to show (they are hidden).

### 6.4 Pending sends
- **Roots:** the local echo shows the fallback body (no payload, [audit](SDK_CAPABILITY_AUDIT.md) row 11). The coordinator
  remembers each own root's payload in memory keyed by `(room, body)`; the view model pairs it with the newest own
  `.sending` echo of that body and draws the card in its sending style. After an app kill mid-send, the echo shows its
  fallback text with "Sending…" until confirmed.
- **Updates:** the coordinator applies own ops optimistically *as pending* (the item shows a spinner, not a final tick) until
  the remote update item arrives; a failure shows on the card with Retry/Discard. The failure signal is the local echo
  item's send state if the patched queue produces one, otherwise `subscribeToSendQueueStatus` (V-SDKPATCH-2). After an app
  kill the queue still sends the op; the pending mark is gone until it lands (honest: the card shows the confirmed state).

## 7. Presentation
- **Rows:** `TimelineRow` gains `interactive: InteractiveCard?` for roots. Updates have no rows; the card shows the latest
  change ("Ann ✓ Milk · 2 min"). Notify-updates (assignment) are normal visible messages. Copy/multi-select copy the
  fallback text; forwarding is off for interactive roots in v1 (like polls).
- **Cards** live in `FeatureTimeline` next to `PollCardView` (precedent), using `HaloDesignSystem` tokens; no logic in views.
- **Effects:** played by the Halo Effects Engine ([EFFECTS_ENGINE](EFFECTS_ENGINE.md)): once per device, on live arrival
  (under 2 minutes old) or the first time the card is seen within 24 h (D157); Reduce Motion shows the card only; M21-3
  motion rules apply.
- **Composer:** one entry point opening a sheet grouped Play · Express · Organize · Manage · Polls; Polls opens the existing
  poll composer (D100). Placement: IMQ-4.
- **Accessibility:** every card has a text equivalent and VoiceOver actions for its controls.

## 8. Reuse (what is not rebuilt)

| Existing piece | Reused for |
|---|---|
| SDK send queue (`send`, `sendWithExtraContent`, patched `sendRawQueued`) | Persistence of unsent events, retry, abort, E2EE, ordering |
| `TimelineMapper.sendState`/`failure`, `SendHandleStore`, `retrySend`/`abortSend`/`sendAnyway` | Send and failure states (AC-SEC-2) |
| `TimelineCoordinator`, `TimelineDiffCoalescer`, `ListDiff` | Event ingestion and diffs |
| SDK event cache, `paginateBackwards`/`paginateForwards`, `openFocused` | Persistence and reconstruction |
| `delete(event:)`, `redactionPermissions()` | Deleting interactive messages |
| `PollCardView`, `createPoll`/`votePoll`/`endPoll` | Polls, unchanged |
| `TimelineReadTracker` (trailing hidden events), `ReadStatePolicy` | Read state; updates don't count (audit row 24) |
| NSE (`MatrixNotificationPort`) | Roots notify from their body; updates fall into `.suppressed` |
| Search index (ADR-0024) | Finding roots by their text; later the cross-room index's lanes |
| `BotTaskTracker` pattern | `InteractiveTimelineState` |

## 9. Gaps (what is new)
1. The SDK patch and building the SDK from source (ADR-0027, IM-0b).
2. Opening timelines with the custom filter; reading raw JSON of items (no Halo code does either today).
3. A port method for interactive sends; a domain protocol layer with four modules.
4. Card rows, hidden update items, an effects overlay, a composer entry point.
5. Later: a derived cross-room index (IM-7); optionally **owner snapshots** — the creator's client edits the root's fallback
   text so other clients see current state (needs an edit carrying extra fields; revisit after IM-5).

## 10. Replacing bot cards
The founder decided (2026-12-01, planning conversation) that Interactive Messages **replace bot cards**. Today's bot cards
(ADR-0012, D18–D23) parse a bot's HTML, map taps to 👍 reactions and keep a `bot_task` index for Bot Activity. Under this design:

- The bot (evan1ee/matrix-bot, founder-owned) sends `organize.list` roots and update events; its own updates are the
  confirmation. For a bot-created list, other members' ops are *requests* shown "Waiting for bot…" until the bot's op
  arrives — today's honest-UI state machine (BOT_MESSAGES §6) carried over.
- Old history keeps rendering: the legacy parsers become a read-only "legacy bot card" registry entry until a cutoff; then
  `TimelineBotTaskModel`, `BotActionCoordinator`, `BotTaskTracker`, the bot allowlist (D120) and the `bot_task`/`bot_action`
  tables retire (append-only migrations drop them). Layer 1 HTML rendering (`HTMLText`, `RichTextParser`) stays.
- Bot Activity becomes a cross-room Activity view over the IM-7 index.

This **changes accepted decisions** D18, D21, D22 and the AGENTS §17 ban on "new bot APIs", so it needs a superseding ADR
approved by the founder before IM-7 (IMQ-3). Nothing earlier depends on it.

## 11. Budgets
- Messages without the key cost one string `contains` per new remote text/notice item (IMV-4).
- State recomputation keeps room-open p95 within today's iPhone 16 budget (TEST_STRATEGY §7), measured in IM-1.
- The patched SDK matches the prebuilt one on every existing check (V-SDKPATCH-3).
- Effects: one at a time, ≤ 3 s, GPU-light (Canvas/`TimelineView`), none with Reduce Motion or in the background.
