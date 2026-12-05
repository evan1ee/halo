# Halo — Session Handoff

Last updated: 2026-12-05 · Branch: `main` (PRs #1–#148 merged; UI polish, Card Designer & 63 Effects pushed to `main`)

State and next steps only; history in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap** ([ROADMAP](docs/ROADMAP.md) §3): M0–M16 built; M17–M20 done except device/founder items.
  - **M21:** left M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱).
  - **M23 Interactive Messages & Express:** merged except M23-9 (waits on IMQ-3 👤); Express expanded to **63 effects** with text-free floating emblems and Style A element-formed message text; open: two phones (📱).
  - **M24 LifeShare:** merged; left V-LIFE-2 (📱) and V-LIFE-3 (👤).
  - **M25 Halo Cards** (D176, D177): Card Designer refined (pinned preview stage, grouped cards, expiry presets); M25-3 open: two phones (📱) and V-CARD-2 (👤).
  - **Lucky Wheel** (D197, PR #148 merged): inline-expandable chat card matching Sleep card.
  - **M26 Several accounts** (D181–D183, [ADR-0031](docs/adr/0031-multi-account.md)): merged (PR #145, PR #147 device check passed).
  - **M27 Halo Coin** (D185–D196, [ADR-0032](docs/adr/0032-halo-coin.md)): merged (PR #146); M27-6 behind DEBUG-only entry, awaits legal sign-off (👤).
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml`.

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Whole-app UI redesign, Card Designer polish & 63 Effects (`main`, 2026-12-05):**
  - `FeatureIconBadge` (8 WCAG AA/AAA tones, monochrome 50% optical glyph box, `LuckyWheelSymbol`) & `HaloGlassButtonStyle` (`.haloPrimary`/`.haloSecondary` Liquid Glass capsules swept app-wide; red destructive buttons kept).
  - Inline-expandable Lucky Wheel card; Composer More open app-drawer; Share tab full-bleed map behind floating glass rail/buttons.
  - Settings hub + 7 sub-pages + segmented storage bar; Room Info & User Profile floating `88 pt` hero + Liquid Glass quick-action strip; Timeline Poll/List/Ledger cards unified.
  - Card Designer refined: pinned artwork-backlit studio stage, grouped cards (`bgSecondary`/`bgElevated`), miniature templates, named artwork swatches, emoji clear, and `1 week`/`1 month`/`3 months` expiry presets.
  - Effects: text-free floating emoji emblem with soft radial glow, icon-only Liquid Glass Send back, Style A element-formed message text (`EffectTextFormation`, non-bold + uniform stride).
  - `EffectPicker`: pinned live preview with 30-char composer cap (wire keeps 200), plus **30 new effects** (**63 total** across 7 categories).
  - Fixed Swift 6 `PhotosPicker` concurrency warning (`RoomDetailsComponents`) and iOS 26 `UIWindow()` deprecation (`WebAuthSessionPresenter`); refreshed `visual-baselines.json`; installed on iPhone 17e.
- **Halo Coin, M27-2…6 and V-COIN-E2EE-1 (`feat/halo-coin`, 2026-12-04, D185–D196, PR #146):**
  - ADR-0032, `HaloDomain/Coin/` + swift-crypto 5.2.0, `MatrixCoinTransport`, `CoinService`, discovery marker (D193), IMP `manage.coin` card (D190), room rules & entry page (D194), Daylog/App Lock (D195–D196).
- **M26-7 device check on iPhone 16 (2026-12-04, PR #147):**
  - `testDeviceCheckM267PushBadgeShare` passed; fixed `AppRoot.isOnScreen` after account switch.

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D197), [docs/adr/README.md](docs/adr/README.md).
- **D197:** Lucky Wheel (`play.wheel` v1), now inline-expandable in timeline.
- **D194–D196:** Coin one ledger per room / entry page; Daylog/Cards/Points rows; one-d6 dice; App Lock.
- **D190–D193:** Coin founder answers (IMP `manage.coin`, `incomplete` ledger discovery marker, MSC4268 test-only, 10 s rebuild budget).
- **D185–D189:** Halo Coin encrypted timeline events, swift-crypto 5.2.0 in `HaloDomain` only (ADR-0032).
- **D184:** HANDOFF and ROADMAP size budgets, checked by `doc_budgets.py` (AGENTS.md §18).
- **D181–D183:** Several accounts (ADR-0031, 3 warm clients, per-account unread summed for badge).
- **D176–D177:** Halo Cards on IMP `give.card` (ADR-0030).
- **D160–D164:** LifeShare (ADR-0029).
- **D157–D159:** Halo Effects Engine & Express (now 63 effects, Style A element-formed message text).

## 4. Modified files (this push)
- `HaloDomain`: `EffectCatalog.swift` (30 new effects → 63 total, `EffectRequest.message` + inline-to-fullscreen promotion); `InteractiveMessageTests`.
- `HaloDesignSystem`: `FeatureIconBadge`, `HaloButtonStyle`, `EffectTextFormation`, `ExpandedA`/`B`, `EffectScript`/`Renderer`/`Player`/`Registry`, `LuckyWheelView`, shared state/media button polish.
  - Tests: `FeatureIconBadgeTests`, `HaloButtonStyleTests`, `EffectScriptTests`.
- `FeatureCards` & `HaloCardRendering`: `CardDesignerComponents`, `CardDesignerView`/`ViewModel`, `CardDetailView`, `CardArtwork`, `CardActionsView`; `FeatureCardsTests`, `CardDesignerComponentsTests`.
- Features & App: Settings hub/sub-pages (`SettingsSubpages`, `SettingsAssembly`), Room Info (`RoomDetailsComponents`), User Profile, Composer More/Share, text-free `EffectCardView`, pinned `EffectPicker`.
  - Plus: `WebAuthSessionPresenter` iOS 26 fix, `.xcstrings` catalogs, `HaloUITests`, updated `visual-baselines.json`, and button polish across `FeatureRoomList`/`Onboarding`/`LifeShare`/`Stickers`/`Coin`.
- Docs & scripts: `DESIGN_SYSTEM`, `CARDS`, `COMPOSER_PANELS`, `INTERACTIVE_MESSAGES`, `EFFECTS_ENGINE`, `ROOM_MANAGEMENT`, `SETTINGS`, `USER_PROFILES`, `ARCHITECTURE`, `ROADMAP`, `HANDOFF`, `scripts/check_localisation.py`.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **Checks run (this push):**
  - Scripts & security: `validate-docs`, `test_doc_budgets`, `check-boundaries`, `check-design-tokens`, `check_localisation`, `check-tls`, `gitleaks` (no leaks), `swiftlint --strict`.
  - Tests & builds: full `HaloCore` (412 tests in 50 suites), full `HaloApple-Package` incl. `HaloVisualRegressionTests` and 63-effect `EffectScriptTests`, `Halo-Debug` simulator & iPhone 17e builds + install.
- **Not run (this push):** live `HaloUITests` against `infra/dev` (including updated Settings/Wheel UI tests), contract/interop suites, or on-device two-phone effect verification.
- **Halo Coin:** open V-COIN-REBUILD-1 on iPhone 16 (📱), V-CRYPTO-LINUX-1 (Linux CI), legal sign-off on `docs/coin/LEGAL_COPY_DRAFT.md` (👤, M27-6); no repair after catch-up sync; `SearchMapper` Coin unit test missing.
- **Several accounts / Cards / LifeShare:** open two-phone Cards check (📱), V-CARD-2 (👤), V-LIFE-2 real HealthKit (📱), V-LIFE-3 Element (👤), Gallery limited access / iCloud-only / Face ID timing on device (D179).
- **IMQ-3 (👤):** blocks M23-9. **iPhone 16 perf gap:** ~2× vs `f0ad401` baseline ([MOTION_AUDIT](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`; FFI patch upstream is IMQ-8.
- **`testMessageSearchOpensAHit`** fails on `main` (OUTSTANDING_ISSUES); **Halo Express:** stateful recipient effects deferred (EFFECTS_ENGINE §5a).
- **UI tests against dev server:** export only `TEST_RUNNER_HALO_UI_TEST_*` variables, never whole `contract.env`.
- **Device checks (📱):**
  - M23 effects on two phones; list convergence on second device; IMV-5; IMV-4 on cool iPhone 16; NSE soak (Release).
  - M17-4 1 h idle + `scale1000`; M18-10/App Lock; M19-6/8/10; M21-5 AC-UX-9; M21-8 iPad; M20-14/16/17/18.
- **Founder external (👤):** IMV-3 Element; `infra/review/review.env` (`seed.py`/`check.py`); M18-6 OIDC; M21-2; Q-KLIPY-PROD; R-14 entitlement; R-24 Sygnal/APNs/TestFlight; legal/privacy/brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. **Run `HaloUITests`** against `infra/dev` (`testLuckyWheel`, Settings tests, `testCardDesignerSendsCardAndCollectionShowsIt`, `testExpressTabSendsEffectsAndMoreTabRollsDice`).
2. **Halo Coin (M27-6):** personal ledger view polish + founder legal sign-off (`docs/coin/LEGAL_COPY_DRAFT.md`).
3. **Device & interop checks:** M23 effects & M25-3 Cards on two phones (📱), V-CARD-2 (👤), V-LIFE-2 (📱), V-LIFE-3 (👤).
4. **M23-9:** awaits founder decision on IMQ-3 (👤).

## 7. Next Session Prompt
```text
Read AGENTS.md, HANDOFF.md, and docs/ROADMAP.md (§1–§3).

Branch: main (UI redesign, Card Designer polish, text-free effect emblems, Style A element-formed effect text, and 63 effects are pushed).
Key docs: docs/design/DESIGN_SYSTEM.md, docs/features/CARDS.md, docs/interactive-message/EFFECTS_ENGINE.md, docs/features/SETTINGS.md, docs/features/ROOM_MANAGEMENT.md.

Next tasks (HANDOFF §6):
1. Run HaloUITests against infra/dev for the touched flows (Settings hub, inline Lucky Wheel, Card Designer, Express 63 effects + element-formed text).
2. Continue M27-6 (Halo Coin personal ledger; wallet stays DEBUG-only until founder legal sign-off) or remaining device checks (HANDOFF §5).

Checks before push:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
