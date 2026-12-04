# Multi-account — architecture investigation and design

- **Status:** Accepted (D181, [ADR-0031](../adr/0031-multi-account.md)); built in ROADMAP M26.
- **Date:** 2026-12-04
- **Brief:** founder's "Halo Multi-Account Support — Architecture & Implementation" (steps 1–6, deliverables 1–8).
- **Touches:** every account-scoped store, the NSE, the share extension, the widgets, push registration, sign-out.
  ROADMAP §5 lists "several accounts" as undecided for that reason; [SYSTEM_DESIGN §4](SYSTEM_DESIGN.md)
  and [ARCHITECTURE_AUDIT](../ARCHITECTURE_AUDIT.md) ("`AppRoot` holds one session graph") are the starting points.

## 1. Current architecture (deliverable 1)

### 1.1 What is already per account [VERIFIED in code, 2026-12-04]
| Piece | Where | Keyed by |
|---|---|---|
| SDK store (state, crypto, event cache, media cache) | `matrix/<storeID>/{data,caches}`, `MatrixSessionPort.makeClient` | random `storeID` per login, own random passphrase |
| SDK store passphrase | inside `StoredSession.payload` (Keychain `session.v1`) | the one session item |
| `halo.sqlite` rows (read intents, drafts, audit, bot tasks/actions, notification records, LifeShare) | `matrix/halo/halo.sqlite`, `HaloDatabase.swift` migrations | `account` column first in every primary key |
| Field cipher key | Keychain `halo-db-key.v1.<hash>` | account hash |
| Search index + Cards `card_event` | `search/<hash>/search-index.sqlite` | account hash |
| KLIPY shelf | `KlipyShelfStore(account:)` | account |
| Sync loop, room list, timelines | all ports hold the one `MatrixSessionPort`, which holds the one `Client` | process-wide |

Interactive Messages (todo, poll, expense/ledger, dice, effects), Cards and LifeShare **state** are folded from Matrix
events of the account's own client (IMP modules in `HaloDomain/Interactive`), so they are per account as soon as the client is.

### 1.2 Single-account assumptions found
| # | Assumption | Where | Effect with two accounts |
|---|---|---|---|
| A1 | One Keychain item `session` (`KeychainItem.session`, "One account in the MVP") | `KeychainPort.swift`, `KeychainStore.accountName` | a second login overwrites the first: the first is lost |
| A2 | `MatrixSessionPort` holds one `client`, one `storeID`, one sync loop | `MatrixSessionPort.swift` | cannot hold two clients |
| A3 | `SessionCoordinator` has one `State` (`.ready(UserID)`) and owns the one Keychain session | `SessionCoordinator.swift` | no notion of "other accounts" |
| A4 | `AppRoot` builds ~28 ports bound to one `MatrixSessionPort` once, at launch | `AppRoot.swift` init | the whole graph is one account |
| A5 | Account change = `resetAccountState()` + `.signedOut` erase | `SessionAssembly.followReadIntents` | switching today is sign-out + sign-in |
| A6 | **Sign-out erases every account's files**: `AccountDataLocations.all` = the whole `matrix/` folder (all SDK stores and `halo.sqlite`), `share-inbox/`, `search/`, shortcuts, event-time cache | `AccountDataEraser.erase` | signing out B deletes A's stores: **silent logout of A** |
| A7 | `.signedOut` while no account is current runs `erase(for: nil)` (backup-restore cleanup) | `followReadIntents` | would wipe live accounts whose session item is merely unreadable |
| A8 | **`setPusher(append: false)`** | `MatrixPushPort.register` | on a shared homeserver, registering B's pusher deletes A's pusher for the same pushkey (spec: `append=false` removes other users' pushers with the same app ID + pushkey): A stops getting pushes |
| A9 | Push payload has `room_id`/`event_id` only; count-only pushes have nothing | `MatrixPushPort.defaultPayload`, `infra/sygnal/halo_pushkin.py` | NSE and taps cannot tell which account a push is for |
| A10 | NSE and share extension read `.session` and restore one `MatrixSessionPort`; NSE caches one `CachedRuntime` | `NotificationService.swift`, `ShareViewController.swift` | only one account's pushes decrypt; share goes to one account |
| A11 | `AttentionCache` (badge, widgets, NSE suppression) is one `[roomID: count]` in the App Group defaults | `SystemBadge.swift` | counts of two accounts collide/overwrite; a room both accounts are in is one key |
| A12 | Global caches: `halo-event-times.json`, `own-profile.json`, `MediaLoader` cache, `PreparedTimelines`, chat shortcuts, share inbox | `HaloShared`, `HaloApp.OwnProfileCache`, `AppRoot` | another account's data paints or leaks (today cleared on switch) |
| A13 | `Preferences.botSenders` (mirrors account data), `privateReceipts`, `searchHistoryPaused` are app-wide | `PreferencesPort.swift` | account-data mirror leaks across accounts |
| A14 | Notification tap / Reply / Mark read carry a room only and act on the current session | `PushDelegate.userNotificationCenter`, `notificationActions` | reply goes out from the wrong account |
| A15 | Background refresh / processing tasks sync "the" session | `refreshInBackground`, `BackgroundRefresh`, `processSearchInBackground` | only the active account catches up |
| A16 | Signed-in identity exposed as one `signedInUser`; `RoomListViewModel` idle on account change | `AppRoot`, `ROOM_LIST` D134 | fine, but navigation state is discarded |

### 1.3 Facts that correct the brief
- **Halo does not use `SyncService` / `RoomListService`.** Since D73/D74 (V-RS-7) the production path is classic
  `/sync` (`syncV2`/`syncOnceV2`) with the room list built on `client.rooms()` and listeners. "Independent SyncService and
  RoomListService" becomes **an independent classic sync loop and room-list adapter per account** (no change to D73).
- **QR login does not exist** in Halo (no QR code in the codebase). Password and OIDC (MAS, `oauthURL`/`completeOAuth`)
  exist. Per the brief ("where existing infrastructure allows") QR is out of scope; it stays in ROADMAP §5 (Q-VERIFY).
- **"Halo Coin" and "Halo Badges" do not exist** in the codebase or docs (the app-icon badge is read state, not a
  feature). They are listed in §5 as "no code to scope"; whoever builds them uses the per-account scope from day one.
- `StoredSession` already carries `userID`, `deviceID` and the store passphrase; every login already gets a fresh
  `storeID` and device. **Crypto stores are already isolated per login** — the work is holding several at once.

## 2. Proposed architecture (deliverable 2)

### 2.1 Shape
```mermaid
flowchart TD
  App[HaloApp / RootView] --> AM[AccountManager actor<br/>HaloApplication]
  AM --> Reg[AccountRegistry port<br/>profiles list, active id]
  AM --> S1[AccountSession A<br/>AccountScope graph]
  AM --> S2[AccountSession B<br/>AccountScope graph]
  S1 --> MSP1[MatrixSessionPort A<br/>Client, sync loop]
  S1 --> DB1[halo.sqlite A]
  S1 --> IDX1[search index A]
  S2 --> MSP2[MatrixSessionPort B]
  S2 --> DB2[halo.sqlite B]
  S2 --> IDX2[search index B]
  App -->|views bound to| Active[active AccountScope]
```

- **`AccountProfile`** (HaloDomain, value type): `id: AccountID` (= `UserID`), `homeserver`, `displayName?`,
  `avatarURL?`, `addedAt`, `lastActiveAt`, `databaseLocation` (`.legacy` or `.perAccount`). No secrets.
- **`AccountRegistryPort`** (HaloDomain port; HaloPlatform impl): the profile list and the active id, in the App Group
  defaults (so NSE / share / widgets read it). Sessions stay in the Keychain, one item per account:
  `KeychainItem.session(AccountID)` → `session.v2.<hash>`. The legacy `session.v1` is read once and migrated (§3).
- **`AccountSession`** (HaloApplication): one account's `SessionCoordinator`, `SyncCoordinator`, `ReadStateCoordinator`,
  receipts, drafts, search, cards, LifeShare, bot activity, push registration. Built by an **`AccountScope` factory** in the
  app target (`App/Composition/AccountScope.swift`) that does what `AppRoot.init` + `followReadIntents` do today, but per
  account. `MatrixSessionPort` is unchanged in spirit: one instance per account (it already is the natural unit).
- **`AccountManager`** (HaloApplication actor): owns `[AccountID: AccountSession]`, the active id, add/switch/remove,
  restore at launch, and publishes `AccountsSnapshot` (profiles + per-account unread + active) for the switcher.
- **`AppRoot`** keeps only process-wide things (preferences, App Lock, logging, MetricKit, Klipy catalog, design
  system, push token) and exposes `activeScope`. Feature factories read from `activeScope` instead of `self`.

### 2.2 Lifecycle and resources
| State | Client | Sync loop | Room list / timelines | Memory |
|---|---|---|---|---|
| Active, foreground | open | running (D73 loop) | subscribed | full |
| Inactive, restored | open (warm) | **stopped**; `syncOnce` on a timer (default 5 min) and on its push | unsubscribed, rows dropped | client + stores only |
| Inactive, not yet restored | not built | — | — | none |
| Background (any) | open | `syncOnce` per account in refresh tasks | — | — |

- Switching never rebuilds a warm client (brief step 3); it moves the sync loop and subscriptions.
  Cap: **at most 3 warm clients** (Q-MA-2; memory and energy confirmed on the iPhone 16, V-MA-1); the least
  recently used beyond the cap is closed (client dropped, files kept) and restored on demand.
- Each `MatrixSessionPort` keeps its own `holderName`-style cross-process lock per store, so the NSE locking contract
  (AC-REL-6, refresh lock) is unchanged per account.

### 2.3 Isolation rules (no cross-account leakage)
1. Every account-scoped object is created inside `AccountScope` and only reachable through it. No singleton holds a
   client, a database, a cache of rooms, media or profiles.
2. **One database file per new account**: `matrix/halo/<hash>/halo.sqlite` with its own field cipher. The existing
   `matrix/halo/halo.sqlite` stays where it is for the migrated first account (`databaseLocation = .legacy`), so no file
   moves while the NSE may hold it. Rows keep the `account` column (defence in depth; queries already filter on it).
3. Per-account caches move under the account: event-time cache → `caches/<hash>/halo-event-times.json`; own profile →
   `matrix/halo/<hash>/own-profile.json`; `MediaLoader` and `PreparedTimelines` become per-scope instances (no more
   `clearCache` on switch); share inbox items carry the target account.
4. `AttentionCache` v3 is keyed `[accountHash: [roomID: count]]`; the badge is `BadgeCalculator` over the sum of all
   accounts (one read-state function, AGENTS §4.2 — the calculator gains a sum, not a second rule).
5. Account-data mirrors move from `Preferences` to a per-account store: `botSenders`, `privateReceipts`,
   `searchHistoryPaused`, `searchHistoryOnMobileData`. Appearance, App Lock, effects, emoji, media retention stay global.
6. Logs never carry the raw user id: the account appears as `log.id(hash)` (SECURITY §6).

### 2.4 Navigation state
- `RootView`'s navigation path, selected tab and open room become a `NavigationState` value stored per `AccountID` in
  memory (and the open room id in the account's defaults, for relaunch). Switching saves the old one and restores the
  new one. The chat list of the target account shows from its warm store (no skeleton if warm, D134 rules otherwise).

### 2.5 Push and background (brief step 5)
- **Pusher per account, `append: true`.** Same pushkey and app ID, one pusher per account on each homeserver; the
  `defaultPayload` gains `"halo_account":"<hash>"` (8-byte SHA-256 prefix, not the raw id — PUSH_NOTIFICATIONS / privacy).
  `halo_pushkin.py` already deep-copies `default_payload` into the APNs body and keeps unknown keys [VERIFIED
  `build_apns_envelope`]; a pushkin test is added for the key.
- Existing installs: on first launch after the update the active account re-registers with `append: true` and the
  new payload (the old pusher is replaced, same pushkey/app id).
- **NSE**: reads `halo_account` → that account's `session.v2.<hash>` → restores that account's `MatrixSessionPort`;
  caches one runtime per account. Without the key (old pusher, or the count-only background push), it falls back to
  the active account for alerts and to "all accounts" for count-only pushes.
- Notification content: `threadIdentifier` and `userInfo` gain the account hash; the title shows the account's name
  when the push is for a non-active account (Q-MA-3) (NOTIFICATIONS spec change).
- **Tap / Reply / Mark read** route by `halo_account`: tap switches to that account then opens the room; Reply and
  Mark read run on that account's session without switching.
- **Background refresh / silent push**: `BackgroundRefresh` runs per account, sequentially, within the iOS budget,
  active account first; each has its own cancellation token so stopping one never cancels another (brief step 5).
  Search processing tasks run for the active account only.
- **Sign-out of one account** unregisters only that account's pusher, then erases only that account's files and Keychain
  items (A6 fixed: `AccountDataLocations` becomes per account; a separate `eraseOrphans` cleans folders whose account
  has no profile and no session, and never touches a profile with a session it simply could not read — A7 fixed).
- Soft logout of one account marks that profile "needs sign-in" in the switcher; other accounts keep running.

### 2.6 UI (brief step 4)
- **Account switcher sheet** from the avatar in the chat list header (long press and tap on the Settings → profile row):
  list of accounts (avatar, display name, Matrix ID, homeserver, unread dot/count per account, "needs sign-in"
  marker), check on the active one, **Add account**, and swipe/edit **Remove** (Sign out alert style, D180, saying the
  device is signed out and its local data deleted). Lives in `FeatureProfile` (no feature → feature import).
- **Add account** reuses `FeatureOnboarding` sign-in (password and OIDC) in a sheet with a Cancel; the new account
  becomes active on success; cancelling leaves the current one untouched. Signing in to an account that is already
  added switches to it instead of creating a second device.
- App Lock covers all accounts (one lock).

## 3. Migration strategy (existing installs)
| Step | When | What | Failure handling |
|---|---|---|---|
| M1 | First launch of the new build, before `SessionCoordinator.start` | read `session.v1`; if present write `session.v2.<hash>` and a profile (`databaseLocation = .legacy`), set active; keep `session.v1` (mirrored for the active account for one release, Q-MA-1) | write fails → keep v1, retry next launch; v1 is never touched before v2 is read back |
| M2 | Same launch | `AttentionCache` v2 → v3 under the active account's hash | rebuilt by the next sync anyway (derived data) |
| M3 | Same launch | move `botSenders` etc. to the account's store | re-read from account data on sync |
| M4 | After the first ready session | re-register the pusher with `append: true` + `halo_account` | retried on the next token/session event |
| M5 | NSE of an old build after the app updated | NSE and app ship together; the new NSE reads v2 and falls back to v1 | — |

Nothing moves the SDK store or `halo.sqlite` (no file migration). Downgrade (Q-MA-1, §9): for one release M1 keeps
`session.v1` and keeps writing it for the active account (also on token refresh), so an older build stays signed in to that
account; the release after deletes it. Accounts added later are invisible to an older build, and **signing out in an older build erases every account's
files** (its eraser removes the whole `matrix/` folder, A6); the other accounts then need to sign in again. Release
notes say so; the risk is limited to people who downgrade and then sign out.

## 4. Risks
| Risk | Mitigation |
|---|---|
| Erasing the wrong account's files (A6/A7) | per-account locations; orphan cleanup only for folders with neither profile nor session; tests R-MA-3/4 |
| Pusher deletion across accounts (A8) | `append: true`; contract test with two accounts on one homeserver |
| Memory / energy with several clients | inactive accounts don't loop; cap warm clients; V-MA-1 on a device |
| NSE 24 MB / time budget with per-account restore | one runtime per account cached; restore only the addressed account (ADR-0016 gate unchanged) |
| Same room joined by two accounts | every cache key is (account, room); notification ids include the account hash |
| A big refactor of `AppRoot` regresses single-account flows (R-03 history) | milestones below keep one account working at every step; UI tests for sign-in/out unchanged must pass each step |
| Cross-process: app writes registry while NSE reads | registry is small JSON in App Group defaults, written atomically; NSE reads only |

## 5. Halo feature isolation (brief step 6)
| Feature | State lives in | Scoping after this work |
|---|---|---|
| Interactive Messages, Todo, Poll, Expense/Ledger | Matrix events folded per timeline; sends via the account's client | per account by construction (per-scope ports) |
| Halo Cards | Matrix events + `card_event` in `search/<hash>/` + local expiry reminders | per account; reminder ids gain the account hash |
| LifeShare | Matrix events + `life_share_*` in `halo.sqlite` + HealthKit (device-wide, read-only) + automation | per account DB; automation shares to the rooms/policy of each account separately |
| Bot Activity | `bot_task`/`bot_action` in `halo.sqlite`, `botSenders` | per account DB; `botSenders` moved off global prefs |
| Stickers / KLIPY / Express effects | image packs (account data, per client); KLIPY shelf per account; effects favourites global | unchanged / already scoped |
| Halo Coin, Halo Badges | **do not exist in the codebase** | nothing to scope; the rule (§2.3.1) applies when they are built |

Shared and global by design: design system, sticker/effect assets, templates, App Lock, appearance.

## 6. Files and components to change (deliverable 3)
- **HaloDomain:** `KeychainPort` (`session(AccountID)`, legacy case), `AccountProfile`, `AccountRegistryPort`,
  `AccountsSnapshot`; `BadgeCalculator` sum over accounts; per-account preferences port.
- **HaloApplication:** new `AccountManager`, `AccountSession`; `SessionCoordinator` (session item per account, "already
  added" check, migration M1); `PushCoordinator` (per account, unregister only its own); `BackgroundRefresh` (per
  account); `NotificationActionCoordinator` (account routing).
- **HaloMatrixAdapter:** `MatrixPushPort` (`append: true`, `halo_account`); `MatrixSessionPort` (stop/resume loop
  without dropping the client — `startSync`/`stopSync` exist; add an "idle" mode with `syncOnce` on demand).
- **HaloPlatform:** `KeychainStore.accountName`; `AccountDataEraser`/`AccountDataLocations` per account + orphan
  cleanup; `AttentionCache` v3; `HaloShared` per-account paths; `AccountRegistryStore` (App Group defaults).
- **HaloPersistence:** `HaloDatabase` open at a given path (already takes a path); no schema change.
- **Features:** `FeatureProfile` (switcher sheet), `FeatureOnboarding` (add-account mode with Cancel),
  `FeatureRoomList` (header avatar entry point, per-account unread dot), `FeatureSettings` (account rows, remove).
- **App target:** `AppRoot` split into process-wide root + `App/Composition/AccountScope.swift`; all `*Assembly.swift`
  read the active scope; `HaloApp.swift` push delegate routing, navigation state per account, `OwnProfileCache`.
- **NSE / Share / Widgets:** account selection from `halo_account` / a picker in the share sheet (when >1 account) /
  widgets show the summed count and, for the chat widget, the active account's chats.
- **infra:** `infra/sygnal/test_halo_pushkin.py` case for `halo_account` passthrough (pushkin code unchanged).
- **Docs:** this spec, ADR-0031, SYSTEM_DESIGN §4, PERSISTENCE, PUSH_NOTIFICATIONS, NOTIFICATIONS, AUTHENTICATION,
  SECURITY §3, MIGRATIONS §4, ROADMAP (M26), DECISION_LOG, OPEN_QUESTIONS (V-MA-*, Q-MA-*).

## 7. Implementation plan (deliverable 4)
Each milestone ships alone with a single account behaving exactly as today (regression suite green).
| # | Milestone | Done when |
|---|---|---|
| M26-1 | **Safety fixes first:** `append: true` + `halo_account`; eraser scoped to one account; orphan rule | contract test: two accounts on one homeserver both get pushes; eraser tests prove A survives B's sign-out |
| M26-2 | Keychain `session.v2.<hash>`, `AccountRegistry`, migration M1–M3 | upgrade test from a v1 fixture keeps the user signed in; downgrade behaviour per Q-MA-1 |
| M26-3 | `AccountScope` extraction: `AppRoot` builds one scope for the one account (pure refactor) | full unit + targeted UI suites unchanged; no behaviour change |
| M26-4 | `AccountManager`: several scopes, switch, warm/idle clients, per-account caches and navigation | switching tests (§8) green; memory V-MA-1 measured |
| M26-5 | NSE, notification actions, background refresh per account; `AttentionCache` v3 + summed badge | NSE contract test per account; badge P1–P10/S01–S22 green |
| M26-6 | Switcher UI, add account, remove account, per-account unread | UI test add → switch → remove; accessibility audit |
| M26-7 | Share extension account picker, widgets, LifeShare/Cards per account checks | two-account device check 📱 |

## 8. Tests (deliverables 6–8)
- **Unit (HaloCore, Linux):** `AccountManager` add/switch/remove/restore with fake ports; registry migration from v1;
  switch preserves each account's `NavigationState`; removing B never calls A's erase; `BadgeCalculator` sum; routing of
  notification actions by account hash.
- **Platform:** `AccountDataEraser` per-account and orphan rules (R-MA-3: B's sign-out leaves A's store, DB, index, keys;
  R-MA-4: unreadable session item ≠ orphan); `AttentionCache` v2→v3; `KeychainStore` names.
- **Adapter contract (`scripts/contract-test.sh`, `infra/dev`):** two accounts on one server, both pushers present after
  each registers (A8); **encryption**: A and B in one encrypted room, each decrypts in its own store after a switch and
  after an app restart (no shared crypto store); a third account added later does not disturb A's device keys;
  **session restoration**: both accounts restore from Keychain v2 after relaunch, token refresh of A writes only A's item.
- **NSE:** a push tagged for B decrypts with B's store while A is active; untagged push falls back as specified.
- **Regression (single account):** existing suites unchanged and green after each milestone; a v1-install fixture
  upgrades without re-login; sign-out of the only account still erases everything (AC-AUTH-4, AC-SEC-4).
- **UI (`HaloUITests`, targeted):** add account sheet with Cancel, switch, remove alert.

## 8a. As built (2026-12-04, M26-1…7)
- **Scopes:** `AppServices` (process-wide) and `AppShell` (@Observable, owns the scopes) in `App/Composition/AppServices.swift`; `AppRoot`
  is one account's scope. `WarmAccounts` (HaloApplication) keeps at most 3 clients open, least recently used first out; a closed scope
  keeps its files and restores when chosen. The root view is rebuilt per scope (`.id(shell.activeIdentity)`) and its router is saved
  in the scope, so each account comes back to its own screen.
- **Adding:** a scope of its own in a sheet (`isAddingAccount`): its sign-out paths touch no other account, an account already on the
  device is refused (`ACCOUNT_ALREADY_ADDED`), and the sheet closes only once the added account is on screen.
- **Unread counts:** `AttentionCache(suiteName:account:)` keys every value by `AccountHash`; `AttentionCache(suiteName:)` is the combined
  view (icon, widgets, switcher rows). Foreground is per account, so a parked account's pushes are counted by the extension.
  Only the account on screen can hold the foreground flag (`AppRoot.isOnScreen`): a switch used to leave the account just
  left marked foreground for up to the 45 s lease, and the extension then left its pushes off the badge (found by M26-7).
- **Extensions:** `ExtensionAccount.resolve(tag:registry:keychain:)` (HaloPlatform) picks the account (push tag → active → legacy item)
  and its database folder. The NSE names the account in the subtitle only for a non-active account (Q-MA-3) and puts the tag in the
  delivered notification, so taps and actions route by it. The share extension asks which account when there are several.
- **Background:** silent pushes refresh the tagged account; iOS app refresh refreshes every open scope; parked scopes catch up every
  5 minutes while Halo runs (`AppShell.parkedRefresh`).
- **Per-account features:** bot allowlist (`AccountBotSendersBox`), own-profile cache, LifeShare opt-ins (per account database), card
  reminders (`card-expiry:<hash>:<root>`). Halo Coin and Badges don't exist yet (Q-MA-4).
- **Tests:** `MultiAccountAttentionTests`, `ExtensionAccountTests`, `CardRemindersPerAccountTests`, `WarmAccountsTests`,
  `SessionKeychainMigrationTests`, contract tests `pushersOfTwoAccounts` and `twoAccountsEncryptionAndRestore`, UI test
  `testAccountsAddSwitchRemove` (needs `TEST_RUNNER_HALO_UI_TEST_SECOND_HOMESERVER/_USER/_PASSWORD`, an account other than the one
  the simulator is signed in to).
- **Device check (M26-7, iPhone 16, Release build with dev push, 2026-12-04):** `testDeviceCheckM267PushBadgeShare` passed: a push
  for the account not on screen carries it in the subtitle, the icon badge goes 0 → 1, Reply arrives from that account, a tap
  switches to it, and sharing from Safari shows "Send from" with both accounts. Run it with `TEST_RUNNER_HALO_DEVICE_CHECK=1`, the
  `…_SECOND_*` variables (the server by the Mac's LAN address) and a Mac helper that sends each `M267 SEND <text>` line of the log
  to the second account and checks each `M267 REPLIED <text>` arrived from it: the phone's test runner can't reach a LAN server.
- **Known limits:** widget chat names come from the active account's shortcuts only; a cold (not warm) account is synced only by its
  pushes and iOS app refresh; the subtitle shows the account's Matrix ID when its profile has no display name stored.

## 9. Founder decisions (2026-12-04)
- **Q-MA-1** Downgrade: keep writing the legacy `session.v1` item for the active account for one release, so an older
  build stays signed in; drop it in the release after.
- **Q-MA-2** At most 3 warm clients; inactive accounts `syncOnce` every 5 minutes and on their own pushes.
- **Q-MA-3** A notification names its account only when it is for a non-active account.
- **Q-MA-4** Halo Coin and Halo Badges are future features: nothing to scope now; §2.3 rule 1 applies when they are built.
- **V-MA-1** Passed 2026-12-04 (D183): memory and energy of 2–3 warm idle clients on the iPhone 16 ([OPEN_QUESTIONS](../OPEN_QUESTIONS.md)).
