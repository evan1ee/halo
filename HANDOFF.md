# Halo — Session Handoff

Last updated: 2026-11-30 · Branch: `main` (PRs #1–#125 merged; this push is a direct commit, D75)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 are built and merged. Re-planned 2026-11-25 to a production release (D121): M17 measure → M18 security and reliability → M19 performance → M20 messaging → M21 experience → M22 beta and launch, with gates G-SCALE, G-PERF, G-SHIP ([docs/ROADMAP.md](docs/ROADMAP.md)). The audit behind it found 26 gaps (ROADMAP §2); Halo isn't a release candidate yet.
- **Milestones:** M0–M16 built (M14–M15 partly: GA-26). **M17** done except device/founder parts (M17-4/7); M17-5 closed with the iPhone 16 baseline. **M18** non-founder/non-device tasks merged (#92–#100); M18-6/M18-12 need 👤, M18-10 needs 📱. **M19** merged (#101); M19-6/8/10 need 📱. **M20** all non-gated R tasks merged (#91, #102–#114); left: M20-7 report/block (`Q-REPORT` 👤) and M20-19 unknown msgtypes (GA-31, upstream SDK 📤, Halo mapper ready). **M21 in progress:** M21-1 (#115), M21-3 (#116) merged; M21-4 (#117), M21-6 (#118, removes GA-24, closes TD-20), M21-7 (#119, closes TD-22), M21-9 (#120) merged; M21-5 part built. Left in M21: M21-2 (👤), M21-5 (📱), M21-8 (📱). M21-10 (C, file splits) is skipped (founder, 2026-11-29). Architecture audit: all P1 plus S-6, F-08, P-1/2, P-4/5 done. Per-task build notes: [docs/development/ROADMAP_NOTES.md](docs/development/ROADMAP_NOTES.md). Dev Mac: Xcode 27.2, Swift 6.4.2, simulator `iPhone Air` (`HALO_SIM="iPhone Air"`), physical iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **Last checks (M21-5 audit passes, 2026-11-30):** iPhone 16 (`00008140-000222592ED0801C`), `HaloUITests`: `testSignedInRootScreensPassAccessibilityAudit` PASSED (Chats, a chat, sticker panel, Settings pages, sticker library: zero findings). `testSignedInRootScreensPassAccessibilityAuditAtLargestText` FAILED only in Settings: settings-1 "may be clipped" on Profile, Sessions, Change password and Sticker library (the screenshot shows the rows wrapped and visible, but "Sessions" breaks mid-word, "Ses-sions"), and element-less ("unknown", no frame) "Dynamic Type unsupported" / "Text clipped" findings on settings-2 (5), settings-3 (2), settings-4 (8), settings-6 (1), settings-11, -12, -13 (1 each). Chats, timeline, sticker panel and sticker library pass at AX5. Measuring contrast alone first cut the Settings contrast findings from 26 to 6 (the Dynamic Type checks reflow the list before contrast is measured). One earlier default-size run timed out in the contrast pass on settings-5 (code -56), hence the one retry. ``HALO_UI_TESTS="testLaunchRootScreenPassesAccessibilityAudit testTimelineTextAndMarksAreNotTinyTapTargets testPseudoLanguageShowsNoHardcodedOrClippedText" HALO_SIM="iPhone Air" scripts/prepush.sh` passed (HaloCore, `HaloApple-Package`, `Halo-Debug` build, the 3 named UI tests, gitleaks, SwiftLint 0 violations in 345 files; other UI tests not run).`
- **Checks before that (M21-5 accessibility step, 2026-11-30):** `HALO_UI_TESTS="testTimelineTextAndMarksAreNotTinyTapTargets testSentPhotoStaysVisibleAndShowsDeliveryState testPseudoLanguageShowsNoHardcodedOrClippedText testLaunchRootScreenPassesAccessibilityAudit" HALO_SIM="iPhone Air" scripts/prepush.sh` passed (HaloCore 514 Swift Testing tests; `HaloApple-Package`, `Halo-Debug` build; the 4 named UI tests passed, the other UI tests not run; gitleaks; SwiftLint 0 violations in 345 files). The new hit-region test failed first: 6 findings on the iPhone 16 (names, times, the Sent mark), then the 17 pt "Seen by" button on the simulator. iPhone 16 audits after the timeline fixes: timeline 1 finding left (text under the top bar), "Jump to unread" gone; Settings still fails (§5). Visual baselines unchanged by the run; the new pill look not reviewed in pictures.
- **Earlier checks:** PR #115: all CI green, `prepush.sh` passed, `infra/test/run.sh interop` 7/7 live Synapse tests (known issue GA-31).
- **CI:** PRs #1–#125 merged. `scenarios.yml` (Synapse behind the fault proxy); Linux CI runs `HaloCore` tests; `.github/workflows/pushkin.yml` runs `infra/sygnal/` unit tests; manual-dispatch `.github/workflows/macos-build.yml` (TD-04) runs full iOS Simulator tests + `HaloUITests` before TestFlight uploads.

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **M21-5 audit passes (2026-11-30, founder, direct commit):** `audit(_:screen:includeTextSize:)` runs contrast alone first, then the other types, then (only in the largest-text run) `.dynamicType`/`.textClipped` (D131), waiting until the screen is still between passes; a pass that times out on the device (code -56) is retried once. D96 amended: contrast under the top bar's glass, under a floating pill or outside the window is skipped. D132: the glass title capsule (`haloToolbarTitle()`, id `toolbar-title`) and the panel tabs keep bar size at AX sizes with the Large Content Viewer; the AX audit skips only their text-size findings. The default-size audit passes on the iPhone 16; the AX5 Settings remainder is in §5.
- **M21-5 accessibility audit, second step (2026-11-30):** timeline sender names, times, failed text and delivery marks count as no interaction (6 "Hit area is too small" findings gone); the "Seen by" avatars button has a 45 pt tap area; "Jump to unread" is `textPrimary` on an opaque `bgElevated` capsule; new `haloToolbarTitle()` for the glass titles (Settings, Acknowledgements, sticker library and pack, media gallery); new ungated `testTimelineTextAndMarksAreNotTinyTapTargets`; audits wait until the screen is still; `HALO_UI_TESTS="testA testB" scripts/prepush.sh` runs only those UI tests (founder). Settings audit findings remain (§5). Details: ROADMAP_NOTES M21-5.
- **Reply quote in the bubble (2026-11-29, founder's request):** a reply now quotes its original inside its own bubble, at the top, as a lighter `bubble.quote` card (sender in bold, up to two lines), the reply's text under it; tap still jumps (TIMELINE FR-8, DESIGN_SYSTEM §7). Replies without a text bubble (photo, sticker, file, GIF, jumbo emoji, bot card) show the card in a small bubble above. Checked live on the iPhone Air simulator (own and incoming, light, dark, AX5).

## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D132), [docs/adr/README.md](docs/adr/README.md).
- **D130:** no sign-up in the app: the sign-in screen explains Matrix accounts and links to the JoinMatrix public server list (founder, resolves Q-SIGNUP).
- **D129:** HaloCore strings go through `coreString` / `coreCount` (catalog on Apple platforms, English source on Linux); text sent to others or stored on the server stays English.
- **D127 (ADR-0025):** the composer stays in `FeatureTimeline`; `FeatureComposer` is retired and removed in a later code change.
- **D128:** each upstream `TaskHandle` is cancelled by a `defer` in its scope or by its stream's `onTermination` (no `SubscriptionToken` type).
- **D126:** a room's timeline starts when it is chosen (tap → start → push with rows, ≤ 150 ms wait); no view models ahead for the top rooms.
- **D121:** roadmap re-planned; R/C/P classes; G-SCALE before M19; the sync path is D125.
- **D125:** G-SCALE accepted on simulator numbers, classic sync stays, M19 may start; iPhone, real account and M19-11 still to show before G-PERF.
- **D123 (ADR-0024):** message search over Halo's own index: encrypted rooms, full history (founder; resolves Q-SEARCH-INDEX). **D124:** its file is unreadable while locked; an encrypted holding file takes overnight history.
- **D122:** 1.0 ships the smaller scope (founder; resolves Q-SCOPE).
- **D118:** one unread count for icon, widgets and list (E6, recomputed NSE badge, ordered writes, background refresh).
- **D73 / D74 / D78–D80 (ADR-0020):** classic sync unread evidence, encrypted-room SDK counts decide, identity/timeline-index read ordering.
- **D82 (ADR-0021):** app icon badge sums `RoomReadState.badgeCount` for `attention == true`.
- **D83:** Global Media Gallery is a preset virtual room entry in the room list (not a tab, excluded from unread/badge).
- **D84 / D85 / D86 (ADR-0022):** Apple-native north star; single `NavigationStack` shell; module layout v2 (all 4 steps complete).
- **D95:** a room opens at its newest message; the first unread message stays marked and "Jump to unread" goes up to it.
- **D97:** one input area: keyboard and Halo's panels swap under the composer without a jump; composer and panels are independent.
- **D100:** attachment panel tabs Gallery · File · Location · Poll; location and polls via the SDK.
- **D101:** Article tab: Markdown editor sending one formatted text message through the existing path.
- **D102:** the area under the composer owns the keyboard height, moving with the keyboard's measured curve; swaps can't move the composer (no interactive keyboard drag).
- **D103:** restore a stored session without server discovery (fast, offline-capable launch).
- **D104:** the Focus filter narrows the chat list only when Settings → Follow Focus filters is on (default off).
- **D106:** pasted images become pending photos; attachment tabs fit narrow iPhones.
- **D105:** privacy cover only while leaving (no icon); cached own avatar; Room-info inspector on iPad only (fixes the iPhone pop/crash).
- **D99:** Telegram composer layout (face icon, mic / ↑ / ↓, send in field) and voice messages as `m.audio`.
- **D98:** GIF/sticker search via KLIPY from the device; sent as E2EE links to unmodified KLIPY URLs (no re-hosting); favourites/recents on device.
- **D96:** the accessibility audit skips contrast under the floating search field and `element == nil` `.contrast`/`.textClipped` while that field is on screen; every resolved element above it still fails. Amended 2026-11-30 (founder): also under the top bar's glass, overlapping `jump-to-unread` / `panel-tab-*`, or not wholly inside the window.
- **D131:** `.dynamicType`/`.textClipped` forecasts run only in the largest-text audit (founder). **D132:** the glass title capsule and the panel tabs keep bar size at AX sizes with the Large Content Viewer (founder).

## 4. Modified files (this push)
- **Tests:** `ios/UITests/HaloUITests.swift` (audit passes, retry, `toolbar-title` and pill skips, Dynamic Type only at largest text).
- **Design system:** `HaloDesignSystem/Components/ToolbarTitle.swift` (identifier `toolbar-title`).
- **Docs:** `docs/DECISION_LOG.md` (D96 amended, D131, D132), `docs/testing/TEST_STRATEGY.md` (§7b), `docs/development/ROADMAP_NOTES.md` (M21-5), `HANDOFF.md`.
- Earlier pushes: see `git log`.

## 5. Outstanding issues
Non-founder limits and environment notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).

**Not done, for future action (from the M18–M21 work; remove a line when done)**
- **In-chat search on a device (2026-11-29):** the composer-place search was checked on the iPhone Air simulator only; check the keyboard hand-over (search opened over an open panel, closing with the keyboard up) on the iPhone 16.
- **Offline banner on real phones (2026-11-29):** on the iPhone 16 it was first right (the phone reached no server); after signing in again at 20:10 it synced with the dev server without failed syncs. Time the offline sign-out there with the network off. On the founder's other phone (real server), if the banner still shows, collect diagnostics (Settings → Diagnostics). A debug build on the simulator showed a blank white screen for a few seconds before the list; not measured on a device Release build.
- **M21-5 open audit findings (iPhone 16, 2026-11-30)** and the hand checks: ROADMAP_NOTES M21-5. The default-size audit passes. At the largest text size only Settings fails: "may be clipped" on Profile, Sessions, Change password and Sticker library (rows wrapped and visible; "Sessions" breaks mid-word), plus element-less "Dynamic Type unsupported"/"Text clipped" findings on settings-2 (5), -3 (2), -4 (8), -6 (1), -11, -12, -13 (1 each); not yet matched to elements. Chats, timeline, sticker panel and sticker library pass at AX5. The new "Jump to unread" look has not been reviewed by hand.
- **Message search, seen on the iPhone 16 (2026-11-29):** with many matching chats, the filters and message hits start below all of them (the UI test assumed otherwise; fixed). Whether that order is wanted is a design call (MESSAGE_SEARCH §5). The phone, showing "Offline", found no message for "e"; not investigated.
- **`HaloUITests.testComposerPanelsSwapWithKeyboard` needs the live KLIPY service (2026-11-29):** failed once in a full `prepush` ("Couldn't load GIFs"), passed alone minutes later; the testing key allows 100 requests an hour.
- **M21-4:** the baselines hold for iOS 27.0 only (re-record after a runtime upgrade); `TextField` and `ProgressView` are placeholder boxes in the pictures; the manual `macos-build.yml` runs `macos-15` with simulator `iPhone 16`, which likely can't build or match these baselines (not run).
- **Architecture audit, still open ([ARCHITECTURE_AUDIT.md](docs/ARCHITECTURE_AUDIT.md) §6):** remaining P2 items only (S-3 `TimelineCoordinator` pass-throughs, F-03 `MatrixSessionPort` split, F-06 `sessionUpdates` actor isolation, F-07 platform side effects behind ports, S-5 image cache unification, #12 CI scale gate); all P1 items, S-6, F-08, P-1/P-2, and P-4/P-5 are done.
- **`HaloUITests.testPastedImageJoinsPendingPhotos` flake (2026-11-27):** failed once in a full `prepush`, passed 2 of 2 alone right after and in a full-suite rerun; the change on the branch doesn't touch pasting. Watch it.
- **Task leftovers M18-1 … M20-5** (device/upstream remainders, one block per task) and the **engineering watch-list** (flakes, search limits, scale server, APNs stall, dev-account debris, S29): moved verbatim to [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).

**Waiting for the founder before work can pass a point**
- 👤 **Q-VERIFY** before M18 ends · **Q-REPORT**, **Q-REVIEW** later.


**Needs the founder (`👤`) or physical device (`📱`)**
- 📱 **Message search on the iPhone:** lock the phone while it reads (index unreadable, search and reading go on after unlock), the processing task on the charger (Xcode: `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"one.mbm.halo.search"]`), file protection `complete`, energy, first sync of `scale1000`, no `0xdead10cc` when the app goes to the background while it reads (the second SDK client uses the stores in the App Group); VoiceOver of the results.
- 📱 **M17-4 on the iPhone 16:** one hour idle for energy (NFR-15), first sync of `scale1000` with and without the search index (needs the phone signed in to the scale server: `HALO_SCALE_BIND=0.0.0.0`).
- 👤 **M17-4:** first sync and catch-up of one real public-server account. 👤 **M17-7:** the Element Web / Element X checklist, about an hour.
- 📱 **M17-1/M17-2:** the NSE interval and a MetricKit payload on a device (Xcode → Debug → Simulate MetricKit Payloads, then Settings → Diagnostics → Export).
- 👤 **Q-KLIPY-PROD:** the KLIPY key is a testing key (100 requests/hour); request production access in KLIPY's Partner Panel before Beta 1.
- 📱 **UI tests on devices:** the iPhone 16 (`00008140-000222592ED0801C`, signed in to a dev-server account; since 20:10 on 2026-11-29 it syncs with the server without failed syncs) runs `HaloUITests` (composer, empty room, launch). The iPhone 17e still exited with code 74.
- 📱 **Location, polls and articles:** pinned location, poll, Markdown article, and KLIPY GIF live sends verified in Halo on iPhone 16 (`testLiveSendsLocationPollArticleAndKlipy`); still open: current-location send + Element interoperability check.
- 📱 **Voice messages on a device:** record, cancel, send, and playback verified green on iPhone 16; still open: Element interoperability check.
- 📱 **Composer panels on a device:** keyboard ↔ panel swap and KLIPY GIF inline send/play verified on iPhone 16; still open: iPad floating/hardware keyboard, composer following keyboard from idle, and KLIPY GIF link interoperability in Element (AC-CP3).
- 📱 **Opening rooms on the device (D95):** S10 10× room-opening check verified green on iPhone 16 (`testRoomOpeningLandsAtNewestTenTimes`, 10/10 at newest message, no spinner); still open: notification-tap / Spotlight entry and iPad split view.
- 👤 **R-14 (filtering entitlement):** request Apple's `com.apple.developer.usernotifications.filtering` entitlement (V-PUSH-3).
- 👤 **R-18, R-21 & M20-19/GA-31 (upstream SDK gaps):** `SyncSettingsV2` filter, queued `sendRaw`/`sendSticker`, and unknown `m.room.message` `msgtype` delivery in `matrix-sdk-ui` timelines (verified 2026-11-28 on pinned 26.11.17: omitted even under `TimelineFilter.all` and `.eventFilter(.exclude([]))`; Halo's `TimelineMapper` is ready for `MessageType.other`) need upstream `matrix-rust-sdk` PR + SDK bump.
- 👤 **R-24 (Beta/Release push gateway deploy):** deploy `infra/sygnal/` (D112) with APNs keys, verify V-PUSH-5 live, and upload Beta 1 to TestFlight.
- 👤 **UX/ship external items (D84, D115):** publish `docs/release/{PRIVACY_POLICY,SUPPORT}.md` with founder domain/contact, final Beta 2 brand artwork (`Q-BRAND`), legal review (D38), export compliance (V-LEGAL), and App Store Connect privacy nutrition labels.
- 📱 **Drag and drop (iPad):** drop a photo, a PDF and a link from Photos/Files/Safari into an open chat, and drag text, a photo, and a file out of a chat (also Split View with another app); a > 50 MiB file shows the size error.
- 📱 **Keyboard shortcuts (iPad/hardware keyboard):** ⌘N, ⌘,, ⌘F, ⌘1–⌘6 work and ⌘F focuses the search field.
- 📱 **Widgets in the background (D118):** icon verified live; the widget refreshed on open, but on the founder's phone iOS ignored every background reload (extension and app) on 2026-11-24, most likely a spent daily reload budget. Confirmed on the iPhone 16 on 2026-11-29: a push while the app was closed set the icon and stored counts to 6, but the widget stayed at 5 until the app opened; with WidgetKit Developer Mode on (no budget) it kept up. Allowed by AC-REL-1; no code change. iOS's own scheduling of the app refresh was only simulated (debugger).
- 📱 **iPad on a device / dev homeserver (D91):** only the signed-out screen was checked in the iPad simulator. Check sidebar selection, trailing Room info inspector (button + ⌘I), Slide Over / Split View collapse to a sheet, rotation, and Settings/Stickers in the detail column.
- 📱 **Physical-device validation:** 7-day AC-U8 daily-driver soak, Release/TestFlight G-NSE spot check, interactive Xcode/Instruments NFR-2 scroll hitch ratio + 300-room NFR-1 check + MetricKit hang/launch review (dev-account iPhone 16 baseline recorded in `TEST_STRATEGY.md` §7: 0.357 s responsive launch, 76.8–78.1 MB peak memory), and Beta 1 → Beta 2 → 1.0 release. (Voice, Share extension `V-SHARE-1`, Focus filter `D90`/`D104`, and Siri/Spotlight `D88` verified green on iPhone 16.)

## 6. Next steps
Queue: [docs/ROADMAP.md](docs/ROADMAP.md) §3.
0. **M21-5, AX5 Settings findings on the iPhone 16:** identify the element-less findings (dump `app.debugDescription` at AX5 on settings-2, -3, -4, -6, -11, -12, -13, or binary-search by scrolling) and the "Sessions" mid-word break ("Ses-sions"); fix real ones, then the hand checks of AC-UX-9. Possible follow-up from the founder's reference: the time inside the bubble, bottom right; Halo keeps it under the bubble (not changed).
1. **M21** has no open required task that this Mac can finish alone: M21-2 (👤), M21-5 (📱), M21-8 (📱, iPad checks) remain. The founder skipped M21-10 (2026-11-29): don't start it unasked. Next: M21-5's AX5 Settings findings on the connected iPhone 16.
2. Return to **M20-7 Report and block** (removes GA-22) once founder decides `Q-REPORT`, and **M20-19 Unknown message types** (removes GA-31) once upstream `matrix-rust-sdk` delivers custom `msgtype` events in timelines (📤).
3. Remaining optional P2 audit items (S-3, F-03, F-06, F-07, S-5) and open M18/M19/M21 device/founder items: M18-10 (📱), M18-12 (👤), M18-6 (👤), Q-VERIFY; M19-6/8/10 (📱); M21-2 (👤), M21-5 (📱), M21-8 (📱).
4. Founder: the device and hand checks of §5; long lead times: push gateway (M22-1), legal (M22-4), KLIPY production key, filtering entitlement, artwork.

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

M21-1, M21-3, M21-4 (visual tests), M21-6 (localisation, D129), M21-7 (copy, one error map) and M21-9 (no account,
D130) are done. Left in M21: M21-2 (founder), M21-5 and M21-8 (device). M21-10 is skipped; don't start it.
Next task: M21-5's AX5 Settings findings on the iPhone 16 (HANDOFF §5, §6 step 0): identify the element-less findings
(`app.debugDescription` at AX5, or scrolling) and the "Sessions" mid-word break; then the hand checks of AC-UX-9.

Rules learned in the audit (keep them true):
- Badge counts and totals only through BadgeCalculator (AGENTS §4.2); no `+=` on counts anywhere else.
- No class/actor in App/, NotificationService/, ShareExtension/, WidgetExtension/ except AppRoot, OS entry points
  and `…Box` holders (check_boundaries.py); new behaviour goes into HaloApplication or a feature, with unit tests.
- Preferences only through the shared PreferencesStore; the composer lives in FeatureTimeline (D127).
- A bug fix needs a test that failed before.
- Run only the UI tests a change touches: HALO_UI_TESTS="testA testB" scripts/prepush.sh (founder, 2026-11-30).
- A changed look: re-record the visual baselines and review the pictures (TEST_STRATEGY §7b).
- Changed strings: follow CODE_CONVENTIONS §1 and run scripts/sync-strings.py. Error sentences live in HaloErrorCopy only.

A task is done only when its "Done when" holds by a test that failed before, its GA row is removed, its spec no longer
says "not built", and the rules of ROADMAP §1 hold. G-SCALE is accepted with conditions (D125); G-PERF and G-SHIP are
the founder's. 1.0 scope is fixed (D122). Open decisions: Q-VERIFY, Q-REPORT (for M20-7).

Checks per iteration:
- HALO_SIM="iPhone Air" HALO_UI_TESTS="<the HaloUITests the change touches>" scripts/prepush.sh
- scripts/contract-test.sh (touched contracts); it fails if a run leaves rooms or devices
- infra/test/run.sh faults|interop|search when sending, sync, timeline mapping or search changes
- Simulator check in light, dark and AX5 for UI changes
- Never scale-test on stickertester or contractpeer; use the M17-3 accounts
- Update HANDOFF.md, ROADMAP.md and the owning spec in the last commit of every push (AGENTS.md §18).
```
