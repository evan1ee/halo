# System Design

## 1. Processes

| Process | Runs | Owns | Never does |
|---|---|---|---|
| `Halo` app | Foreground, short background windows | The `SyncService`, UI, receipt sending, outbox flush, reconciliation | Run sync while suspended |
| `HaloNotificationService` (NSE) | One process per push (iOS may reuse it), short-lived | Fetch + decrypt one event via `NotificationClient`, update notification records, compute the badge | Start `SyncService`, load timelines, send receipts |
| Share extension (P2) | On demand | Compose and enqueue | — |

Both processes open the **same** SDK session (same `session_paths`) with
`CrossProcessLockConfig.MultiProcess { holderName }` **[VERIFIED F-FFI-10]**, and the same `halo.sqlite`
(GRDB `DatabasePool`, WAL) — see [../data/PERSISTENCE.md](../data/PERSISTENCE.md) §4.

## 2. Runtime components (app process)

```mermaid
flowchart TB
  subgraph Root["Composition root (Halo app target)"]
    Container["AppContainer"]
  end
  subgraph AppLayer["HaloApplication"]
    Session["SessionCoordinator"]
    Sync["SyncCoordinator"]
    Read["ReadStateCoordinator"]
    Outbox["ReceiptOutboxProcessor"]
    Notif["NotificationCoordinator"]
    Stick["StickerLibrary"]
    BotIdx["BotTaskIndexer (P2)"]
  end
  subgraph Domain["HaloDomain"]
    Policy["ReadStatePolicy (pure)"]
    Badge["BadgeCalculator (pure)"]
    Ports["Ports (protocols)"]
  end
  subgraph Adapters
    MX["HaloMatrixAdapter"]
    DB["HaloPersistence"]
    PF["HaloPlatform"]
  end
  Container --> Session & Sync & Read & Notif
  Session --> Ports
  Sync --> Ports
  Read --> Policy & Badge & Ports
  Outbox --> Ports
  Notif --> Badge & Ports
  MX -. implements .-> Ports
  DB -. implements .-> Ports
  PF -. implements .-> Ports
```

| Component | Responsibility |
|---|---|
| `AppContainer` | Builds adapters and coordinators once per signed-in account; injects them into feature view models |
| `SessionCoordinator` | Login, restore, logout, soft logout; owns the adapter's client lifecycle |
| `SyncCoordinator` | Starts/stops the sync loop on scene-phase and session changes, exposes the raw `SyncStatus` and the presented `ConnectionState` (the only source of the connection banner, D135; [../matrix/SYNC_ENGINE.md](../matrix/SYNC_ENGINE.md) §1a), triggers reconciliation on (re)connect |
| `ReadStateCoordinator` | Combines room snapshots + local read intents → `RoomReadState` via `ReadStatePolicy`; publishes attention; triggers badge updates and notification clearing |
| `ReceiptOutboxProcessor` | Durable, ordered, retrying sending of receipts and fully-read markers |
| `NotificationCoordinator` | Pusher registration, clearing delivered notifications, setting the badge |
| `StickerLibrary` | Pack discovery, favourites, recents, sending |
| `BotTaskIndexer` (P2) | Derives the task→event index and activity items from bot messages |

## 3. Lifecycle

```mermaid
stateDiagram-v2
  [*] --> Launching
  Launching --> SignedOut: no session
  Launching --> Restoring: session in Keychain
  SignedOut --> Authenticating --> Restoring
  Restoring --> Ready: client built, stores open
  Restoring --> SignedOut: session invalid
  Ready --> Syncing: scenePhase active
  Syncing --> Suspending: scenePhase background
  Suspending --> Suspended: outbox flushed or 25 s budget used
  Suspended --> Syncing: foreground (then reconcile)
  Syncing --> SoftLoggedOut: token rejected
  SoftLoggedOut --> Restoring: re-authenticated
  Ready --> SignedOut: logout
```

- **Foreground (`Syncing`)**: `SyncService.start()`; on its state reaching running → `ReadStateCoordinator.reconcileAll()` and `ReceiptOutboxProcessor.flush()`.
- **Background (`Suspending`)**: begin a background task; flush the outbox; `SyncService.stop()`; persist the badge.
- **Startup to the first list (D134)**: the root shows the launch background, builds the chat shell once behind it, and lifts it with the list's first content (at most 800 ms). The list starts on the coordinator actor, not behind the main actor; sync then updates rows in place.

```mermaid
sequenceDiagram
  participant OS as System launch screen
  participant Root as App root
  participant Coord as Coordinator actor
  participant SDK as SDK store
  participant Media as MediaLoader
  participant List as Chat list
  OS->>Root: process starts, launch background (.launching)
  Root->>Root: session restore (D103), .ready
  Root->>Coord: start list (followSession, off the main actor)
  Root->>List: build shell once, under the launch cover
  Coord->>SDK: scan client.rooms(), no network
  SDK-->>Coord: first reset
  Coord->>Media: avatars of the first 10 rows, fetched and decoded, wait at most 150 ms
  Media-->>Coord: bytes, cached on the MainActor
  Coord-->>List: rows published
  List->>Root: first content, cover off (at most 800 ms)
  Coord-->>List: sync updates rows in place
```

- **NSE**: build a client with `NotificationProcessSetup.MultipleProcesses` **[VERIFIED F-FFI-10]**, call `get_notification(room_id, event_id)`, then run the notification pipeline ([../matrix/PUSH_NOTIFICATIONS.md](../matrix/PUSH_NOTIFICATIONS.md)).

## 4. Multi-account readiness
Everything above is created **per account** (`AccountScope`). The MVP supports one account, but the store and
the paths are keyed by user id from day one: adding a second account later shouldn't need a migration.

## 5. External services

| Service | Purpose | Configured in |
|---|---|---|
| Synapse | Homeserver (classic `/sync`, D74) | `infra/` ([../development/DEVELOPMENT_SETUP.md](../development/DEVELOPMENT_SETUP.md)) |
| MAS | OIDC login | `infra/` |
| Sygnal | Push gateway → APNs | `infra/`, APNs key in a secret store (never in the repo) |
| APNs | Delivery to the device | Apple Developer account |
