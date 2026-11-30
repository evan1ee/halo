# Sync Engine

Halo does not implement Matrix sync protocol parsing; since **[DECISION D74]** it orchestrates the SDK's classic `/sync`
loop (`Client.syncOnceV2`, `slidingSyncVersionBuilder(.none)`) instead of sliding sync (`SyncService`, MSC4186), so that
every room carries real server notification/highlight counts alongside the SDK's own counts (`V-RS-7`, D73/D74).

## 1. States

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Connecting: SyncPort.start(), first request in flight
  Connecting --> Running: syncOnceV2 succeeds
  Connecting --> Unreachable: retryable error / timeout / SDK generic error
  Running --> Unreachable: retryable error (exponential backoff 1 s … 60 s)
  Unreachable --> Connecting: retry request starts
  Running --> Offline: NWPathMonitor reports no path
  Offline --> Connecting: path returns (loop woken)
  Running --> Failed: non-retryable non-auth error
  Failed --> Starting: SyncCoordinator backoff (1 s … 60 s)
  Running --> Stopped: background / logout / M_UNKNOWN_TOKEN (R-10)
  Stopped --> Idle
```

- The first request, and the first after a failure, use `timeoutMs: 0` (immediate catch-up, and an immediate answer that the server is back); subsequent requests use a 12 s long poll (`SyncEnergyPolicy.normalLongPollMilliseconds`, keeping 3 s headroom below the 15 s request timeout for GA-29).
- **Energy and wake-ups (M19-7, NFR-15):** `SyncEnergyPolicy` adapts the sync loop and background work to `DeviceConditions`:
  - Under Low Power Mode (`lowPower`) or thermal stress (`.serious`/`.critical`), empty long-poll responses rest interruptibly (`15 s` / `25 s`) before polling again, retry backoff stretches (`3 s` / `5 s` → `120 s`), `BGAppRefreshTask` stretches (`45 min` / `60 min` vs `15 min`), and non-essential auxiliary work (speculative room-timeline warming, periodic read-state auditor) pauses; incoming room changes continue polling without delay.
  - When `NWPathMonitor` reports no network path (`offline`), the loop sleeps interruptibly instead of spinning HTTP retries and wakes immediately when connectivity returns.
  - Empty idle long-poll responses (after catch-up, with no changed rooms, membership changes, pending receipt confirmations, or background sync waiters) skip the 1,000-room FFI scan/diff in `MatrixRoomListPort` and skip redundant read-state re-evaluation/widget writes in `ReadStateCoordinator`.
  - Resolved receipt event timestamps are cached in a derived, rebuildable `EventTimeCache` (`halo-event-times.json`, excluded from backup and erased on sign-out) so relaunches make zero repeat `GET /event` calls for unread rooms (GA-28).
- Recoverable errors (and the SDK's generic unreachable-host error) report `.unreachable` and back off in-loop (1 s → 60 s normal, 3–5 s → 120 s under Low Power / thermal stress); upon recovery, send queues are re-enabled (`enableAllSendQueues(enable: true)`). The loop reports `.connecting` before the first request and before each retry, and `.offline` only for a missing network path. A loop that was stopped or belongs to an older session (`sessionGeneration`) reports nothing.
- Auth errors (`M_UNKNOWN_TOKEN`, hard or soft logout) stop sync immediately and emit `.loggedOut` / `.softLoggedOut` via `ClientDelegate` and `runSync` (R-10), so `SyncCoordinator` never retries a revoked session.

## 1a. Connection lifecycle and presentation (D135)

What happens from launch to a live connection, and what the user sees at each step:

| Step | Where | Raw `SyncStatus` | Presented `ConnectionState` | Banner |
|---|---|---|---|---|
| App launch, before a session is known | `AppRoot.begin` → `SyncCoordinator.begin` | `idle` | `initializing` | none |
| Session restore (no server discovery, D103) | `SessionCoordinator` → `.ready` | `idle` | `initializing` | none |
| SDK client ready, loop starting (search gate ≤ 1.5 s, M19-11) | `SyncCoordinator.reconcile` → `SyncPort.start` | `idle` | `initializing` | none |
| Initial catch-up request (`timeoutMs: 0`) in flight | `MatrixSessionPort.runSync` | `connecting` | `connecting` | none |
| First response | `runSync` | `running` | `connected` | none |
| One request fails, retry pending or in flight | `runSync` | `unreachable` → `connecting` | unchanged for 4 s, then `reconnecting` | none, then "Reconnecting…" |
| Two or more failures over 4 s, path present | `runSync` | `unreachable` | `offline(.serverUnreachable)` | "Can't reach the server — retrying" |
| No network path (`NWPathMonitor`) for 4 s | `DeviceConditions` → `runSync` | `offline` | `offline(.noNetwork)` | "Offline — waiting for network" |
| Path returns | `conditionsChanged` wakes the loop | `connecting` | `reconnecting` | "Reconnecting…" |
| Any successful response | `runSync` | `running` | `connected` | dismissed at once |
| Background, sign-out, account switch | `SyncCoordinator` stop / session not ready | `stopped` | `initializing` | none |

Rules (`ConnectionStateMachine`, HaloDomain, pure; `SyncCoordinator` owns the only instance):
- Matrix connectivity comes from the sync loop's own results; `NWPathMonitor` only says whether there is a path at all. No state is inferred from a timer alone: the 4 s grace (`ConnectionStateMachine.grace`) only delays presenting trouble the loop has reported.
- `initializing` and `connecting` are never shown as offline; a single failure whose retry is still running shows "Reconnecting…", never "Offline".
- The grace runs from the first trouble since the last success; a success, a stop or a session change ends it (an epoch drops a stale grace).
- Reports that arrive while the coordinator isn't running a loop (background, no ready session) are ignored; `MatrixSessionPort` drops reports of a cancelled loop or an older session generation. A session that stops being ready resets the state to `initializing`, so one account's state never reaches the next.
- `offline(.serverUnreachable)` stays until a success (no flicker between backoff attempts); `offline(.noNetwork)` turns into `reconnecting` when the path returns and a request starts.
- Only the chat list shows the banner (ROOM_LIST FR-7). Message search pauses on the device path itself (`SearchIndexPolicy`); that is a search status, not a connection banner.

**Root cause of the launch "Offline" (founder, 2026-11-30):** the loop reported `.offline` for every retryable failure and nothing when the retry began; `SyncCoordinator` started a 4 s timer at the first `.offline` and then showed Offline even while the retry, a full catch-up that takes seconds on a real account, was running and receiving. One dropped or timed-out launch request was enough. A no-path and an unreachable server were also reported alike.

## 2. SyncCoordinator rules
1. `scenePhase == .active` → `start()`; `.background` → flush receipt outbox → `stop()`.
2. Entering `.running` → each sync response publishes changed room IDs (`SyncChange`) and post-sync present room IDs (`RoomListUpdate.synced`, in order with the list, R-04) so `ReadStateCoordinator` drops stale carry-over and reconciles; `ReadReceiptCoordinator` flushes queued receipts.
3. Expose `SyncStatus` (`.idle`, `.running`, `.offline`, `.failed`, `.stopped`) to the UI.
4. BG refresh and silent pushes (`BackgroundRefresh`, D118): one bounded `/sync` pass, then the evaluation is written ([../architecture/BACKGROUND_EXECUTION.md](../architecture/BACKGROUND_EXECUTION.md)).
5. The NSE never starts sync.

**In code:** `MatrixSessionPort.runSync` + `MatrixSyncPort` implement the classic sync loop; `SyncCoordinator` (HaloApplication) enforces rules 1–2 and restart backoff while `SessionCoordinator` is `.ready`.

**Start (M19-11):** each start of a sync (loop or background pass) first waits until message search listens, at most 1.5 s (`SearchStartGate`); what it would miss is read from the server later.

## 3. Offline behaviour
- Cached rooms and timelines are readable (SDK SQLite stores + event cache).
- Sends go to the SDK send queue (persists across restarts and re-enables on reconnect, verified by `offlineSend`); receipts go to Halo's durable GRDB outbox (`read_intent`).
- UI shows the offline status; nothing pretends to be delivered.

## 4. Recovery from missed events, reconnects and multi-device updates
| Situation | Handling |
|---|---|
| Long offline / limited timeline | SDK back-fills when a timeline is opened; read state relies on server + SDK counts (E2/E3) and doesn't require full history |
| Reconnect | Classic `/sync` delivers changed rooms + counts; `ReadStateCoordinator` reconciles all rooms and prunes superseded records |
| Read on another device | Server counts fall to 0 → E2 → clear + badge |
| Push rules / modes changed elsewhere | Account-data update in `/sync` → re-evaluate |
| Token refresh | `RefreshDelegate` persists new tokens immediately (shared Keychain in NSE + `SessionCoordinator` in app, R-11) |
| Remote sign-out | `ClientDelegate.didReceiveAuthError` + `runSync` stop sync and transition session out of `.ready` (R-10) |

## 5. Sync filter limitation
The pinned SDK FFI `SyncSettingsV2` exposes only `timeoutMs` and `fullState` (no filter / `lazy_load_members` parameter; tracked as R-18 in [../CODEBASE_REVIEW.md](../CODEBASE_REVIEW.md)). Because classic sync delivers full room state without sliding-sync `required_state` limits, `m.room.image_pack` state is readable through the SDK (verified by `AdapterContractTests.stickers`). The cost on large accounts is measured on fixtures (V-SCALE-1, TEST_STRATEGY §7): 9 MB and 11.8 s for 1,000 rooms without the search index; the index is the larger part (Q-SEARCH-INDEX, gate G-SCALE).
