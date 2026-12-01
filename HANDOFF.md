# Halo — Session Handoff

Last updated: 2026-12-02 · Branch: `feat/im-0b-patched-sdk` (from `main`, PRs #1–#136 merged)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 built. M17–M20 non-device/non-founder tasks merged (M17-5 baseline closed). **M21 in progress:** M21-1/3/4/6/7/9 merged; left: M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱); M21-10 skipped (founder). Architecture audit P1/P2 + scale gate (#12) closed. Details: [docs/ROADMAP.md](docs/ROADMAP.md), [docs/development/ROADMAP_NOTES.md](docs/development/ROADMAP_NOTES.md).
- **Active branch (`feat/im-0b-patched-sdk`):** M23 Interactive Messages. **M23-2 built:** the app pins Halo's own SDK build `26.11.17-halo.2` (SDK `b93751e` + bindings patch, D152/ADR-0027) from the private repo `evan1ee/matrix-rust-components-swift` over SSH (framework committed there; private release assets can't be fetched by SwiftPM). V-SDKPATCH-1/2 pass; V-SDKPATCH-3 first pass on the simulator (NSE memory 📱 open). GA-31/M20-19 fixed. **M23-1:** ADR-0028 Proposed (IMQ-1/4/5 open). **M23-3 started:** domain (`HaloDomain/Interactive`), `InteractiveMessageCoordinator`, `TimelineSession.sendInteractive` (+ contract test), adapter extractor (IMV-1, IMV-2 and IMV-8 contract tests pass), hidden update rows; no cards yet.
- **Environment:** Xcode 27.2, Swift 6.4.2; simulator `HALO_SIM="iPhone Air"`; devices: iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **CI:** Linux CI (`HaloCore`), `scenarios.yml`, `pushkin.yml`, manual `macos-build.yml` (iOS Simulator + `HaloUITests`).

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **M23-2/M23-3 (2026-12-02, this branch):** patched SDK built, published, pinned and regression-tested; IMP v1 domain, coordinator, port, extractor and hidden update rows with unit, view-model and contract tests ([docs/features/INTERACTIVE_MESSAGES.md](docs/features/INTERACTIVE_MESSAGES.md)).
- **Interactive Messages & patched SDK (`42fd812`, `ca26b8e`):** IM specs/roadmap added; `IncludeCustom` timeline filter and queued raw send added in FFI.
- **Thermal state in perf runs (`27f1752`):** `HaloPerformanceTests` + `scripts/perf.py` log `ProcessInfo.thermalState` and block `--save-baseline` on hot runs (`serious`/`critical`).
- **M20 C-tasks & M22-8 prep (D146–D151):** App Review seeder (`infra/review/seed.py`), Link previews (M20-17), App Lock (M20-15), Multi-select (M20-16), Unread tools (M20-18), and Notification keywords (M20-14) merged.

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D152), [docs/adr/README.md](docs/adr/README.md).
- **D152 (ADR-0027):** Halo builds the SDK FFI from source with a bindings-only patch; hosted in the private copy of `matrix-rust-components-swift` (framework in git, tag `26.11.17-halo.2`, SSH). ADR-0028 (protocol) is Proposed.
- **D151:** Multi-select (max 50; timeline-order Copy; all-or-nothing Forward; Delete only when power levels allow all selected).
- **D150 (ADR-0026):** Notification keywords via `GET`/`PUT`/`DELETE /pushrules` (max 25, 64 chars, no wildcards).
- **D149:** `m.lowpriority` chats in collapsible bottom section, excluded from badge/widgets; "Mark all read" via `ReadStateCoordinator.markAllRead()`.
- **D148:** Link previews opt-in via two off-by-default Settings switches (links, encrypted chats); homeserver-fetched, in-memory cache only.
- **D147:** App Lock via `LAContext` `.deviceOwnerAuthentication`, dual-clock delay from `.background`, single `UIWindow` cover, counts-only widget, Share gate.
- **D146:** App Review seeder (`infra/review/seed.py`) + `check.py` on founder's Synapse (supersedes D143).

## 4. Modified files (this push)
- SDK pin: `ios/Packages/HaloApple/Package.swift`, both `Package.resolved`, `ios/SDKVERSION.md`, `scripts/advisory_check.py` (`base_package_version`).
- M23-3: `HaloCore/Sources/HaloDomain/Interactive/*`, `HaloApplication/Timeline/InteractiveMessageCoordinator.swift`, `TimelinePort.swift`, `FakeTimelinePort.swift`, `TimelineModels.swift`; adapter `InteractiveEventExtractor.swift`, `TimelineMapper.swift`, `MatrixTimelinePort.swift`; `TimelineViewModel(+Mapping).swift`; tests `InteractiveMessageTests`, `InteractiveMessageCoordinatorTests`, `TimelineViewModelTests`, `PatchedSDKTests`, `InteropTests`.
- Docs: ADR-0028, `docs/features/INTERACTIVE_MESSAGES.md`, ROADMAP (M23), OPEN_QUESTIONS (V-SDKPATCH, Q-SDK-HOST), BUILD_AND_RELEASE §3, OUTSTANDING_ISSUES, IM docs.

## 5. Outstanding issues
Non-founder limits and test-harness notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).
- **iPhone 16 perf gap (open):** Device measures ~2× slower than its 2026-11-29 `f0ad401` baseline even at `f0ad401` (nominal thermal state, VPN off). Cause unknown; baseline not replaced ([MOTION_AUDIT.md](docs/testing/MOTION_AUDIT.md)).
- **Upstream SDK (📤):** R-18 `SyncSettingsV2` filter, R-21 queued `sendSticker`. M20-19 and queued raw sends are solved by Halo's patched build (D152); offering the patch upstream is IMQ-8.
- **`testMessageSearchOpensAHit` fails on `main` too:** on the `iPhone Air` as well; the other two UI failures were only on the `iPhone 17` (OUTSTANDING_ISSUES).
- **Device checks (📱):** M17-4 1 h idle + `scale1000`; M18-10/App Lock real Face ID, Share gate, widgets & restart; M19-6/8/10; M21-5 AC-UX-9 (VoiceOver, Voice Control, hardware keyboard); M21-8 iPad multitasking/drag-drop/keyboard; M20-14/16/17/18 light/dark/AX5 & device checks.
- **Founder external (👤):** Fill `infra/review/review.env` & run `seed.py`/`check.py`; M18-6 OIDC on public server; M21-2; Q-KLIPY-PROD key; R-14 filtering entitlement; R-24 Sygnal/APNs deploy & TestFlight; legal/privacy/brand (M22-4).

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
1. Founder answered 2026-12-02: ADR-0028 accepted (D153), 5th attachment tab "More" (D154), M23 in 1.0 (D155). Next M23-4. IMV-4 on the iPhone 16 📱 (simulator first pass: no cost against the plain control, `scripts/perf.py --accounts scaleim`; the scale fixture now has a `scaleim` account). NSE memory on the iPhone 16 for V-SDKPATCH-3 📱.
2. Investigate the iPhone 16 perf gap vs `f0ad401` (`scripts/perf.py --device … --label small --tests test1ColdStart test2RoomOpen`).
3. Founder: run `infra/review/seed.py` & `check.py`, pick device checks from §5, and advance external lead-time items (Sygnal, legal, KLIPY prod, filtering entitlement, brand).

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

Active branch: feat/im-0b-patched-sdk (Interactive Messages + patched SDK FFI).
Open perf item: explain why iPhone 16 is ~2x slower than its f0ad401 baseline (HANDOFF §5, MOTION_AUDIT.md).
M21-10 is skipped (founder). The app uses Halo's patched SDK build (ios/SDKVERSION.md, BUILD_AND_RELEASE §3); M23 Interactive Messages is in progress (docs/features/INTERACTIVE_MESSAGES.md).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<touched HaloUITests>" scripts/prepush.sh
- scripts/contract-test.sh <touched contracts>
- infra/test/run.sh faults|interop|search (when sending, sync, mapping or search changes)
- Update HANDOFF.md, ROADMAP.md and owning spec in the last commit of every push (AGENTS.md §18).
```
