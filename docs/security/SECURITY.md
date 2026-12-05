# Security

## 1. Threat model (summary)

| Asset | Threats | Main controls |
|---|---|---|
| Message content (E2EE) | Server operator, network attacker, device thief, logs/backups leaking | Megolm/Olm via the SDK; device verification; file protection; no content in logs; iCloud backup exclusion of caches; the search index as in §4 |
| Crypto keys and sessions | Theft from the device, the Keychain or backups | SDK crypto store encrypted with a passphrase from the Keychain (`afterFirstUnlockThisDeviceOnly`, not synced) |
| Access tokens | Theft → account takeover | Keychain only; never logged; OIDC refresh rotation |
| Metadata (who, when) | Server operator, push gateway, Apple | Minimise: `event_id_only` pushes; no third-party analytics |
| App integrity | Supply chain (dependencies, prebuilt binaries) | Pinned versions + checksums; licence/source gate; build from source before external distribution |

## 2. End-to-end encryption considerations
- All crypto runs in matrix-rust-sdk (vodozemac). Halo never handles key material directly.
- New rooms created by Halo are encrypted by default (DMs and private rooms) **[DECISION D60]**.
- Unverified devices: show an "unverified" state; sending into rooms with unverified devices follows the SDK's default room-key recipient strategy (configurable via `ClientBuilder.room_key_recipient_strategy` **[VERIFIED F-FFI-18]**; the SDK default is kept, D117).
- Identity changes of contacts are shown above the composer until accepted (ENCRYPTION_AND_DEVICES FR-7, M18-1; AC-SEC-1). A verified contact's change is shown as serious. Someone who lost the recovery key and every device can reset the identity from Settings → Security after a plain list of what is lost (M18-3, AC-SEC-3). A message the SDK refuses to send for an encryption reason says why and can be sent anyway only after the person chooses it (M18-2, AC-SEC-2). Not yet: contact verification.
- **Unencrypted surfaces** users must know about: image packs/stickers (F-SPEC-3), room names/topics/avatars (state), push metadata (room/event ids to Sygnal and Apple).

## 3. Key and session storage
| Secret | Where | Accessibility | Shared with NSE |
|---|---|---|---|
| Session (tokens, device id), per account | Keychain `session.v2.<account hash>` (ADR-0031); legacy `session.v1` read to migrate and still written for the active account for one release (Q-MA-1) | `afterFirstUnlockThisDeviceOnly` | Yes (access group) |
| Account registry (ids, store folder names, display names; no secrets) | App Group defaults `accountRegistry.v1` | App Group | Yes |
| SDK store passphrase | Keychain `sdk-store-passphrase.v1` (32 random bytes) | same | Yes |
| Halo field-encryption key | Keychain `halo-db-key.v1` | same | Yes |
| Recovery key | **Never stored** by Halo; shown once on setup for the user to save; "Copy key" uses a local-only pasteboard item that expires after 2 minutes (`SensitivePasteboard`, M18-12) | — | — |

`kSecAttrSynchronizable = false` for all items (no iCloud Keychain sync).

## 4. Secure local persistence
File protection `completeUntilFirstUserAuthentication` for all Halo/SDK files; caches excluded from iCloud backups
(`isExcludedFromBackup`; set on the stores folder (SDK stores and `halo.sqlite`), the share inbox, the search folder, the chat-shortcuts file, `halo-event-times.json`, and the MetricKit payloads, `AccountDataEraser`, M18-4, M19-7, AC-SEC-4); field encryption in `halo.sqlite` ([../data/PERSISTENCE.md](../data/PERSISTENCE.md) §3).

**Message search index (D123, ADR-0024).** To search encrypted rooms, the text of decrypted messages must be readable by SQLite on the device. This is the one place where Halo stores E2EE content without its own encryption:
- The text never leaves the device and is never sent to the server to search; end-to-end encryption between people is unchanged.
- Protection (D124): `complete` (unreadable while the phone is locked), in the app's private folder (not the App Group: no extension needs it), excluded from backups. History fetched while locked waits in a holding file encrypted with a Keychain key, under `completeUntilFirstUserAuthentication` like drafts. Deleted text is overwritten (`secure_delete`, FTS5 `secure-delete`). The protection itself was not checked on a device (M18).
- Residual risk: someone with the unlocked phone or code running as Halo can read it, as they can read the chats themselves.
- Removed on sign-out and revocation, and per room on leaving or forgetting it (AC-SRCH-6, AC-SRCH-8).
Screenshots in the app switcher: a privacy blur when backgrounding (setting, default on) **[DECISION D61]**. It covers the screen only while the app is leaving (active → inactive → background), so the snapshot is blurred, and is lifted as soon as the app comes back; it is never shown during a cold launch and carries no icon (D105).

**App Lock (D147, M20-15).** An optional lock in front of everything Halo shows, for someone holding the unlocked phone. The device does the checking (`LAContext` `.deviceOwnerAuthentication`, in `HaloPlatform.LocalAuthenticationPort`; Face ID or Touch ID with the passcode as the fallback, so a locked-out sensor never locks the person out); Halo stores no secret for it.
- **When it locks:** a cold start with no stored background time (first launch, a crash in front, a restart) is locked; otherwise Halo locks when the chosen delay (Immediately, 1, 5, 15 minutes, 1 hour) has passed since the scene went to `.background`. The policy (`AppLockPolicy`) reads a wall and a monotonic clock (`CLOCK_MONOTONIC_RAW`, which counts sleep and can't be set) and locks if either says so, or if the monotonic one is behind the stored stamp (a restart). Setting the date back can't extend the delay, setting it forward locks sooner. The stamp is in the app's own defaults (not the App Group), cleared whenever Halo is in front.
- **What it covers:** a window of its own above everything (so a sheet that was open can't stay readable) shows the lock screen, which shows no chat name, avatar or message; with App Lock on the same window is also the app-switcher cover while Halo leaves the screen (D61, D105, whatever "Hide content in app switcher" says). Content behind is disabled and hidden from VoiceOver, and the hardware-keyboard shortcuts are unplugged while locked. Links, notification taps, Siri/Spotlight opens and shares set their state behind the lock and show after unlock.
- **Turning it on or off** needs the same check; without a device passcode it stays off. If the passcode is removed later, Unlock fails and says to set one again (it doesn't open).
- **Widgets** can't authenticate: with App Lock on the unread-chats widget reads no names and shows counts only (the unread widget already did). The app writes the switch to the App Group (`AppLockSharedFlag`) and reloads the widgets; the flag holds no secret.
- **Share extension** reads the switch and asks the device every time before it reads the session, stages or shows anything; a dismissed or failed check shows the lock screen with Unlock and Close. Its `NSFaceIDUsageDescription` is in its Info.plist.
- **Not covered:** notification previews (iOS's own setting applies, the NSE is unchanged); chat names the person put into Siri and Spotlight (D88, a separate opt-in that leaves the app); someone with the passcode.
- **Debug only:** `-halo.debug.authResult` scripts the device's check for UI tests (`ScriptedAuthenticationPort`, `#if DEBUG`, absent from Beta and Release).

## 5. Network security
- TLS via the SDK (rustls with aws-lc-rs, F-FFI-1); system trust store plus the SDK's built-in roots.
- **Never** call `disable_ssl_verification` (exists in the builder, F-FFI-18) outside a debug-only local-CA setup; `scripts/check-tls.sh` (in `scripts/prepush.sh`) fails when Swift code references it, handles URL authentication challenges, builds a trust credential, lowers the TLS minimum below 1.2, or when a shipping Info.plist (app, extensions; Beta/Release) carries any ATS exception. Debug builds use `Info-Debug.plist`, which allows only `NSAllowsLocalNetworking` (plain http to the local dev homeserver); `project.yml` may use that file for Debug only (M18-12).
- ATS stays enabled with no exceptions; the Sygnal and homeserver endpoints use HTTPS.
- Halo makes direct HTTP calls only for documented exceptions (sticker state fetch, option B in STICKERS §9; KLIPY GIF/sticker search and media, COMPOSER_PANELS §6 / D98, without any Matrix token; message search's `/messages` and `/event` reads, ADR-0024), through the same TLS settings, with the access token in the `Authorization` header only where one is sent.

## 6. Logging restrictions (hard rules)
| Never log | Instead |
|---|---|
| Message bodies, formatted bodies, sticker bodies, file names | Event type + length |
| Access/refresh tokens, passphrases, recovery keys, Keychain values | Nothing |
| Full Matrix IDs (users, rooms, events) | `HaloLog.id(x)` → short salted hash (salt per install) |
| Media URLs (`mxc://`) | Hash |
| Push tokens | Last 4 characters |
Lint (`.swiftlint.yml`, run by `scripts/prepush.sh`, rules tested by `scripts/test_swiftlint_rules.py`): `no_print` rejects `print(`, `debugPrint(` and `NSLog(`; `logger_interpolation_needs_privacy` rejects a `Logger`/`os_log` string with an interpolation that has no explicit `privacy:`. Session check: `scripts/log-scan.py <exported unified log>` looks for full Matrix IDs, `mxc://`, tokens, recovery keys, push tokens and given plain text, and exits 1 on a finding from Halo's subsystem; run it on a recorded session before a release (report: [SECURITY_REVIEW_2026-12.md](SECURITY_REVIEW_2026-12.md)). The SDK's own tracing is not written to stdout or the system log (`MatrixBootstrap.tracingConfiguration`).

## 7. Private repository practices
- The repository is private (D2); branch protection on `main` (when collaborators join).
- No secrets in the repo: APNs keys, signing certificates, Sygnal config secrets, MAS client secrets live in the password manager / CI secrets; `infra/` uses `.env.example` files only.
- Secret scanning: `gitleaks` in CI (planned for M0) and a pre-commit hook.
- Signing: automatic signing locally; certificates never committed.

## 8. Dependency security
See [LICENSE_COMPLIANCE.md](LICENSE_COMPLIANCE.md) and [DEPENDENCY_INVENTORY.md](DEPENDENCY_INVENTORY.md). Additionally: the SDK is pinned by exact version + checksum; bumps are reviewed (changelog + security advisories, e.g. vodozemac/matrix-sdk-crypto advisories) before merge.

## 9. Vulnerability response
The disclosure policy is [../../SECURITY.md](../../SECURITY.md) at the repository root: reports go to halo@mbm.one (D141); we aim to acknowledge within 5 working days; no bounty; issues in the Matrix SDK or its cryptography go to the Matrix.org Foundation's own policy. Advisories: `scripts/advisory-check.sh` checks every pinned version (the SDK framework's Rust crates from the inventory CSV, `matrix-rust-components-swift`, GRDB) against the GitHub Advisory Database and the upstream repositories' published advisories (public data only), and exits 1 when one affects a pinned version. Run it before every release and every SDK bump; an advisory that is shown not to apply is recorded with its reason in `docs/security/advisory-ignore.txt`. Result of the review: [SECURITY_REVIEW_2026-12.md](SECURITY_REVIEW_2026-12.md).
