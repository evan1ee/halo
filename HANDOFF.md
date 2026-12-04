# Halo — Session Handoff

Last updated: 2026-12-04 · Branch: `feat/multi-account` (PR open, see §1; PRs #1–#144 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 built. M17–M20 non-device/non-founder tasks merged. **M21 in progress:** left M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱). **M23 Interactive Messages:** M23-1…M23-8, M23-10 (D158) and M23-11 Halo Express (PR #139, D159) merged; M23-9 awaits the founder's IMQ-3 decision. **M24 LifeShare** (D160) merged (PRs #140, #142); left: V-LIFE-2 (📱), V-LIFE-3 (👤). **M25 Halo Cards** (D176, [ADR-0030](docs/adr/0030-cards.md)) built on `feat/cards`, PR open: M25-1, M25-2 done, release review done (D177); M25-3 built on the simulator, open: two phones (📱) and V-CARD-2 (👤, room ready on infra/dev). **M26 Several accounts** (D181, D182, [ADR-0031](docs/adr/0031-multi-account.md)) built on `feat/multi-account`, PR open: M26-1…7 on the simulator; open: V-MA-1 and two accounts on a device (📱).
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices: iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml` (iOS Simulator + `HaloUITests`).

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Several accounts (`feat/multi-account`, 2026-12-04, D181/D182, M26):** founder brief "Halo Multi-Account Support"; design and
  migration first ([architecture/MULTI_ACCOUNT.md](docs/architecture/MULTI_ACCOUNT.md), [features/MULTI_ACCOUNT.md](docs/features/MULTI_ACCOUNT.md),
  ADR-0031, founder answers Q-MA-1…4). Built: pushers `append: true` + `halo_account`; one-account erase; Keychain
  `session.v2.<hash>` with the legacy item mirrored for one release; App Group account registry; `AppServices`/`AppShell`/`AppRoot`
  scopes with 3 warm clients; switcher on the avatar (hold) and Add Account sheet; account-keyed `AttentionCache` with a summed
  badge; NSE/share extension pick the account (`ExtensionAccount`); taps, actions, silent pushes and background refresh per account;
  parked accounts sync every 5 min; bot allowlist, profile cache and card reminders per account. As-built notes: MULTI_ACCOUNT §8a.
  Fixed while testing: the Add Account sheet's dismissal could close the just-added account's scope (it then never handled its
  sign-out); `cancelAddAccount` now acts only while the scope is still signing in, and removal erases locally if a session can't sign out.
  `check_boundaries.py` now allows `AppServices` and `AppShell` as composition-root object graph next to `AppRoot` (MODULE_BOUNDARIES).
- **Cards release review (`feat/cards`, 2026-12-03, D177):** founder brief "Final Release Readiness Review", no new features.
  Collection **resync** from the server's `m.reference` relations (`CardCoordinator.resync` → `CardIndexRepairPort` =
  `SearchIndexer.repair`, the index's only writer; `MatrixMessageIndexSource.references`, v1 relations endpoint) replaces the
  "gap of only steps" limit and covers restart, offline, missed redactions and second devices. Audit fixes: an edited interactive
  event is read from its original payload only (an issuer's `m.replace` could change recipient/title/expiry in the chat), and
  `InteractiveCodec` refuses edits; chat step chips the rules didn't apply show "Not applied"; expiry reminders fire at a time
  derived from the card's events (they re-fired at "now" on every load in the last day) and not again once delivered; the issued
  card's shimmer is clock-driven (its `repeatForever` animated the face's layout: collapsed text in a still render), runs three
  sweeps once per card per app run, then rests; AX sizes put the emoji above the title and stack the chips. The card UI test
  now runs the accessibility audit on the designer, the card in chat and the collection: a readability scrim fixed 9 contrast
  findings (card-face text measured 5.8:1 and 6.2:1 over the art is exempted by identifier; emoji-only labels skip contrast). PROTOCOL §8 is now a threat table: Matrix vs Halo-only guarantees. The same edit weakness in LifeShare is fixed (founder
  request): `LifeEventExtractor` reads an edited snapshot's original payload only and `LifeShareCodec` refuses `m.replace`; the
  LifeShare contract test now sends a forged edit and both accounts keep the original (it failed both without the fix).
  Share tab polish (founder request): signal chips are icon-only circles, centred (names kept for VoiceOver); the LifeShare
  card and its Preview & Share capsule (natural width, no longer full width) are centred in the panel.
  File and Article tabs share `PanelPrompt`: icon in a tinted circle, compact capsule buttons (side by side when they fit);
  the attachment panel is sized by its frame, not its tab, so the pill no longer drops on File with an image on the clipboard
  (`testComposerPanelsSwapWithKeyboard` checks it; its stale "Search KLIPY" placeholder check now reads the label, D166).
  D178 (founder): the Gallery is Halo's own photo-library grid (five to a row, the camera first, panel background); it asks
  for Photos read access when it first opens (limited honoured, More photos square; denied → All photos opens the system
  picker as a sheet). PhotoKit in `HaloPlatform` `SystemPhotoBrowsing`, behind `PhotoLibraryBrowser` (HaloDesignSystem),
  wired in `HaloApp`. File's Paste image button removed; Emoji's category icons filter like Express; Share chips grey.
  Not checked on a device: limited access, iCloud-only originals, a large library's scrolling.
  D179 (founder): App Lock asks Face ID by itself when the lock screen appears (launch, back from the background), once per
  arrival (`AppLockCoordinator.unlockOnArrival`); a failed or dismissed check leaves the Unlock button. Not checked on a
  device: real Face ID timing on arrival.
  D180 (founder): every destructive confirmation is the Sign out style centred alert (search-index rebuild, Rebuild list,
  Stop sharing, card actions moved off `confirmationDialog`).
- **Halo Cards (`feat/cards`, 2026-12-03, D176, M25):** founder brief: digital promise cards with an auditable lifecycle on Matrix
  only ([CARDS](docs/features/CARDS.md), [PROTOCOL](docs/cards/PROTOCOL.md), [ADR-0030](docs/adr/0030-cards.md)). A card is an IMP
  kind `give.card` (not the brief's suggested new event types: no parallel protocol); the immutable root mentions the recipient;
  steps `accept/reject/cancel/redeem/fulfill/confirm/dispute` are notify-updates mentioning the other party (push rules notify,
  Element shows sentences). `CardModule` folds by sender/phase/expiry; non-parties are dropped before `op_id` de-dup (op_id
  hijack). Collection: derived `card_event` table in `search-index.sqlite` (schema 3, refilled), fed by the search lanes;
  `MatrixInteractiveSendPort` sends from the collection (one shared send helper with the timeline); local expiry reminders.
  UI: `HaloCardRendering` (artwork, templates, face, step chip, actions, history), `FeatureCards` (designer, wallet collection
  with Received/Sent and All·Available·Pending·Used·Expired, detail), timeline card rows and step chips, More tab Give → Card,
  chat-list More → Cards. Two Sonnet agents built the index/ports and the UI; reviewed here.
- **Sleep score (`feat/lifeshare-composer`, 2026-12-03, D164, M24-8):** HealthKit has no Sleep Score API, so the founder chose
  "Both": `SleepScoreCalculator` (HaloDomain) scores last night with Apple's published weighting — duration 50, bedtime
  consistency 30 (circular mean of 14 earlier nights, ≥ 3 needed), interruptions 20 — from recorded figures only; the
  coordinator reads 15 nights in one sleep query. The preview offers **Include sleep score** and **Score from Apple Health** (typed
  number replaces Halo's). The card shows the score with "Calculated by Halo" / "From Apple Health" and Halo's parts in the
  details; wire `sleep.score` added to v1 (PROTOCOL §4), body ` · sleep score 82 (Halo)`.
- **LifeShare from a chat (`feat/lifeshare-composer`, 2026-12-03, D162 → D163, M24-7):** the founder looked for LifeShare in the composer; after a More tile (D162) they asked for a **Share tab replacing Location**. The attachment panel is now Gallery · File · **Share** · Express · Article · More: Share opens on Location (the old Location tab's view, unchanged) with chips Sleep · Activity · Workout · Recap, each LifeShare inline for this chat (`ShareTab.swift`, `LifeShareSignalPanel.swift`; `AppRoot.makeLifeSharePanel(room:)` gives one view model per open room; preview sheet shows a "To" row; the panel closes after a share). More lost its Share section; the chat-list LifeShare dashboard is unchanged (location included). Checked on the iPhone Air simulator: tab bar, Share → Location map, Sleep chip → empty state.
- **LifeShare (`feat/lifeshare`, 2026-12-03, D160, M24):** an independent life-sharing system ([LIFESHARE](docs/features/LIFESHARE.md), [PROTOCOL](docs/lifeshare/PROTOCOL.md)). HealthKit (read-only) → `SleepNormalizer`/`ActivityNormalizer`/`WorkoutNormalizer` (one source per night, HealthKit statistics merge sources, nothing estimated) → versioned snapshots sent as `m.room.message` with msgtype `one.mbm.halo.life.{sleep,activity,workout,recap}` through the queued raw send (ADR-0027; no SDK change) → cards in a new `HaloLifeRendering` module inside the normal timeline row (reactions, replies, grouping kept; older revisions "Updated"). Location keeps the existing `m.location` (founder); LifeShare only adds a one-fix "Use my current location" entry. `FeatureLifeShare`: More → LifeShare dashboard, preview-and-share sheet (chat picker, encryption note, leave-out switches), settings (per-signal, per-chat, opt-in automatic sharing with last-run status). Ledger table `life_share_record` (migration `v10-life-share`) dedupes and numbers revisions; automatic runs on foreground and background refresh, never retroactive. Two Sonnet agents wrote `HealthKitDataSource` and the cards; reviewed and integrated here.
- **Halo Express (`feat/express`, 2026-12-02, D159, M23-11):** effects moved from More into their own **Express** tab (`ExpressTab`: search, shelves Featured/Favorites/Recent/7 categories/9 collections, grid; long press = Send Now/favourite); `EffectPicker` is now one effect's preview sheet (description, related effects, intensity, message, Send); effect cards from others offer **Send back**. 22 new effects on the engine (`Library/Express/`: Celebrate, Love, Fun, Mood, Nature, Magic, Support) with new renderer shapes (heart, bubble, butterfly, drop, ring, burst, bolt, ray, ribbon, leaf) and voices (thunder, zap, fizz, clap, boing, fanfare, rain, lullaby); heart rain and hug gain drawn hearts. Frames of every effect were rendered and checked by eye (rain, champagne, slap, high five, lightning tuned).
## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D177), [docs/adr/README.md](docs/adr/README.md).
- **D177 (2026-12-03):** Cards release review: collection resync from server relations; original payload of edited interactive events; "Not applied" chips; deterministic expiry reminders.
- **D176 (2026-12-03):** Halo Cards: `give.card` IMP kind, notify-update steps, derived `card_event` index in the search file, `InteractiveSendPort` (ADR-0030).
- **D165 (2026-12-03):** composer polish: current-location button always shown; Express has All first, icon-only shelf chips and name-less tiles.
- **D166 (2026-12-03):** Express and Emoji filters sit inside the search bar and scroll sideways; Express tiles have no background.
- **D167 (2026-12-03):** Emoji · GIF · Sticker tabs are icons alone (drawn sticker glyph); panels clear the taller pill.
- **D168 (2026-12-03):** Express moved to the expression panel (Emoji · Express · GIF · Sticker); attachment tabs are icons alone, Share with the share icon.
- **D169 (2026-12-03):** Express has no All chip: every effect shows while no filter is chosen; tapping the chosen filter clears it.
- **D170 (2026-12-03):** Location has a bigger map and one row of two short, regular-size buttons (My location · Pinned place).
- **D171 (2026-12-03):** the Express preview sheet opens at 75 % of the screen height.
- **D172 (2026-12-03):** icon tab pills are compact and centred (delete key overlays on Emoji); the empty sticker panel's button clears the tabs unscrolled.
- **D173 (2026-12-03):** GIF and KLIPY sticker grids have icon filters (preset KLIPY search terms) inside the search bar.
- **D174 (2026-12-03):** chat list and notifications say "GIF" / "Sticker" for KLIPY messages instead of the link; the real title isn't in the message (D98).
- **D175 (2026-12-03):** scrolling composer panels reach under the home indicator (grids scroll behind the tab pill); File, Share/Location and Article keep the safe area.
- **D164 (2026-12-03):** sleep score: Halo's labelled calculation (50/30/20 over recorded figures) or Apple Health's number typed in the preview; optional `sleep.score` on the wire, no version bump.
- **D163 (2026-12-03):** the attachment panel's Location tab becomes **Share**: Location (unchanged) + LifeShare's Sleep · Activity · Workout · Recap inline for the chat; supersedes D162's More tile.
- **D161 (2026-12-03):** LifeShare founder answers: minimal HealthKit entitlement (no clinical records, no background delivery); privacy label + app manifest declare Health and Fitness (linked, App Functionality, no tracking); unencrypted chats allowed with the warning; custom msgtypes kept despite Element X.
- **D160 (2026-12-03):** LifeShare: own system on `one.mbm.halo.life.*` msgtypes, HealthKit summaries only, immutable snapshots + revisions, manual-first with per-signal/per-chat policy and opt-in automation; location stays `m.location` (ADR-0029).
- **D159 (2026-12-02):** Halo Express: own attachment tab (6 tabs), 33 effects in 7 categories, local collections, preview sheet, Send back only (stateful recipient games deferred); wire format unchanged.
- **D158 (2026-12-02):** Halo Effects Engine: catalog/resolver, registry of seeded choreographies, one script for picture, sound and haptics, playback coordinator, picker, optional `intensity`; D157 shows unchanged; namespace unchanged.
- **D154 (amended 2026-12-02, D159):** Attachment panel has 6 tabs (Gallery · File · Location · Express · Article · More); Poll lives exclusively in More → Create alongside List and Expenses.
- **D157 (2026-12-02, amends IMQ-7):** effects carry a sender-chosen seed (same show everywhere), play by themselves once per device (live, or first seen within 24 h), with synthesised sound (Ring/Silent switch) and sparse haptics.
- **D156 (2026-12-02, IMQ-6):** a ledger in an unencrypted chat is allowed after a one-time warning per chat.
- **D153, D155 (2026-12-02):** ADR-0028 accepted (`one.mbm.halo.interactive`); Interactive Messages ship in 1.0 (amends D122).
- **D152 (ADR-0027):** Halo builds the SDK FFI from source with a bindings-only patch; hosted in the private copy of `matrix-rust-components-swift` (framework in git, tag `26.11.17-halo.2`, SSH).
- **D146–D151:** App Review seeder, App Lock, opt-in Link previews, Low-priority chats / Mark all read, Notification keywords, Multi-select.

## 4. Modified files (this push)
- App: `AppRoot.swift`, `HaloApp.swift` (avatar Menu, switcher and Add Account sheets, notification routing), `Composition/AppServices.swift` (new: `AppServices`, `AppShell`), `SessionAssembly`, `NotificationsAssembly`, `CardsAssembly`, `BotsAssembly`, `ChatsAssembly`; `NotificationService.swift`; `ShareViewController.swift`; `UITests/HaloUITests.swift` (`testAccountsAddSwitchRemove`).
- HaloCore: `Accounts/WarmAccounts.swift` (new), `AccountRegistry` (HaloDomain), `SessionCoordinator`, `SessionKeychainRule`, `PushCoordinator`, `PushPort`, error copy; tests `WarmAccountsTests`, `SessionKeychainMigrationTests`, `AccountRegistryTests`, push tests.
- HaloApple: `SystemBadge.swift` (account-keyed `AttentionCache`), `ExtensionAccount.swift` (new), `AccountRegistryStore`, `SessionKeychain`, `AccountDataEraser`, `KeychainStore` (`AccountHash`), `UserNotificationCardReminders`, `MatrixSessionPort` (`close`, `activeStoreID`), `MatrixPushPort`, `HaloDatabase.deleteAccount`, `FeatureProfile/AccountSwitcherView.swift` (new); tests `MultiAccountAttentionTests` (new), `CardRemindersPerAccountTests`, eraser/registry/database tests, contract tests `pushersOfTwoAccounts`, `twoAccountsEncryptionAndRestore`.
- Docs: ADR-0031, architecture and feature MULTI_ACCOUNT, DECISION_LOG D181–D182, ROADMAP M26, OPEN_QUESTIONS, PUSH_NOTIFICATIONS, PERSISTENCE, SECURITY, MIGRATIONS.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **Several accounts checks run (2026-12-04, `feat/multi-account`):** HaloCore `swift test` (331 + 391 + …); HaloPlatformTests 79/79; `scripts/contract-test.sh twoAccountsEncryptionAndRestore pushersOfTwoAccounts` 2/2; UI tests `testAccountsAddSwitchRemove` (with the switcher audit), `testSignedInLaunchOpensOnChats`, `testLaunchShowsNoOfflineBanner`, `testSignedInRootScreensPassAccessibilityAudit` passed on the iPhone Air simulator; `scripts/prepush.sh` (results in the PR). Not run: two accounts on a phone, V-MA-1 memory/energy, a real push for a non-active account (APNs needs a device).
- **Several accounts known limits:** widget chat names come from the active account only; a cold account (beyond the 3 warm) syncs only on its pushes and iOS app refresh; `testAccountsAddSwitchRemove` needs a second account other than the one the simulator is signed in to (MULTI_ACCOUNT §8a).
- **Cards checks run (2026-12-03, `feat/cards`):** HaloCore `swift test` (incl. 18 `CardModuleTests`, 9 `CardCoordinatorTests`); `infra/test/run.sh interop cardLifecycleEncrypted cardLifecycleClear` 2/2 (V-CARD-1) and, after the shared send refactor, `interactiveListTickAndAssignment(Clear)`, `interactiveLedgerTwoAccounts`, `lifeShareRoundTripEncrypted` 4/4; `scripts/prepush.sh` with `HALO_UI_TESTS="testCardDesignerSendsCardAndCollectionShowsIt"` (results in the PR). Not run: two phones, Element (V-CARD-2), the history-lane card attachment on a real backlog, VoiceOver by hand.
- **Cards release review checks (2026-12-03):** HaloCore `swift test` 322 + 381 passed; HaloApple package tests HaloPersistence/HaloPlatform/FeatureCards/HaloMatrixAdapter/FeatureTimeline/HaloCardRendering passed (1,000 cards load in 0.12 s); `infra/test/run.sh interop` 13/13 (cards ×2 with a second device, lists ×3, ledger, LifeShare ×2, IMP adapter ×5); `testCardDesignerSendsCardAndCollectionShowsIt` with three accessibility audits passed; full `scripts/prepush.sh` (results in the PR).
- **Cards known limits (ADR-0030 Trade-offs, PROTOCOL §8):** client-side authorisation only (other clients show forged or edited steps as ordinary sentences); concurrent steps ordered by server timestamps; finished cards resync only when opened or refreshed; expiry reminders per device (one on each); collection closed while the phone is locked; drawn artwork only, one-time cards.
- **LifeShare checks run (2026-12-03, `feat/lifeshare`):** `scripts/prepush.sh` with `HALO_SIM="iPhone Air" HALO_UI_TESTS="testLifeShareCardInChatAndDashboardFromMoreMenu"`: every step passed (HaloCore 294+368+…, HaloApple package tests, app build, the UI test, gitleaks, swiftlint); its handoff step failed only because HANDOFF.md wasn't committed yet (this commit). `infra/test/run.sh interop lifeShareRoundTripEncrypted lifeShareRoundTripClear`: 2/2 passed (V-LIFE-1). Simulator by hand: dashboard, Health sheet (11 read types, declined → "nothing recorded"), timeline cards light/dark, "Updated" badge, newer-schema hint, malformed → body, location share to a dev room, settings. Not run: HealthKit with real data (no data on the simulator; V-LIFE-2 📱), Element X/Web (V-LIFE-3).
- **LifeShare founder items:** done 2026-12-03 (D161): HealthKit on the App ID — a Debug device build with `-allowProvisioningUpdates` got a new team profile (09:27) and the signed app carries `com.apple.developer.healthkit`; installed and launched on the iPhone 16 for V-LIFE-2. The founder's uncommitted Xcode edit on `main` (clinical records + background delivery) was discarded at their request; the portal may still allow both, which is harmless. Q-LIFE-PRIVACY and Q-LIFE-ELEMENTX decided. Still open: Q-LIFE-LIVE (live location not built, by founder instruction).
- **LifeShare known limits:** automatic sharing runs only when iOS gives Halo foreground or background-refresh time (no HealthKit background delivery entitlement); forwarding a LifeShare message forwards its body text.
- **IMQ-3 (founder decision needed):** M23-9 (cross-room index, Activity, bot-card replacement) is blocked on the IMQ-3 ADR decision before implementation starts.
- **iPhone 16 perf gap (open):** Device measures ~2× slower than its 2026-11-29 `f0ad401` baseline even at `f0ad401` (nominal thermal state, VPN off). Cause unknown; baseline not replaced ([MOTION_AUDIT.md](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`. Offering Halo's FFI patch upstream is IMQ-8.
- **`testMessageSearchOpensAHit` fails on `main` too:** on the `iPhone Air` as well (OUTSTANDING_ISSUES).
- **Halo Express (D159):** the PR `feat/express` awaits review/merge. `testExpressTabSendsEffectsAndMoreTabRollsDice` passed against the dev homeserver; it skips unless `TEST_RUNNER_HALO_UI_TEST_HOMESERVER/_USER/_PASSWORD` are exported (export only those three from `contract.env`: exporting the whole file also enables the OIDC/encryption contract tests in the package run). Stateful recipient interactions (pop the balloons, mystery gift, two-sided high five, shared celebration) are deferred: they need per-root IMP state ops (EFFECTS_ENGINE §5a). Contact sheets of every effect can be re-rendered with a throwaway `ImageRenderer` test over `EffectRenderer.draw` (not committed).
- **Device checks (📱):** M23 effects on two phones (same show for all 33 effects, the Express tab and Send back, sound/haptics in sync, silent switch on/off, with music playing; the Settings → Effects switches); list convergence on a second device of the same account; IMV-5 device check; IMV-4 rerun on a cool iPhone 16; NSE soak on a Release build; M17-4 1 h idle + `scale1000`; M18-10/App Lock; M19-6/8/10; M21-5 AC-UX-9; M21-8 iPad; M20-14/16/17/18.
- **Founder external (👤):** IMV-3 Element interop check; Fill `infra/review/review.env` & run `seed.py`/`check.py`; M18-6 OIDC on public server; M21-2; Q-KLIPY-PROD key; R-14 filtering entitlement; R-24 Sygnal/APNs deploy & TestFlight; legal/privacy/brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. **Founder review and merge of the Several accounts PR** (M26), and of the Cards PR (M25) if still open.
2. **Two accounts on the iPhone 16 (📱):** add, switch, remove; a push for the account not on screen (subtitle, tap switches, Reply sends from it); badge sums both; share extension picker; Founder: decide whether the V-MA-1 readings close it. Done on the iPhone 16 2026-12-04: V-MA-1 energy over an hour with three warm accounts (Power Profiler; CPU 0.05% → 0.07%, Wi-Fi 6.1 → 6.9 KB/min against one account; `testMemoryCheck5HoldIdle` with `TEST_RUNNER_HALO_MEMORY_CHECK_HOLD_MINUTES`); `testAccountsAddSwitchRemove` passed on the device (Debug); V-MA-1 memory 60.0 / 86.5 / 88.8 MB for one / two / three warm accounts (Release; the third account was empty), see OPEN_QUESTIONS. Rerun with `TEST_RUNNER_HALO_MEMORY_CHECK=1` and the second and third account variables on `testMemoryCheck1…4`; the dev server must be given by the Mac's LAN address, not `localhost`.
3. **M25-3 on two phones (📱)** and **V-CARD-2 (👤)**: see Cards notes in §5.
4. **V-LIFE-2 / V-LIFE-3**, then **IMQ-3** (M23-9) and the device/founder checks of §5.

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Branch: feat/multi-account (PR open: Several accounts M26, D181/D182). If merged, continue on main.
Accounts: AppShell (App/Composition/AppServices.swift) owns one AppRoot per account; extensions use ExtensionAccount;
unread counts are per account in AttentionCache (summed for the icon). Spec: docs/architecture/MULTI_ACCOUNT.md §8a.
Spec: docs/features/CARDS.md; wire: docs/cards/PROTOCOL.md; decision: docs/adr/0030-cards.md (base: IMP, ADR-0028).
Adding a card feature: rules in HaloDomain CardModule (+ CardModuleTests matrix), sends via CardCoordinator,
views in HaloCardRendering/FeatureCards; never a second source of truth (collection = card_event rows, derived).
Blocked on founder: IMQ-3 (M23-9), V-CARD-2, V-LIFE-3. Device checks: M25-3 and V-LIFE-2 (HANDOFF §6).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh (last line: "prepush: passed")
  UI tests need TEST_RUNNER_HALO_UI_TEST_HOMESERVER/_USER/_PASSWORD/_PEER_USER (mapped from the dev entries of contract.env).
- HALO_SIM="iPhone Air" infra/test/run.sh interop cardLifecycleEncrypted cardLifecycleClear
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
