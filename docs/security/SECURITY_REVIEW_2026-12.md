# Security review, December 2026 (M18-12)

Reviewer: engineering pass by an AI agent on 2026-12-01 against `main` at `990f891` plus this branch. Not a third-party audit and not legal advice.
Bar from the roadmap: no open high finding; [SECURITY.md](SECURITY.md) §5, §6 and §9 true.

## 1. Scope and method

| Check | Method | Result |
|---|---|---|
| Logging lint | `.swiftlint.yml` rules `no_print` (print, debugPrint, NSLog) and `logger_interpolation_needs_privacy`; fixtures in `scripts/fixtures/lint`, tested by `scripts/test_swiftlint_rules.py` | Pass: 0 violations in 355 production files; no `print`, `NSLog`, `os_log` anywhere; the only `Logger` use is `OSLogSink` (`HaloLog.swift:86-95`), every interpolation `privacy: .public` on constants and hashed ids |
| TLS bypass | `scripts/check-tls.sh` (plists, `project.yml`, Swift), tested by `scripts/test_check_tls.py` | Pass: no ATS exception in the App, NSE, Share or Widget `Info.plist`; no trust-challenge handling, no `disable_ssl_verification`, no TLS downgrade in `ios/` |
| Log scan | One signed-in session on a clean iPhone Air simulator (iOS 26.5) against `infra/dev`: tests `testGoldenPathAgainstDevHomeserver` (sign-in), `testSentPhotoStaysVisibleAndShowsDeliveryState` (sends text and a photo), `testMessageSearchOpensAHit`, `testInChatSearchTakesTheComposersPlace`; log taken with `log show --info --debug` for subsystem `one.mbm.halo` and for the whole Halo process, scanned by `scripts/log-scan.py` | Pass for Halo, see §2 |
| Advisory check | `scripts/advisory-check.sh`: 564 pinned crate versions of the SDK framework, `matrix-rust-components-swift 26.11.17`, GRDB `7.12.0`, against the GitHub Advisory Database and the published advisories of `matrix-org/matrix-rust-sdk`, `matrix-org/vodozemac`, `element-hq/matrix-rust-components-swift`, `groue/GRDB.swift`, `ruma/ruma` | Pass: 12 queries, 16 advisories returned, 0 apply to a pinned version |
| Threat-model walk-through | SECURITY §1-§5 read against the code, §3 | 2 claims partly true, rest true |
| Disclosure policy | [`SECURITY.md`](../../SECURITY.md) at the repository root | Written; the address is the founder's choice (D141) |

### 2. Log scan detail
- Halo's own subsystem wrote only `app launched` and `search processing unavailable` lines (4 per run at info level; 88 lines in the whole-process capture, none carrying an identifier except hashed ones). Findings: 0. Debug-level persistence was switched on for the second run (`log config --subsystem one.mbm.halo --mode level:debug,persist:debug`); the count did not change, so Halo logs very little.
- The Rust SDK writes nothing: `MatrixBootstrap.tracingConfiguration()` sets `writeToStdoutOrSystem: false`, `sentryConfig: nil` (`Bootstrap.swift:9-13`). No SDK subsystem lines appeared.
- The whole-process capture contains about 5,000 lines that match (full room and event ids, the sent text): all are XCUITest accessibility-tree dumps and `com.apple.Accessibility` notifications that exist only while a test harness is attached (the log line quotes the screen's own labels). With those filtered (`--ignore`), 0 findings. One further line, from `com.apple.network`, prints a request URL containing the signed-in user's id (`…/user/@…/account_data/…`) with "attribution: developer": Apple's network stack in a development build, not Halo code, and not reproducible outside developer attribution. Listed as F-05.
- No `syt_`, `access_token`, `Bearer`, `mxc://`, recovery key or push-token string appeared anywhere.
- Not covered: a physical device, the NSE process (it runs only for real pushes; no push reaches the simulator), the share extension, the dev Sygnal.

## 3. Threat-model walk-through

| Claim (SECURITY section) | Verdict | Evidence |
|---|---|---|
| §3 Session, SDK passphrase and DB key in Keychain, `afterFirstUnlockThisDeviceOnly` | True | `KeychainStore.swift:58` sets the class on add; item names `:84-88` |
| §3 `kSecAttrSynchronizable = false` | True | `KeychainStore.swift:77` (base query used for read, update, add, delete) |
| §3 shared with NSE through an access group | True | `Halo.entitlements`, `HaloNotificationService.entitlements`, `HaloShareExtension.entitlements` list `$(HALO_KEYCHAIN_GROUP)`; query adds the group `KeychainStore.swift:79`; widget has the App Group only, no Keychain |
| §3 SDK store passphrase is 32 random bytes | True | `MatrixSessionPort.swift:695-699` (system RNG) and used as the SQLite store passphrase `:645` |
| §3 Recovery key never stored | Partly | Not persisted (no Keychain item, no file). But the "Copy key" button put it on the general pasteboard (Universal Clipboard, no expiry), `SettingsView.swift:575`. Fixed, F-02 |
| §4 File protection `completeUntilFirstUserAuthentication` | True | iOS default class for app files; explicit on `halo.sqlite`, WAL, SHM and its folder `HaloDatabase.swift:76-86`, drafts and holding file, share inbox `FileShareInbox.swift:58`, shortcuts `SystemChatShortcutStore.swift:57`, metrics `MetricPayloadStore.swift:55`. The SDK stores' folders get no explicit call (they rely on the default class); not checked on a device |
| §4 Caches excluded from backup | True | `AccountDataEraser.swift:60-66` (stores, share inbox), `SearchIndexStore.swift:175-179`, `MatrixRoomListPort.swift:236-239`, `MetricPayloadStore.swift:52` |
| §4 Field encryption D108 (drafts, bot task text) | True | `FieldCipher.swift` AES-256-GCM, key from Keychain `:25-33`; used by `DraftStore.swift:10`, `BotTaskStore`, search holding file |
| §4 Search index `complete`, private folder, secure delete | Partly | `SearchIndexStore.swift:185` (`.complete` on db, WAL, SHM that exist when the index opens), `:120` `secure_delete`, `:159` FTS5 secure-delete, `:178` excluded from backup, folder not in the App Group. The folder itself is not set to `complete` and WAL/SHM files created later might carry the default class. Device-only check, F-04 |
| §4 Removed on sign-out, revocation, leave | True | `AccountDataEraser.erase` `:48-56` removes every location and the DB key; search `SearchIndexStore.swift:60-72` |
| §4 App-switcher privacy blur only while leaving, default on | True | `HaloApp.swift:307-321` (cover), `:488-490` (active → cover off; background → on; inactive covers only when leaving from active) |
| §5 TLS through the SDK, never `disable_ssl_verification` | True | No reference in `ios/` (check-tls); `Bootstrap.swift` |
| §5 ATS on, no exceptions | True for Beta/Release; Debug allows local networking | `Info.plist` has no `NSAppTransportSecurity`. Debug uses `Info-Debug.plist` with `NSAllowsLocalNetworking` only (plain http to the dev homeserver on the local network); `project.yml:84-88` wires it to Debug only, check-tls enforces this. Cannot reach a public host over http |
| §5 Access token only in `Authorization` of documented direct calls | True | The four `Bearer` sites: `ServerAccountData.swift:38`, `MatrixAccountPasswordPort.swift:41`, `MatrixDevicesPort.swift:36,75`, all to the session homeserver; KLIPY calls carry no Matrix token (COMPOSER_PANELS §6) |
| Deep links (`matrix:`, `matrix.to`) | True | `HaloApp.swift:372,382` route into `MatrixLinkCoordinator.handle`; a room or user link only opens a confirmation (`MatrixLinkCoordinator.swift:56-63`), joining or starting a chat needs the person's yes (`confirm`, `:68`); Spotlight activation only opens a chat the app already shows |
| Pasteboard | Partly | Message and report copies are the person's own explicit actions. The recovery key now uses `SensitivePasteboard` (local only, expires in 2 minutes). Reading the pasteboard: only for pasting an image into the composer (`ComposerPanels.swift:448,462`) |
| App Group sharing with NSE and Share extension | True | One group; NSE and Share get the same Keychain group; the share inbox is encrypted by the class default and removed with the account (`FileShareInbox.swift`, `AccountDataEraser`) |
| §1 no third-party analytics | True | Not found in `Package.swift` / `project.yml`; SDK's Sentry crates dormant (`sentryConfig: nil`, D113) |

## 4. Findings

| ID | Severity | Status | Finding | Evidence |
|---|---|---|---|---|
| F-01 | low | fixed | No lint for `debugPrint`/`NSLog` and for `Logger` strings without `privacy:`; SECURITY §6 promised both | `.swiftlint.yml`; `scripts/test_swiftlint_rules.py` |
| F-02 | medium | fixed | "Copy key" on the recovery-key sheet used `UIPasteboard.general.string`: readable by every app and synced to the person's other devices by Universal Clipboard, kept until overwritten | was `SettingsView.swift:575`; now `SensitivePasteboard.copy` (local only, 120 s expiry), `SensitivePasteboardTests` |
| F-03 | low | open (accepted) | Accessibility identifiers include full Matrix ids (`search-hit-!room::$event`); visible only to assistive technology and test harnesses, and they appear in XCUITest dumps. Not a log, not sent anywhere. Fix would be hashing the identifiers, which the UI tests rely on | `FeatureSearch` hit rows |
| F-04 | low | open | The search folder is not itself `complete` and WAL/SHM files created after `protectFiles()` could carry the default class; SECURITY §4 already says the protection was not checked on a device | `SearchIndexStore.swift:166-187`; verify on a device (M18) |
| F-05 | low | open (not Halo's) | In a developer-attributed run, `com.apple.network` logs request URLs with the user id, and `com.apple.Accessibility` logs a screen label (message text) when a test harness is attached. Apple's logging, redacted on user devices; nothing in Halo writes these | log scan, §2 |
| F-06 | info | fixed | `testGoldenPathAgainstDevHomeserver` could not sign in: the keyboard's return key is also labelled "Continue", so `app.buttons["Continue"]` matched two elements | `HaloUITests.swift:384` now submits with the keyboard |

Open high findings: **none**. Open medium findings: none.

## 5. What was not covered
- Anything that needs a physical device: file-protection classes of the SDK stores and the search index while locked, the Keychain class after a reboot, the NSE and share extension under a real lock, the app-switcher snapshot.
- The `HaloUITests` that sign in were not all green on a fresh iOS 26.5 simulator after the sign-in fix: the golden path's accessibility audit reported 2 issues, `testMessageSearchOpensAHit` found no hit on a fresh index, and `testInChatSearchTakesTheComposersPlace` failed a layout assertion (`room-search-prev` 11 pt off). These are not security findings and were not investigated. Only `testSentPhotoStaysVisibleAndShowsDeliveryState` passed end to end.
- Server side (Synapse, MAS, Sygnal configuration), the prebuilt SDK binary itself (supply chain is covered by the pin and checksum only), and Apple's push path.
- Legal review (privacy policy, App Review disclosure of the dormant Sentry crates): stays with the founder, M22-4.
- A penetration test, fuzzing of the Matrix content parsers, and a review of the Rust SDK's own code.

## 6. Re-running
```
scripts/check-tls.sh                      # also in scripts/prepush.sh
swiftlint --strict                        # also in scripts/prepush.sh
scripts/advisory-check.sh                 # network; before each release and SDK bump
xcrun simctl spawn <udid> log show --style compact --info --debug --start "<time>" --predicate 'process == "Halo"' > session.log
scripts/log-scan.py session.log --plain "<text the test sent>" --ignore "label: '|identifier: '|XC_kAX|xctest|XCTest|predicate"
```
