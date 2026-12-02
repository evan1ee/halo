# Halo — Session Handoff

Last updated: 2026-12-02 · Branch: `feat/effects-engine` (PR open, see §1; PRs #1–#137 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 built. M17–M20 non-device/non-founder tasks merged (M17-5 baseline closed). **M21 in progress:** M21-1/3/4/6/7/9 merged; left: M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱); M21-10 skipped (founder). Architecture audit P1/P2 + scale gate (#12) closed. **M23 Interactive Messages:** M23-1…M23-8 merged in PR #137 (`26.11.17-halo.2` patched SDK, D152–D157) and polished on `main` (duplicate Poll tab removed from the attachment bar, More tab & interactive cards/sheets refined). M23-9 awaits the founder's IMQ-3 decision (bot-card replacement ADR). **M23-10 Halo Effects Engine (D158)** built on `feat/effects-engine` (PR below). Details: [docs/ROADMAP.md](docs/ROADMAP.md), [docs/development/ROADMAP_NOTES.md](docs/development/ROADMAP_NOTES.md).
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices: iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml` (iOS Simulator + `HaloUITests`).

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Halo Effects Engine (`feat/effects-engine`, 2026-12-02, D158, M23-10):** effects rebuilt as one engine ([EFFECTS_ENGINE](docs/interactive-message/EFFECTS_ENGINE.md)): `EffectCatalog`/`EffectResolver` (HaloDomain), `EffectRegistry` + `Library/` choreographies on a seeded `EffectStage`, `EffectScript`, `EffectRenderer`, `EffectAudioEngine`, `EffectHapticsEngine` (HaloDesignSystem), `EffectPlaybackCoordinator`, `EffectPicker`, inline playback in the card (FeatureTimeline); Settings → Effects (sound, haptics). The four D157 effects give bit-identical shows (golden test); new: heart rain, hug, star shower, cherry blossom, balloons, snow, inline sparkles. Optional `intensity` in the root (normal omitted). Tap on a playing card stops it; leaving the room or the foreground cancels shows.
- **Interactive Messages UX & UI polish + single Poll entry (`main`, 2026-12-02):** removed the duplicate Poll tab (5-tab bar, amends D154); redesigned `MoreTab`, effect/dice/list/ledger cards; list and ledger sheets hosted at `TimelineView` (`activeSheet`).
- **M23 Interactive Messages (PR #137, merged 2026-12-02):** patched SDK `26.11.17-halo.2` (D152/ADR-0027), IMP v1 domain/coordinator/adapter (D153–D155), dice/effects/lists/ledgers (M23-1…M23-8, D156), and seeded celebration effects with autoplay, synthesised sound and sparse haptics (D157).

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D158), [docs/adr/README.md](docs/adr/README.md).
- **D158 (2026-12-02):** Halo Effects Engine: catalog/resolver, registry of seeded choreographies, one script for picture, sound and haptics, playback coordinator, picker, optional `intensity`; D157 shows unchanged; namespace unchanged.
- **D154 (amended 2026-12-02):** Attachment panel has 5 tabs (Gallery · File · Location · Article · More); Poll lives exclusively in More → Create alongside List and Expenses so it isn't shown in two places.
- **D157 (2026-12-02, amends IMQ-7):** effects carry a sender-chosen seed (same show everywhere), play by themselves once per device (live, or first seen within 24 h), with synthesised sound (Ring/Silent switch) and sparse haptics.
- **D156 (2026-12-02, IMQ-6):** a ledger in an unencrypted chat is allowed after a one-time warning per chat.
- **D153, D155 (2026-12-02):** ADR-0028 accepted (`one.mbm.halo.interactive`); Interactive Messages ship in 1.0 (amends D122).
- **D152 (ADR-0027):** Halo builds the SDK FFI from source with a bindings-only patch; hosted in the private copy of `matrix-rust-components-swift` (framework in git, tag `26.11.17-halo.2`, SSH).
- **D146–D151:** App Review seeder, App Lock, opt-in Link previews, Low-priority chats / Mark all read, Notification keywords, Multi-select.

## 4. Modified files (this push)
- Domain/application: `HaloCore/Sources/HaloDomain/Interactive/EffectCatalog.swift` (new), `EffectModule.swift`, `Ports/PreferencesPort.swift`; `HaloApplication/Timeline/InteractiveMessageCoordinator.swift`, `Account/PreferencesStore.swift`.
- Engine: `HaloApple/Sources/HaloDesignSystem/Components/Effects/Engine/` (`EffectPlayer`, `EffectScript`, `EffectStage`, `EffectRegistry`, `EffectRenderer`, `EffectAudioEngine`, `EffectHapticsEngine`), `Effects/Library/` (11 choreographies).
- Feature: `FeatureTimeline/EffectPlaybackCoordinator.swift`, `EffectPicker.swift`, `EffectViews.swift` (new), `TimelineInteractiveModel.swift`, `InteractivePanel.swift`, `InteractiveCardViews.swift`, `TimelineView.swift`, `TimelineViewModel.swift`; `FeatureSettings/SettingsView.swift`; `HaloPlatform/UserDefaultsPreferencesStore.swift`; String Catalogs.
- Tests: `HaloDomainTests/InteractiveMessageTests`, `HaloApplicationTests/ChatsRouterTests`, `HaloDesignSystemTests/EffectScriptTests`, `FeatureTimelineTests/InteractiveTimelineTests`, `HaloPlatformTests/UserDefaultsPreferencesStoreTests`, `ios/UITests/HaloUITests.swift`, `HaloPerformanceTests.swift` (`test7bEpicEffectHitches`), `scripts/perf.py`.
- Docs: `docs/interactive-message/EFFECTS_ENGINE.md` (new), `PROTOCOL.md`, `ARCHITECTURE.md`, `RISKS_AND_DECISIONS.md`, `PRODUCT_OVERVIEW.md`; `docs/features/INTERACTIVE_MESSAGES.md`, `SETTINGS.md`; `docs/DECISION_LOG.md`, `docs/ROADMAP.md`, `HANDOFF.md`.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **IMQ-3 (founder decision needed):** M23-9 (cross-room index, Activity, bot-card replacement) is blocked on the IMQ-3 ADR decision before implementation starts.
- **iPhone 16 perf gap (open):** Device measures ~2× slower than its 2026-11-29 `f0ad401` baseline even at `f0ad401` (nominal thermal state, VPN off). Cause unknown; baseline not replaced ([MOTION_AUDIT.md](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`. Offering Halo's FFI patch upstream is IMQ-8.
- **`testMessageSearchOpensAHit` fails on `main` too:** on the `iPhone Air` as well (OUTSTANDING_ISSUES).
- **Effects engine (D158):** the PR `feat/effects-engine` awaits review/merge. `RoomListPlaceholderTests.appearsOnlyWhenLoadingTakesAWhile` was timing-flaky in full-target runs; made robust in this push (judges real elapsed time). The picker uses design tokens only (`check-design-tokens.sh`).
- **Device checks (📱):** M23 effects on two phones (same show for old and new effects, sound/haptics in sync, silent switch on/off, with music playing; the Settings → Effects switches); list convergence on a second device of the same account; IMV-5 device check; IMV-4 rerun on a cool iPhone 16; NSE soak on a Release build; M17-4 1 h idle + `scale1000`; M18-10/App Lock; M19-6/8/10; M21-5 AC-UX-9; M21-8 iPad; M20-14/16/17/18.
- **Founder external (👤):** IMV-3 Element interop check; Fill `infra/review/review.env` & run `seed.py`/`check.py`; M18-6 OIDC on public server; M21-2; Q-KLIPY-PROD key; R-14 filtering entitlement; R-24 Sygnal/APNs deploy & TestFlight; legal/privacy/brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. **Merge the effects engine PR** once CI is green (M23-10, D158); then the two-phone effect check (📱) closes M23-10.
2. **IMQ-3 decision (👤):** decide the bot-card replacement ADR path to unblock M23-9.
3. **M23 device & founder checks (📱/👤):** second-device list convergence, IMV-5 on device, IMV-3 in Element, cool iPhone 16 IMV-4 rerun, Release NSE soak.
4. **Perf investigation:** explain the ~2× iPhone 16 perf gap vs `f0ad401` (`scripts/perf.py --device 00008140-000222592ED0801C --label small --tests test1ColdStart test2RoomOpen`).

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Branch: feat/effects-engine (PR open: Halo Effects Engine, M23-10, D158; see docs/interactive-message/EFFECTS_ENGINE.md).
If the PR is merged, continue on main. Adding an effect: EFFECTS_ENGINE.md §4.
Blocked on founder: IMQ-3 (bot-card replacement ADR) before M23-9 starts; device/founder checks in HANDOFF §5.
Open perf item: explain why iPhone 16 is ~2x slower than its f0ad401 baseline (HANDOFF §5, MOTION_AUDIT.md).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh (read the log's last line: "prepush: passed")
- scripts/contract-test.sh <touched contracts>
- Effect perf on the iPhone 16: scripts/perf.py --device 00008140-000222592ED0801C --label small --tests test7EffectHitches test7bEpicEffectHitches
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
