# Halo — Session Handoff

Last updated: 2026-12-04 · Branch: `feat/halo-coin` (PR open: Halo Coin M27; PRs #1–#145 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap** ([ROADMAP](docs/ROADMAP.md) §3): M0–M16 built; M17–M20 done except device/founder items.
  - **M21:** left M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱).
  - **M23 Interactive Messages:** merged except M23-9, which waits for the founder's IMQ-3 decision.
  - **M24 LifeShare:** merged; left V-LIFE-2 (📱) and V-LIFE-3 (👤).
  - **M25 Halo Cards** (D176, D177): `feat/cards`, PR open; M25-3 open: two phones (📱) and V-CARD-2 (👤).
  - **M26 Several accounts** (D181–D183, [ADR-0031](docs/adr/0031-multi-account.md)): merged (PR #145); M26-7 open: two accounts on a phone by hand (📱).
  - **M27 Halo Coin** (D185–D190, [ADR-0032](docs/adr/0032-halo-coin.md)): `feat/halo-coin`, PR open; M27-1…4 built; M27-5 and M27-6 open.
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`). Both phones have the PR's Release build (dev push settings) installed.
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml`. Linux CI on the Coin PR is the first run of V-CRYPTO-LINUX-1.

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Halo Coin, M27-2…4 (`feat/halo-coin`, 2026-12-04, D188–D190, [coin/CLIENT.md](docs/coin/CLIENT.md)):**
  - Transport `MatrixCoinTransport` (queued raw send, encrypted rooms only, ledger read via `/relations` + forward timeline).
  - Sending device from the SDK's debug dump (D188); V-COIN-DEVICE-1 passed in `coinLedgerEncrypted`.
  - Projection `coin_event` and `coin_outbox` in `search-index.sqlite` schema 4; Coin listeners and history filter in the lanes.
  - `CoinService` per account (started by `MessageSearchEngine`): settles the oldest intent on a complete ledger, one entry in flight.
  - Founder answers (D190): notify `m.text` per transfer, `not_member` reject, degraded ledgers wait, draft legal copy.
- **Halo Coin, Phase 1 (`feat/halo-coin`, 2026-12-04, D185–D187, M27-1):** founder brief "HCP v1.0" plus answers K1–K9.
  - Feasibility audit, ADR-0032 and the normative [coin/PROTOCOL.md](docs/coin/PROTOCOL.md) (four encrypted event types, coordinator hash chain).
  - Pure domain in `HaloDomain/Coin/`: `CanonicalJSON` (RFC 8785 subset), `CoinHash`, `CoinWire`, `CoinReducer`, `CoinPersonalLedger`.
  - swift-crypto 5.2.0 in `HaloDomain` only; the boundary check allows `Crypto`, refuses CryptoKit/CryptoExtras.
  - Leave and rejoin recorded as Q-COIN-LEAVE; V-COIN-E2EE-1 now covers rejoin and the SDK's history sharing.
  - The branch was renumbered from D183–D185 when PR #145 took those IDs.
- **Several accounts on the iPhone 16 (2026-12-04, PR #145):**
  - `testAccountsAddSwitchRemove` passed on the phone.
  - V-MA-1 measured, and passed by the founder (D183): idle memory 60 MB for one account, 85–110 MB for three; one hour idle with three accounts against one: CPU 0.05% → 0.07%, Wi-Fi 6.1 → 6.9 KB/min.
  - Reusable checks: `testMemoryCheck1…5` (OPEN_QUESTIONS V-MA-1).
- **Several accounts (`feat/multi-account`, 2026-12-04, D181/D182, M26):** design in [architecture/MULTI_ACCOUNT.md](docs/architecture/MULTI_ACCOUNT.md) (as built: §8a).
  - Built:
    - per-account pushers and one-account erase;
    - Keychain `session.v2.<hash>`, with the legacy item mirrored for one release;
    - an account registry in the App Group;
    - `AppServices`/`AppShell`/`AppRoot` scopes with 3 warm clients;
    - a switcher on the avatar (hold) and an Add Account sheet;
    - an account-keyed `AttentionCache` with a summed badge;
    - the NSE and share extension pick the account (`ExtensionAccount`);
    - notification taps and actions, and background refresh, run per account;
    - parked accounts sync every 5 min.
  - Fixed: dismissing the Add Account sheet could close the account just added.
  - `check_boundaries.py` now allows `AppServices` and `AppShell` beside `AppRoot`.
## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D190), [docs/adr/README.md](docs/adr/README.md).
- **D190:** Coin founder answers: transfer notice, `not_member`, `incomplete` after rejoin, legal copy drafted behind a debug flag.
- **D188–D189:** Coin device from the SDK debug dump until an FFI accessor; client architecture (CLIENT.md).
- **D187:** swift-crypto 5.2.0 (exact) in `HaloDomain` only, for SHA-256; RFC 8785 stays Halo's own code.
- **D186:** the Coin config is an encrypted timeline event, never room state (the SDK build doesn't encrypt state).
- **D185:** Halo Coin: new event types, one pinned coordinator per epoch, fork freezes, encrypted rooms only, integers ≤ 2^53−1, community points only (ADR-0032).
- **D184:** HANDOFF and ROADMAP size budgets, checked by `doc_budgets.py`; trims keep every open item (AGENTS.md §18).
- **D183:** V-MA-1 passes; the cap of 3 warm clients stays.
- **D182:** account switcher on the avatar; unread counts per account, summed for the icon; notifications and the share extension pick the account.
- **D181:** several accounts: one scope per account, 3 warm clients, parked accounts sync every 5 min, named notifications only for a non-active account (ADR-0031).
- **D178–D180:** own Gallery grid; App Lock asks by itself; Sign-out-style destructive alerts.
- **D176–D177:** Halo Cards on IMP `give.card`, derived `card_event` index, resync from relations (ADR-0030).
- **D160–D164:** LifeShare on `one.mbm.halo.life.*` (ADR-0029); Share tab replaces Location; sleep score.
- **D165–D175:** composer and Express panel polish.
- **D152–D159:** patched SDK build (ADR-0027), Interactive Message Protocol (ADR-0028), Effects Engine, Halo Express.
- **D146–D151:** App Review seeder, App Lock, opt-in link previews, low-priority chats and mark all read, notification keywords, multi-select.

## 4. Modified files (this push)
- Coin domain: `HaloDomain/Coin/` `CoinTransport`, `CoinIndex`, `CoinOutbox`, `CoinSettler`, `CoinNotice`; `CoinReducer` (duplicates); `SearchModels`, `SearchPort`.
- Application: `HaloApplication/Coin/CoinService.swift` (new), `SearchIndexer` (Coin lane and repair), `MessageSearchEngine` (`Coin`).
- Adapter: `HaloMatrixAdapter/Coin/` (new), `Search/MatrixMessageIndexSource`, `Search/SearchMapper`. Persistence: `SearchIndexStore` (schema 4).
- App: `App/AppRoot.swift`, `App/Composition/CoinAssembly.swift` (new). Test support: `HaloTestSupport/Coin/` (new), `FakeSearchIndex`.
- Tests: `CoinSettlerTests`, `CoinProjectionTests`, `CoinTransportTests`, `CoinServiceTests`, `SearchIndexerCoinTests`, `SearchIndexCoinTests`,
  `CoinEventExtractorTests`, `CoinContractTests` (3 interop tests).
- Docs: `docs/coin/CLIENT.md` (new), PROTOCOL (duplicates, `not_member`), DATA_MODELS §3b, MIGRATIONS, DECISION_LOG D188–D190, OPEN_QUESTIONS, ROADMAP M27.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **Halo Coin:**
  - Checks run: HaloCore `swift test` (59 Coin tests in 9 suites), HaloApple Coin store and extractor tests, the app build,
    `infra/test/run.sh interop coinServiceSettles coinLedgerEncrypted coinRefusedInClearRoom` 3/3, `scripts/prepush.sh` (result in the push).
  - Not built: an open room's timeline doesn't admit Coin types; no repair after a catch-up sync; no unit test of `SearchMapper`'s Coin items.
  - Open: V-COIN-E2EE-1, V-COIN-FED-1 (M27-5), V-COIN-REBUILD-1, V-CRYPTO-LINUX-1 (Linux CI on the PR); legal sign-off on the draft copy (👤, M27-6).
- **Several accounts:**
  - Checks run: HaloCore and HaloPlatform suites, the contract tests `twoAccountsEncryptionAndRestore` and `pushersOfTwoAccounts`, `testAccountsAddSwitchRemove` (simulator and iPhone 16), V-MA-1, and `scripts/prepush.sh`.
  - Not run: a real push for a non-active account, the summed badge, and the share-extension picker on a phone.
  - Limits are in MULTI_ACCOUNT §8a. Device runs need the dev server given by the Mac's LAN address, not `localhost`.
- **Cards:**
  - V-CARD-1 passed. Checks: `infra/test/run.sh interop` 13/13, the card UI test with three audits, `prepush.sh`.
  - Not run: two phones, Element (V-CARD-2), VoiceOver by hand.
  - Limits: ADR-0030 Trade-offs, PROTOCOL §8.
  - Not checked on a device: Gallery limited access, iCloud-only originals, and a large library; Face ID timing on arrival (D179).
- **LifeShare:**
  - V-LIFE-1 passed; Q-LIFE-PRIVACY and Q-LIFE-ELEMENTX decided (D161). Not run: real HealthKit data (V-LIFE-2 📱), Element X/Web (V-LIFE-3).
  - Limits: automatic sharing runs only in foreground or background-refresh time (no HealthKit background delivery); forwarding forwards the body text. Q-LIFE-LIVE: live location not built (founder).
- **IMQ-3 (👤):** blocks M23-9.
- **iPhone 16 perf gap:** about 2× slower than its 2026-11-29 `f0ad401` baseline, even at `f0ad401`; cause unknown ([MOTION_AUDIT](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`; offering Halo's FFI patch is IMQ-8.
- **`testMessageSearchOpensAHit`** fails on `main` too (OUTSTANDING_ISSUES).
- **Halo Express:** stateful recipient effects are deferred (EFFECTS_ENGINE §5a).
- **UI tests against the dev server:** export only the `TEST_RUNNER_HALO_UI_TEST_*` variables they need, never the whole `contract.env`; the whole file also turns on the OIDC and encryption contract tests in the package run.
- **Device checks (📱):**
  - M23 effects on two phones; list convergence on a second device; IMV-5; IMV-4 on a cool iPhone 16; NSE soak on a Release build.
  - M17-4 1 h idle + `scale1000`; M18-10 and App Lock; M19-6/8/10; M21-5 AC-UX-9; M21-8 iPad; M20-14/16/17/18.
- **Founder external (👤):**
  - IMV-3 Element check; `infra/review/review.env` with `seed.py`/`check.py`; M18-6 OIDC on a public server; M21-2.
  - Q-KLIPY-PROD key; R-14 entitlement; R-24 Sygnal/APNs deploy and TestFlight; legal, privacy and brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. **Halo Coin:** M27-6 wallet behind a debug-only flag with draft copy (D190), then M27-5 federation (V-COIN-FED-1).
   The PR stays open while M27 lands on the same branch (D75); merge `main` in if it moves.
2. **Founder review and merge of the Cards PR** (M25) if still open.
3. **M26-7 on the iPhone 16 (📱):**
   - a push for the account not on screen (subtitle; a tap switches; Reply sends from it);
   - the badge sums both accounts;
   - the share-extension account picker.
4. **M25-3 on two phones (📱)** and **V-CARD-2 (👤)**.
5. **V-LIFE-2 / V-LIFE-3**, then **IMQ-3** (M23-9) and the device and founder checks of §5.

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Branch: feat/halo-coin (PR open: M27 Halo Coin, D185–D190). Wire: docs/coin/PROTOCOL.md; client: docs/coin/CLIENT.md.
Coin rules live only in HaloDomain/Coin (CoinReducer is the single source; the projection and UI derive from it).
Next: M27-6 wallet behind a debug flag (D190), then M27-5 (HANDOFF §6). Several accounts (M26) is merged.
Accounts: AppShell (App/Composition/AppServices.swift) owns one AppRoot per account; extensions use ExtensionAccount;
unread counts are per account in AttentionCache (summed for the icon). Spec: docs/architecture/MULTI_ACCOUNT.md §8a.
Cards: docs/features/CARDS.md, docs/cards/PROTOCOL.md, ADR-0030; rules in HaloDomain CardModule, sends via
CardCoordinator; the collection is derived card_event rows, never a second source of truth.
Blocked on founder: IMQ-3 (M23-9), V-CARD-2, V-LIFE-3. Device checks: HANDOFF §6.

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh (last line: "prepush: passed")
  UI tests need TEST_RUNNER_HALO_UI_TEST_* variables mapped from the dev entries of contract.env (HANDOFF §5).
- Touched contract tests: scripts/contract-test.sh <names> or infra/test/run.sh interop <names>
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
