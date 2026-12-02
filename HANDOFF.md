# Halo — Session Handoff

Last updated: 2026-12-02 · Branch: `feat/express` (PR open, see §1; PRs #1–#138 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 built. M17–M20 non-device/non-founder tasks merged (M17-5 baseline closed). **M21 in progress:** M21-1/3/4/6/7/9 merged; left: M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱); M21-10 skipped (founder). Architecture audit P1/P2 + scale gate (#12) closed. **M23 Interactive Messages:** M23-1…M23-8 merged in PR #137 (`26.11.17-halo.2` patched SDK, D152–D157) and polished on `main` (duplicate Poll tab removed from the attachment bar, More tab & interactive cards/sheets refined). M23-9 awaits the founder's IMQ-3 decision (bot-card replacement ADR). **M23-10 Halo Effects Engine** merged (PR #138, D158). **M23-11 Halo Express** built on `feat/express` (D159): Express tab, 33 effects, preview sheet, Send back; PR open.
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices: iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml` (iOS Simulator + `HaloUITests`).

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Halo Express (`feat/express`, 2026-12-02, D159, M23-11):** effects moved from More into their own **Express** tab (`ExpressTab`: search, shelves Featured/Favorites/Recent/7 categories/9 collections, grid; long press = Send Now/favourite); `EffectPicker` is now one effect's preview sheet (description, related effects, intensity, message, Send); effect cards from others offer **Send back**. 22 new effects on the engine (`Library/Express/`: Celebrate, Love, Fun, Mood, Nature, Magic, Support) with new renderer shapes (heart, bubble, butterfly, drop, ring, burst, bolt, ray, ribbon, leaf) and voices (thunder, zap, fizz, clap, boing, fanfare, rain, lullaby); heart rain and hug gain drawn hearts. Frames of every effect were rendered and checked by eye (rain, champagne, slap, high five, lightning tuned).
- **Halo Effects Engine (`feat/effects-engine`, 2026-12-02, D158, M23-10):** effects rebuilt as one engine ([EFFECTS_ENGINE](docs/interactive-message/EFFECTS_ENGINE.md)): `EffectCatalog`/`EffectResolver` (HaloDomain), `EffectRegistry` + `Library/` choreographies on a seeded `EffectStage`, `EffectScript`, `EffectRenderer`, `EffectAudioEngine`, `EffectHapticsEngine` (HaloDesignSystem), `EffectPlaybackCoordinator`, `EffectPicker`, inline playback in the card (FeatureTimeline); Settings → Effects (sound, haptics). The four D157 effects give bit-identical shows (golden test); new: heart rain, hug, star shower, cherry blossom, balloons, snow, inline sparkles. Optional `intensity` in the root (normal omitted). Tap on a playing card stops it; leaving the room or the foreground cancels shows.
- **Interactive Messages UX & UI polish + single Poll entry (`main`, 2026-12-02):** removed the duplicate Poll tab (5-tab bar, amends D154); redesigned `MoreTab`, effect/dice/list/ledger cards; list and ledger sheets hosted at `TimelineView` (`activeSheet`).

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D159), [docs/adr/README.md](docs/adr/README.md).
- **D159 (2026-12-02):** Halo Express: own attachment tab (6 tabs), 33 effects in 7 categories, local collections, preview sheet, Send back only (stateful recipient games deferred); wire format unchanged.
- **D158 (2026-12-02):** Halo Effects Engine: catalog/resolver, registry of seeded choreographies, one script for picture, sound and haptics, playback coordinator, picker, optional `intensity`; D157 shows unchanged; namespace unchanged.
- **D154 (amended 2026-12-02, D159):** Attachment panel has 6 tabs (Gallery · File · Location · Express · Article · More); Poll lives exclusively in More → Create alongside List and Expenses.
- **D157 (2026-12-02, amends IMQ-7):** effects carry a sender-chosen seed (same show everywhere), play by themselves once per device (live, or first seen within 24 h), with synthesised sound (Ring/Silent switch) and sparse haptics.
- **D156 (2026-12-02, IMQ-6):** a ledger in an unencrypted chat is allowed after a one-time warning per chat.
- **D153, D155 (2026-12-02):** ADR-0028 accepted (`one.mbm.halo.interactive`); Interactive Messages ship in 1.0 (amends D122).
- **D152 (ADR-0027):** Halo builds the SDK FFI from source with a bindings-only patch; hosted in the private copy of `matrix-rust-components-swift` (framework in git, tag `26.11.17-halo.2`, SSH).
- **D146–D151:** App Review seeder, App Lock, opt-in Link previews, Low-priority chats / Mark all read, Notification keywords, Multi-select.

## 4. Modified files (this push)
- Domain: `HaloCore/Sources/HaloDomain/Interactive/EffectCatalog.swift` (22 IDs, 7 categories, `featured`, `EffectCollection`/`collections`).
- Engine: `HaloDesignSystem/Components/Effects/Engine/` (`EffectScript` kinds/cues/`bob`/`points`, `EffectRenderer` shapes, `EffectAudioEngine` voices, `EffectHapticsEngine` shapes, `EffectRegistry`), `Library/Express/` (new: `Celebrate`, `Love`, `Fun`, `Mood`, `Nature`, `Magic`, `Support`), `Library/HeartRain.swift`, `Library/Hug.swift`.
- Feature: `FeatureTimeline/ExpressTab.swift` (new), `EffectPicker.swift`, `EffectViews.swift` (names, summaries, categories, collections, search; Send back), `ComposerPanels.swift`, `InteractivePanel.swift`, `InteractiveCardViews.swift`; String Catalog.
- Tests: `HaloDomainTests/InteractiveMessageTests` (`expressCatalog`), `FeatureTimelineTests/InteractiveTimelineTests` (`expressSearch`), `HaloDesignSystemTests/EffectScriptTests` (calm set), `ios/UITests/HaloUITests.swift` (`testExpressTabSendsEffectsAndMoreTabRollsDice`).
- Docs: `docs/interactive-message/EFFECTS_ENGINE.md`, `PROTOCOL.md`; `docs/features/COMPOSER_PANELS.md` (§7c), `INTERACTIVE_MESSAGES.md`; `docs/DECISION_LOG.md` (D159), `docs/ROADMAP.md` (M23-11), `HANDOFF.md`.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **IMQ-3 (founder decision needed):** M23-9 (cross-room index, Activity, bot-card replacement) is blocked on the IMQ-3 ADR decision before implementation starts.
- **iPhone 16 perf gap (open):** Device measures ~2× slower than its 2026-11-29 `f0ad401` baseline even at `f0ad401` (nominal thermal state, VPN off). Cause unknown; baseline not replaced ([MOTION_AUDIT.md](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`. Offering Halo's FFI patch upstream is IMQ-8.
- **`testMessageSearchOpensAHit` fails on `main` too:** on the `iPhone Air` as well (OUTSTANDING_ISSUES).
- **Halo Express (D159):** the PR `feat/express` awaits review/merge. `testExpressTabSendsEffectsAndMoreTabRollsDice` passed against the dev homeserver; it skips unless `TEST_RUNNER_HALO_UI_TEST_HOMESERVER/_USER/_PASSWORD` are exported (export only those three from `contract.env`: exporting the whole file also enables the OIDC/encryption contract tests in the package run). Stateful recipient interactions (pop the balloons, mystery gift, two-sided high five, shared celebration) are deferred: they need per-root IMP state ops (EFFECTS_ENGINE §5a). Contact sheets of every effect can be re-rendered with a throwaway `ImageRenderer` test over `EffectRenderer.draw` (not committed).
- **Device checks (📱):** M23 effects on two phones (same show for all 33 effects, the Express tab and Send back, sound/haptics in sync, silent switch on/off, with music playing; the Settings → Effects switches); list convergence on a second device of the same account; IMV-5 device check; IMV-4 rerun on a cool iPhone 16; NSE soak on a Release build; M17-4 1 h idle + `scale1000`; M18-10/App Lock; M19-6/8/10; M21-5 AC-UX-9; M21-8 iPad; M20-14/16/17/18.
- **Founder external (👤):** IMV-3 Element interop check; Fill `infra/review/review.env` & run `seed.py`/`check.py`; M18-6 OIDC on public server; M21-2; Q-KLIPY-PROD key; R-14 filtering entitlement; R-24 Sygnal/APNs deploy & TestFlight; legal/privacy/brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. **Merge the Halo Express PR** once CI is green (M23-11, D159); then the two-phone effect check (📱) closes M23-10/M23-11. iPhone 16 (2026-12-02): 0 hitches per show for normal fireworks, epic fireworks and epic Fired Up (`test7EffectHitches`, `test7bEpicEffectHitches`, `test7cEpicExpressHitches`; they find the effect with Express search; the phone ran warm to serious).
2. **IMQ-3 decision (👤):** decide the bot-card replacement ADR path to unblock M23-9.
3. **M23 device & founder checks (📱/👤):** second-device list convergence, IMV-5 on device, IMV-3 in Element, cool iPhone 16 IMV-4 rerun, Release NSE soak.
4. **Perf investigation:** explain the ~2× iPhone 16 perf gap vs `f0ad401` (`scripts/perf.py --device 00008140-000222592ED0801C --label small --tests test1ColdStart test2RoomOpen`).

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Branch: feat/express (PR open: Halo Express, M23-11, D159; see docs/interactive-message/EFFECTS_ENGINE.md, COMPOSER_PANELS §7c).
If the PR is merged, continue on main. Adding an effect: EFFECTS_ENGINE.md §4.
Blocked on founder: IMQ-3 (bot-card replacement ADR) before M23-9 starts; device/founder checks in HANDOFF §5.
Open perf item: explain why iPhone 16 is ~2x slower than its f0ad401 baseline (HANDOFF §5, MOTION_AUDIT.md).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh (read the log's last line: "prepush: passed")
- scripts/contract-test.sh <touched contracts>
- Effect perf on the iPhone 16: scripts/perf.py --device 00008140-000222592ED0801C --label small --tests test7EffectHitches test7bEpicEffectHitches
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
