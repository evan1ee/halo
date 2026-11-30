# Halo — Session Handoff

Last updated: 2026-11-30 · Branch: `main` (PRs #1–#125 merged; this push is a direct commit, D75: F-03 `MatrixSessionPort` split)

State and next steps only; history is in `git log`, facts in `docs/`. Updated in the last commit of every push (AGENTS.md §18).

## 1. Current status
- **Roadmap:** M0–M16 are built and merged. Re-planned 2026-11-25 to a production release (D121): M17 measure → M18 security and reliability → M19 performance → M20 messaging → M21 experience → M22 beta and launch, with gates G-SCALE, G-PERF, G-SHIP ([docs/ROADMAP.md](docs/ROADMAP.md)). The audit behind it found 26 gaps (ROADMAP §2); Halo isn't a release candidate yet.
- **Milestones:** M0–M16 built (M14–M15 partly: GA-26). **M17** done except device/founder parts (M17-4/7); M17-5 closed with the iPhone 16 baseline. **M18** non-founder/non-device tasks merged (#92–#100); M18-6/M18-12 need 👤, M18-10 needs 📱. **M19** merged (#101); M19-6/8/10 need 📱. **M20** all non-gated R tasks merged (#91, #102–#114); left: M20-7 report/block (`Q-REPORT` 👤) and M20-19 unknown msgtypes (GA-31, upstream SDK 📤, Halo mapper ready). **M21 in progress:** M21-1 (#115), M21-3 (#116) merged; M21-4 (#117), M21-6 (#118, removes GA-24, closes TD-20), M21-7 (#119, closes TD-22), M21-9 (#120) merged; M21-5 part built. Left in M21: M21-2 (👤), M21-5 (📱), M21-8 (📱). M21-10 (C, file splits) is skipped (founder, 2026-11-29). Architecture audit: all P1 plus S-3, F-06, S-6, F-08, P-1/2, P-4/5 done. Per-task build notes: [docs/development/ROADMAP_NOTES.md](docs/development/ROADMAP_NOTES.md). Dev Mac: Xcode 27.2, Swift 6.4.2, simulator `iPhone Air` (`HALO_SIM="iPhone Air"`), physical iPhone 16 (`00008140-000222592ED0801C`), iPhone 17e (`00008150-001149800E7B401C`).
- **Launch first paint (D134, 2026-11-30, founder: the chat list flashed at launch):** done, direct commit to main (D75). Cover over the chat shell until the list has content (≤ 800 ms), one stable `List` with skeleton rows inside it, never back to the skeleton, avatars of the first 10 rows prefetched and decoded at row size (≤ 150 ms; the decode was added after the founder still saw a flash at the list's top left on a cold launch), list start on the coordinator actor, debug `LaunchTrace`. Measured on the iPhone 16: time to content is unchanged (~440 ms), the empty, List-swap and avatar-swap frames are gone ([TEST_STRATEGY](docs/testing/TEST_STRATEGY.md) §7).
- **Last checks (F-03 session split, 2026-11-30):** `HALO_SIM="iPhone Air" HALO_UI_TESTS="testSignedInLaunchKeepsOneChatList" scripts/prepush.sh`: handoff, docs, boundaries, design tokens, HaloCore (288), `HaloApple-Package` (incl. 5 new `SearchHistoryClientsTests`), `Halo-Debug` build, the UI test, gitleaks, SwiftLint 0 violations in 349 files passed; the localisation step failed on the debug trace string `decode:late` added by the previous push (now `// l10n:exempt: debug trace`, `check_localisation.py` clean). Contract tests against `infra/dev`: `StorageContractTests.clearMediaCacheFreesMediaAndPreservesKeysAndUnsent`, stickers, `infra/test/run.sh search` (6/6), fault tests `fileToDisk` and `encryptedFileAndCacheMakesNoRequest` passed; `MediaPortContract` timed out after 60 s, the same on untouched `main` (dev-server fixture, not this change). iPhone 16: `testSignedInLaunchKeepsOneChatList`, `testSignedInLaunchOpensOnChats` passed; `testTimelineImageScrollAndJumpToBottomWhileScrolling` (`TEST_RUNNER_HALO_RUN_DEVICE_CHECKS=1`) failed once ("jump-to-bottom during deceleration"), then passed 2 of 2 with the change and 1 of 1 on `main`: a flake to watch.
- **Checks before that (cold-launch avatar decode, D134 amended, 2026-11-30):** iPhone 16, three cold launches (app killed, relaunched by `testSignedInLaunchKeepsOneChatList`, now also asserting no `decode:late` after the cover lifts): all PASSED; before the fix one run showed a row avatar decoded 39 ms after the list appeared (`decode:late px=156`). The top-bar avatar still decodes on its own, under the cover, 47–60 ms before it lifts (a race with margin, not removed). `HALO_SIM="iPhone Air" HALO_UI_TESTS="testSignedInLaunchKeepsOneChatList" scripts/prepush.sh`: HaloCore (288), `Halo-Debug` build, the UI test, gitleaks, SwiftLint 0 violations in 348 files passed; its `HaloApple-Package` step failed on a compiler crash in the untouched `AvatarTests.swift` ("failed with exit code 0 but produced no further output"); a rerun of `xcodebuild -scheme HaloApple-Package test` alone passed (FeatureRoomListTests 44, incl. new `prefetchDecodesTopAvatars`).
- **Checks before that (launch first paint, D134, 2026-11-30):** iPhone 16 (`00008140-000222592ED0801C`, Debug, dev account, 11 chats): `testSignedInLaunchKeepsOneChatList` PASSED (cover 379→575 ms, rows `List` built once under it, rows at 577 ms, no visible skeleton, no late avatar; home + reactivate: no rebuild, loading or cover), `testSignedInLaunchOpensOnChats` PASSED, `testSignedInRootScreensPassAccessibilityAudit` PASSED with `TEST_RUNNER_HALO_RUN_AUDITS=1` (it once timed out, "Audit failed to complete in time", while a simulator prepush ran beside it). `HALO_SIM="iPhone Air" HALO_UI_TESTS="testSignedInLaunchKeepsOneChatList" scripts/prepush.sh` passed (HaloCore 285, `HaloApple-Package` incl. 7 new `RoomListFirstPaintTests`, `Halo-Debug` build, the UI test, gitleaks, SwiftLint 0 violations in 347 files). Two earlier simulator runs failed and were fixed: the test now allows the cover to lift at its limit before the rows, and the placeholder's delay task no longer records `skeleton:visible` after it was cancelled. On a congested simulator the cover held 1.4 s: its 800 ms limit starts when the main actor sees `.ready`. Not run: iPhone 17e (founder: the test device is the iPhone 16), Release build, Instruments.
- **CI:** PRs #1–#125 merged. `scenarios.yml` (Synapse behind the fault proxy); Linux CI runs `HaloCore` tests; `.github/workflows/pushkin.yml` runs `infra/sygnal/` unit tests; manual-dispatch `.github/workflows/macos-build.yml` (TD-04) runs full iOS Simulator tests + `HaloUITests` before TestFlight uploads.

## 2. Completed work (last 3 sessions)
Summary only; older history lives in `git log`.
- **F-03 `MatrixSessionPort` split (2026-11-30, P2 audit item, direct commit to main):** media download moved to `MatrixMediaPort` and store sizes/retention to `MatrixStoragePort`, both off the session actor with the `Sendable` SDK `Client` from `signedInClient()`; the search history client and its cache folders moved to the new `SearchHistoryClients` actor, cached per session generation (`GenerationCache`) and discarded on sign-out; the session exposes only `historySnapshot()` and `isCurrent(generation:)`. No behaviour change; new `SearchHistoryClientsTests`.
- **Cold-launch avatar flash (2026-11-30, founder: "I still can feel the flash on the top left" after removing the app from the background, direct commit to main, D134 amended):** the prefetched row avatars were cached as bytes only; `DecodedImage` decoded them after the rows appeared, so the first frame showed initials (`decode:late px=156`, 39 ms after the cover lifted). The prefetch now also decodes them at row size (`AvatarCircle.imagePixelSize`, `RoomListViewModel.rowAvatarSize`) into `ImagePipeline` in the same ≤ 150 ms wait. New trace notes (`decode:late`, `own:*`), test `prefetchDecodesTopAvatars`, UI assertion.
- **Launch Offline banner (2026-11-30, founder's report, direct commit to main, D135):** one presented connection state (`ConnectionStateMachine` in HaloDomain, `SyncCoordinator.connectionStates()`), new raw `SyncStatus` cases `connecting`/`unreachable`, generation-guarded loop reports, chat-list banner "Reconnecting…" / "Offline — waiting for network" / "Can't reach the server — retrying" ("Sync interrupted" retired), animated with Reduce Motion. New `ConnectionStateMachineTests`, coordinator tests (launch regression, stale report while backgrounded, sign-out reset), notice mapping tests, UI test `testLaunchShowsNoOfflineBanner`.
- **Launch first paint (2026-11-30, founder's report, direct commit to main, D134):** at launch the chat list flashed (skeleton → real list). Trace on the iPhone 16 (11 chats): the shell showed an empty list at 305 ms, the subscription started at 408, rows arrived in a new `List` at 443 and avatars at 479. Now: the launch background stays over the already-built shell until the first content (≤ 800 ms, `holdsLaunchCover`); one `List` holds skeleton rows (hidden 500 ms), loading and loaded; rows are never replaced by a skeleton and `.idle` clears rows and avatars; a fresh sign-in shows the skeleton until the first sync response; first-10 avatars are prefetched (≤ 150 ms) into a bytes cache; the list starts on the coordinator actor (`@concurrent followSession`). New debug `LaunchTrace`, 7 `RoomListFirstPaintTests`, UI test `testSignedInLaunchKeepsOneChatList`. After: cover 292→440 ms, rows at 441, no skeleton, no late avatars.
## 3. Key decisions
Full list: [docs/DECISION_LOG.md](docs/DECISION_LOG.md) (D1–D134), [docs/adr/README.md](docs/adr/README.md).
- **D135:** one presented connection state from the sync loop's results; no banner while initializing/connecting; trouble only after a 4 s grace; Offline needs no path or two failures (founder report).
- **D134:** the chat list is built once at launch: launch cover ≤ 800 ms over the built shell, one stable `List` with skeleton rows inside, never back to the skeleton, first avatars prefetched (founder; refines D103).
- **D133:** the conversation keeps the content at the viewport's bottom edge whenever that edge moves (keyboard, panels, a taller field), at every scroll position (refines D102).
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
- **D96:** the accessibility audit skips contrast under the floating search field and `element == nil` `.contrast`/`.textClipped` while that field is on screen; every resolved element above it still fails. Amended 2026-11-30 (founder): also under the top bar's glass, overlapping `jump-to-unread` / `panel-tab-*`, or not wholly inside the window; and, amended again, element-less "Potentially inaccessible text" findings (they moved between Settings pages from run to run).
- **D131:** `.dynamicType`/`.textClipped` forecasts run only in the largest-text audit (founder). **D132:** the glass title capsule and the panel tabs keep bar size at AX sizes with the Large Content Viewer (founder).

## 4. Modified files (this push)
- **F-03:** `HaloMatrixAdapter/Session/MatrixSessionPort.swift`, `Media/MatrixMediaPort.swift`, `Storage/MatrixStoragePort.swift`, `Search/MatrixMessageIndexSource.swift`, new `Search/SearchHistoryClients.swift`; `HaloDesignSystem/Media/ImagePipeline.swift` (l10n exemption); tests new `SearchHistoryClientsTests`, `StorageContractTests`, `AdapterSmokeTests`; docs `ARCHITECTURE_AUDIT.md` (F-03, §6 item 10); `HANDOFF.md`.
- **Cold-launch avatar decode (D134 amended, previous push):** `FeatureRoomList/RoomListViewModel.swift` (decode in prefetch, `rowAvatarSize`), `FeatureRoomList/RoomListView.swift`, `HaloDesignSystem/Components/AvatarCircle.swift` (`imagePixelSize`), `HaloDesignSystem/Media/ImagePipeline.swift` (trace note), `ios/App/HaloApp.swift` (trace notes); tests `RoomListViewModelTests` (`prefetchDecodesTopAvatars`), `HaloUITests` (no late decode); docs `DECISION_LOG.md` (D134), `ROOM_LIST.md` (§5, AC-RL-5), `SYSTEM_DESIGN.md`, `TEST_STRATEGY.md` §7; `HANDOFF.md`.
- Earlier pushes: see `git log`.

## 5. Outstanding issues
Non-founder limits and environment notes: [docs/development/OUTSTANDING_ISSUES.md](docs/development/OUTSTANDING_ISSUES.md).

**Not done, for future action (from the M18–M21 work; remove a line when done)**
- **Launch Offline banner, not verified (2026-11-30, D135):** the founder's phone on the real server (where it showed), airplane mode, Wi-Fi→cellular, homeserver down/up, expired session and account switch on a device (covered by unit tests only); `FaultTests`/contract tests not run (need `infra/dev`). Possible second cause, not changed: the first catch-up on a large account can pass the 15 s request timeout (GA-29), which now shows "Reconnecting…" instead of Offline.
- **Launch first paint, not verified (2026-11-30, D134):** offline launch and slow network on a device (not simulated); a large account (300/1,000 rooms) on a device, where the 800 ms cover bound lifts to the skeleton, and the 2.3 s main-thread hang at scale ([TEST_STRATEGY](docs/testing/TEST_STRATEGY.md) §7) is not addressed by this change; Instruments (SwiftUI, Time Profiler) not run, numbers come from `LaunchTrace`; the iPhone 17e not run (the test device is the iPhone 16); Release build not measured.
- **Keyboard follow, not yet checked (2026-11-30):** a short room (no scrolling; its top margin is recomputed from geometry), a message field growing lines while scrolled up, landscape, iPad floating/hardware keyboards, and the iPhone 17e (only the iPhone 16 was measured). Sending while the keyboard is up still scrolls to the newest row's bottom (5.7 pt below the content's end; unchanged).
- **In-chat search on a device (2026-11-29):** the composer-place search was checked on the iPhone Air simulator only; check the keyboard hand-over (search opened over an open panel, closing with the keyboard up) on the iPhone 16.
- **Offline banner on real phones (2026-11-29):** on the iPhone 16 it was first right (the phone reached no server); after signing in again at 20:10 it synced with the dev server without failed syncs. Time the offline sign-out there with the network off. On the founder's other phone (real server), if the banner still shows, collect diagnostics (Settings → Diagnostics). A debug build on the simulator showed a blank white screen for a few seconds before the list; not measured on a device Release build.
- **M21-5 (2026-11-30):** both signed-in audits pass on the iPhone 16 (AC-UX-8). Only the AC-UX-9 hand checks remain 👤📱: VoiceOver-only golden path (sign in, open a room, send, react, leave), Voice Control, a full hardware keyboard. The new "Jump to unread" look has not been reviewed by hand. Notes: ROADMAP_NOTES M21-5.
- **Message search, seen on the iPhone 16 (2026-11-29):** with many matching chats, the filters and message hits start below all of them (the UI test assumed otherwise; fixed). Whether that order is wanted is a design call (MESSAGE_SEARCH §5). The phone, showing "Offline", found no message for "e"; not investigated.
- **`HaloUITests.testComposerPanelsSwapWithKeyboard` needs the live KLIPY service (2026-11-29):** failed once in a full `prepush` ("Couldn't load GIFs"), passed alone minutes later; the testing key allows 100 requests an hour.
- **M21-4:** the baselines hold for iOS 27.0 only (re-record after a runtime upgrade); `TextField` and `ProgressView` are placeholder boxes in the pictures; the manual `macos-build.yml` runs `macos-15` with simulator `iPhone 16`, which likely can't build or match these baselines (not run).
- **Architecture audit, still open ([ARCHITECTURE_AUDIT.md](docs/ARCHITECTURE_AUDIT.md) §6):** remaining P2 items only (F-07 platform side effects behind ports, S-5 image cache unification, #12 CI scale gate); all P1 items, F-03, S-3, F-06, S-6, F-08, P-1/P-2, and P-4/P-5 are done.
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
0. **M21-5:** only the AC-UX-9 hand checks remain (VoiceOver, Voice Control, hardware keyboard 👤📱); they need the founder. Possible follow-up from the founder's reference: the time inside the bubble, bottom right; Halo keeps it under the bubble (not changed).
1. **M21** has no open required task that this Mac can finish alone: M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱, iPad checks) remain. The founder skipped M21-10 (2026-11-29): don't start it unasked. The founder should pick between the device checks on the connected iPhone 16 (HANDOFF §5) and the P2 audit items of step 3; until then the founder chose (2026-11-30) to continue with the P2 items, so the loop takes them.
2. Return to **M20-7 Report and block** (removes GA-22) once founder decides `Q-REPORT`, and **M20-19 Unknown message types** (removes GA-31) once upstream `matrix-rust-sdk` delivers custom `msgtype` events in timelines (📤).
3. **Next: S-5** (unify the image caches: `ImagePipeline`, the avatar bytes cache, media caches; ARCHITECTURE_AUDIT S-5), then F-07 (platform side effects behind ports); possible launch follow-ups (D134): the large-account main-thread hang and a Release build with Instruments (📱); then the remaining P2 item #12 (CI scale gate), and the open M18/M19/M21 device/founder items: M18-10 (📱), M18-12 (👤), M18-6 (👤), Q-VERIFY; M19-6/8/10 (📱); M21-2 (👤), M21-5 hand checks (👤📱), M21-8 (📱).
4. Founder: the device and hand checks of §5; long lead times: push gateway (M22-1), legal (M22-4), KLIPY production key, filtering entitlement, artwork.

## 7. Next Session Prompt
```text
/loop Read AGENTS.md, HANDOFF.md, docs/development/AUTONOMOUS_LOOP.md and docs/ROADMAP.md (§1–§3, §7).

M21-1, M21-3, M21-4 (visual tests), M21-6 (localisation, D129), M21-7 (copy, one error map) and M21-9 (no account,
D130) are done; M21-5's audits pass on the iPhone 16 (AC-UX-8). Left in M21: M21-2 (founder), M21-5's hand checks
(AC-UX-9: VoiceOver, Voice Control, keyboard; founder) and M21-8 (device). M21-10 is skipped; don't start it.
F-03 (MatrixSessionPort split), F-06 (SessionEventBroadcaster), S-3 (TimelineCoordinator pass-throughs) and the launch first paint (D134) are done. The founder chose (2026-11-30) to
continue with the P2 architecture items.
Next task: S-5 image caches (one image cache instead of several; ARCHITECTURE_AUDIT S-5 and §6 item 11), then F-07 platform side effects behind ports (HANDOFF §6 step 3); launch follow-ups (large account, Release, Instruments) are optional.
M20-7 waits on Q-REPORT.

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
