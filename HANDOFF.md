# Halo — Session Handoff

Last updated: 2026-12-03 · Branch: `feat/lifeshare-composer` (PR open, see §1; PRs #1–#141 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 built. M17–M20 non-device/non-founder tasks merged. **M21 in progress:** left M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱). **M23 Interactive Messages:** M23-1…M23-8, M23-10 (D158) and M23-11 Halo Express (PR #139, D159) merged; M23-9 awaits the founder's IMQ-3 decision. **M24 LifeShare** (D160, [ADR-0029](docs/adr/0029-lifeshare.md)) merged (PR #140); founder answers D161. **M24-7** (D163) and **M24-8** (D164) on `feat/lifeshare-composer`, PR #142 open: the attachment panel's Share tab (Location + LifeShare) and the sleep score. Left in M24: V-LIFE-2 (📱, Debug build installed on the iPhone 16), V-LIFE-3 (👤).
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices: iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml` (iOS Simulator + `HaloUITests`).

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **Sleep score (`feat/lifeshare-composer`, 2026-12-03, D164, M24-8):** HealthKit has no Sleep Score API, so the founder chose
  "Both": `SleepScoreCalculator` (HaloDomain) scores last night with Apple's published weighting — duration 50, bedtime
  consistency 30 (circular mean of 14 earlier nights, ≥ 3 needed), interruptions 20 — from recorded figures only; the
  coordinator reads 15 nights in one sleep query. The preview offers **Include sleep score** and **Score from Apple Health** (typed
  number replaces Halo's). The card shows the score with "Calculated by Halo" / "From Apple Health" and Halo's parts in the
  details; wire `sleep.score` added to v1 (PROTOCOL §4), body ` · sleep score 82 (Halo)`.
- **LifeShare from a chat (`feat/lifeshare-composer`, 2026-12-03, D162 → D163, M24-7):** the founder looked for LifeShare in the composer; after a More tile (D162) they asked for a **Share tab replacing Location**. The attachment panel is now Gallery · File · **Share** · Express · Article · More: Share opens on Location (the old Location tab's view, unchanged) with chips Sleep · Activity · Workout · Recap, each LifeShare inline for this chat (`ShareTab.swift`, `LifeShareSignalPanel.swift`; `AppRoot.makeLifeSharePanel(room:)` gives one view model per open room; preview sheet shows a "To" row; the panel closes after a share). More lost its Share section; the chat-list LifeShare dashboard is unchanged (location included). Checked on the iPhone Air simulator: tab bar, Share → Location map, Sleep chip → empty state.
- **LifeShare (`feat/lifeshare`, 2026-12-03, D160, M24):** an independent life-sharing system ([LIFESHARE](docs/features/LIFESHARE.md), [PROTOCOL](docs/lifeshare/PROTOCOL.md)). HealthKit (read-only) → `SleepNormalizer`/`ActivityNormalizer`/`WorkoutNormalizer` (one source per night, HealthKit statistics merge sources, nothing estimated) → versioned snapshots sent as `m.room.message` with msgtype `one.mbm.halo.life.{sleep,activity,workout,recap}` through the queued raw send (ADR-0027; no SDK change) → cards in a new `HaloLifeRendering` module inside the normal timeline row (reactions, replies, grouping kept; older revisions "Updated"). Location keeps the existing `m.location` (founder); LifeShare only adds a one-fix "Use my current location" entry. `FeatureLifeShare`: More → LifeShare dashboard, preview-and-share sheet (chat picker, encryption note, leave-out switches), settings (per-signal, per-chat, opt-in automatic sharing with last-run status). Ledger table `life_share_record` (migration `v10-life-share`) dedupes and numbers revisions; automatic runs on foreground and background refresh, never retroactive. Two Sonnet agents wrote `HealthKitDataSource` and the cards; reviewed and integrated here.
- **Halo Express (`feat/express`, 2026-12-02, D159, M23-11):** effects moved from More into their own **Express** tab (`ExpressTab`: search, shelves Featured/Favorites/Recent/7 categories/9 collections, grid; long press = Send Now/favourite); `EffectPicker` is now one effect's preview sheet (description, related effects, intensity, message, Send); effect cards from others offer **Send back**. 22 new effects on the engine (`Library/Express/`: Celebrate, Love, Fun, Mood, Nature, Magic, Support) with new renderer shapes (heart, bubble, butterfly, drop, ring, burst, bolt, ray, ribbon, leaf) and voices (thunder, zap, fizz, clap, boing, fanfare, rain, lullaby); heart rain and hug gain drawn hearts. Frames of every effect were rendered and checked by eye (rain, champagne, slap, high five, lightning tuned).
- **Halo Effects Engine (`feat/effects-engine`, 2026-12-02, D158, M23-10):** effects rebuilt as one engine ([EFFECTS_ENGINE](docs/interactive-message/EFFECTS_ENGINE.md)): `EffectCatalog`/`EffectResolver` (HaloDomain), `EffectRegistry` + `Library/` choreographies on a seeded `EffectStage`, `EffectScript`, `EffectRenderer`, `EffectAudioEngine`, `EffectHapticsEngine` (HaloDesignSystem), `EffectPlaybackCoordinator`, `EffectPicker`, inline playback in the card (FeatureTimeline); Settings → Effects (sound, haptics). The four D157 effects give bit-identical shows (golden test); new: heart rain, hug, star shower, cherry blossom, balloons, snow, inline sparkles. Optional `intensity` in the root (normal omitted). Tap on a playing card stops it; leaving the room or the foreground cancels shows.

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D176), [docs/adr/README.md](docs/adr/README.md).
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
- **D176 (2026-12-03, branch `feat/lucky-wheel`):** Lucky Wheel in More → Play (`play.wheel` v1): weighted items, per-person spin limit, results drawn from SHA-256 of the wheel and spin event IDs (server-assigned, so no client picks them), limits enforced in the fold; `WheelModule`, `HaloSHA256`, `LuckyWheelView`/`LuckyWheelMotion`/`LuckyWheelFeedback`, `WheelViews.swift`; PROTOCOL §11.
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
- Composer polish (D165): FeatureTimeline `ComposerPanels.swift` (`LocationTab.currentLocationButton`), `ExpressTab.swift` (All shelf, icon chips, icon tiles); String Catalog; docs COMPOSER_PANELS §7c/§7d, DECISION_LOG D165. Checked on the iPhone Air simulator (no location → "Finding your location…", with a simulated location → Send my current location; Express strip and grid).
- Filters in the search bar (D166): HaloDesignSystem `PanelSearchField` (generic `filters`, `PanelSearchFilter`); `ExpressTab` (shelves in the bar, tiles without background); `EmojiPanel` (category jumps in the bar); UI test `tapShelf` scrolls the bar. Checked on the iPhone Air simulator (both bars, sideways scroll, focus widens the field).
- Expression tabs as icons (D167): HaloDesignSystem `PanelTabPill` (`PanelGlyph.sticker`, `StickerGlyph`), `ComposerPanelMetrics.tabPillClearance`; `ExpressionPanel` stacked pill with the delete key always in place; sticker, KLIPY, emoji, Express and Location bottom clearances. Checked on the iPhone Air simulator (all three tabs; the empty sticker panel's button scrolls clear).
- Express in the expression panel (D168): `ExpressionPanel.Tab.express`, `AttachmentPanel` without Express and with `showsTitles: false`; UI and performance tests open Express via `sticker-button` → `panel-tab-express`.
- No All chip (D169): `ExpressTab.chip` toggles back to `.all`; UI test `tapShelf` swipes the bar via `express-shelf-featured`.
- Location (D170): `LocationTab` (`ViewThatFits` row of `currentLocationButton` and `pinnedPlaceButton`), `ComposerPanelMetrics.tabPillClearance` 76. Checked on the iPhone Air simulator (map about twice as tall, one row).
- Sleep score (D164): HaloDomain `LifeShare/SleepScore.swift` (new), `LifeSnapshot.swift` (`SleepSummary.score`), `LifeShareCodec.swift`, `LifeFallbackText.swift`; HaloApplication `LifeShareCoordinator.swift` (15-night read); `LifeShareViewModel.swift` (`includesScore`, `appleScore`), `LifeShareComposeSheet.swift` (score section); HaloLifeRendering `SleepCardView.swift` (`SleepScoreBadge`); String Catalogs; tests `SleepScoreTests`, `LifeShareCoordinatorTests.sleepScore`/`noSleepScoreWithoutHistory`, `LifeShareViewModelTests.appleSleepScore`; docs PROTOCOL §4/§7, LIFESHARE FR-S5, DECISION_LOG D164, ROADMAP M24-8.
- FeatureTimeline: `ShareTab.swift` (new: chips, `LifeSharePanel`), `ComposerPanels.swift` (Share replaces Location; `LocationTab` internal), `InteractivePanel.swift` (no Share section), `TimelineView.swift`; String Catalog.
- FeatureLifeShare: `LifeShareSignalPanel.swift` (new), `LifeShareViewModel.swift` (`targetRoom`, `canShare`, `targetShareCount`), `LifeShareComposeSheet.swift` ("To" row for one chat), `LifeShareDashboardView.swift` (one empty state); String Catalog; `LifeShareViewModelTests` (`fromAChat`, `fromABlockedChat`, `chatRules`).
- App: `Composition/LifeShareAssembly.swift` (`makeLifeShare(targetRoom:)`, `makeLifeSharePanel(room:)`), `HaloApp.swift`; `UITests/HaloUITests.swift` (Share tab in the LifeShare, panels and live tests).
- Fix carried from PR #140: `FeatureSettingsTests/AcknowledgementsTests.privacyManifestsAreValid` expects Health and Fitness in the app manifest (D161); `main` fails it since #140.
- Docs: `DECISION_LOG` (D162 superseded, D163), `LIFESHARE` §2/§5, `COMPOSER_PANELS` §7/§7d, `ROADMAP` (M24-7), `HANDOFF.md`.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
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
1. **Founder review and merge of the LifeShare PR** (M24); the founder questions are answered (D161).
2. **V-LIFE-2 on the iPhone 16 (📱; the Debug build is installed):** connect Health, compare the dashboard with the Health app for one day (sleep stages from the Watch, steps, workouts; Halo's sleep score beside Apple's), share each card to a second account; turn on automatic sharing for one chat and check the next morning's sleep share.
3. **V-LIFE-3 (👤):** send each signal to an account in Element Web and Element X; record what each shows.
4. **IMQ-3 decision (👤):** unblocks M23-9. Then the device/founder checks of §5.

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Branch: feat/lifeshare-composer (PR #142 open: Share tab with LifeShare M24-7/D163, sleep score M24-8/D164). If merged, continue on main.
Spec: docs/features/LIFESHARE.md; wire format: docs/lifeshare/PROTOCOL.md; decision: docs/adr/0029-lifeshare.md.
Adding a LifeShare signal: domain payload in HaloDomain/LifeShare (codec + validation + body), coordinator,
a card in HaloLifeRendering, PROTOCOL §2/§4; never couple to Interactive Messages.
Blocked on founder: IMQ-3 (M23-9). LifeShare questions answered (D161).
Device checks: V-LIFE-2 on the iPhone 16 (HANDOFF §6).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh (last line: "prepush: passed")
  UI tests need TEST_RUNNER_HALO_UI_TEST_HOMESERVER/_USER/_PASSWORD (the dev peer account), nothing else from contract.env.
- HALO_SIM="iPhone Air" infra/test/run.sh interop lifeShareRoundTripEncrypted lifeShareRoundTripClear
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
