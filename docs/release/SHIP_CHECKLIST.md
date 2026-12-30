# Halo — Release Readiness & Ship Checklist

Tracks permanent release gates and historical blockers recovered from Git history (`489b2d68`). As of 2026-12-06, `evan1ee/halo` has no GitHub Issues; if issues are opened later, link them here instead of duplicating status.

Status legend:
- **Confirmed unresolved** — verified directly in current `main` code or config.
- **Previously unresolved; current status unknown** — external service, legal/founder action, physical device, or test not re-verified here.
- **Verified resolved** — confirmed via CI, tests, or repository state.
- **Obsolete** — superseded by later architecture or SDK decisions.

## 1. Permanent Release Requirements (Every Beta / 1.0 Cut)
- All CI workflows and `scripts/prepush.sh` green on `main`; local adapter contract, interop, fault, and scenario suites green (`scripts/contract-test.sh`, `infra/test/run.sh`).
- Bump `MARKETING_VERSION` (`YYYY.MINOR.PATCH`) and `CURRENT_PROJECT_VERSION` in `ios/Config/Base.xcconfig`.
- Run `scripts/advisory-check.sh` and confirm `docs/security/inventory/rust-deps-matrix-sdk-ffi.csv` matches `ios/SDKVERSION.md` (`licenses.yml`).
- Check the Xcode archive Privacy Report: all four `PrivacyInfo.xcprivacy` manifests (app, NSE, Share, Widgets) match actual behavior (`docs/release/APP_STORE_METADATA.md`).
- Run the scale gate (`HALO_SIM="iPhone Air" scripts/scale-gate.sh` against `infra/dev/scale-fixtures.py up`).
- Review read-state auditor reports from the prior Beta; rehearse hotfix branch before 1.0 submission; enable phased release for 1.0 (stop rule: any P0 or crash-free sessions < 99.5% over 14 days).
- **Rollback rule:** never re-promote an older build that ships an older `matrix-rust-sdk` version over an existing user store; ship a fix-forward build instead (`ios/SDKVERSION.md`).

## 2. Unresolved Blockers & Open Decisions

| ID | Description | Status |
|---|---|---|
| `M27-6` | Halo Coin wallet (`FeatureCoin`) stays behind `#if DEBUG` (`ios/App/Composition/CoinAssembly.swift:64`) until founder legal sign-off on [LEGAL_COPY_DRAFT.md](../coin/LEGAL_COPY_DRAFT.md) and personal ledger polish. | **Confirmed unresolved** |
| `GA-26` / `M22-3` | Decide whether KLIPY search telemetry (`q`, region, per-install `customer_id`, IP) must be declared in `PrivacyInfo.xcprivacy` and App Store nutrition labels (`APP_STORE_METADATA.md`). | **Confirmed unresolved** |
| `Q-APPSTORE` | Replace `[https://YOUR_DOMAIN/support]` and `[https://YOUR_DOMAIN/privacy]` placeholders in [APP_STORE_METADATA.md](APP_STORE_METADATA.md) and publish [SUPPORT.md](SUPPORT.md) / [PRIVACY_POLICY.md](PRIVACY_POLICY.md). | **Confirmed unresolved** |
| `R-14` / `V-PUSH-3` | Request Apple `com.apple.developer.usernotifications.filtering` entitlement; NSE currently falls back to silent empty passive content (`ios/NotificationService/NotificationService.swift:120`). | **Confirmed unresolved** |
| `R-18` | Classic sync (`SyncSettingsV2`) exposes no sync filter / lazy-load members in pinned SDK `26.11.17-halo.3` (`MatrixSessionPort.swift`); requires upstream `matrix-rust-sdk` change + SDK bump. | **Confirmed unresolved** |

## 3. Legal Approvals

| ID | Description | Status |
|---|---|---|
| `V-LEGAL` / `M22-4` | Written legal sign-off before external TestFlight / public release: proprietary licence & clean-room review, Apache `NOTICE` / MPL source pointers, export compliance (`ITSAppUsesNonExemptEncryption` / BIS self-classification), and trademark check ([LICENSE_COMPLIANCE.md](../security/LICENSE_COMPLIANCE.md)). | **Previously unresolved; current status unknown** |
| `Q-COIN-LEGAL` | Legal review of [docs/coin/LEGAL_COPY_DRAFT.md](../coin/LEGAL_COPY_DRAFT.md) ("points with no cash value") before removing the `M27-6` `#if DEBUG` gate. | **Previously unresolved; current status unknown** |

## 4. Production Service Readiness

| ID | Description | Status |
|---|---|---|
| `R-24` / `GA-26` | Deploy production/Beta Sygnal gateway (`infra/sygnal/README.md`) and populate `HALO_PUSH_GATEWAY_URL` in `ios/Config/Beta.xcconfig` and `ios/Config/Release.xcconfig` (both currently empty). | **Confirmed unresolved** |
| `Q-KLIPY-PROD` | Request KLIPY production API access in the KLIPY Partner Panel before Beta 1 (test key is capped at 100 req/hr; `Base.xcconfig` leaves `HALO_KLIPY_API_KEY` empty for local override). | **Previously unresolved; current status unknown** |
| `Q-REVIEW` / `M22-8` | Seed and verify the App Review account on the founder's production homeserver (`infra/review/seed.py` → `infra/review/check.py`; [infra/review/README.md](../../infra/review/README.md)). | **Previously unresolved; current status unknown** |
| `M18-6` (HTTPS OIDC) | Manually verify server-side OIDC sign-out revocation against a public HTTPS homeserver (local HTTP MAS stack cannot test HTTPS-only revocation). | **Previously unresolved; current status unknown** |

## 5. Physical-Device & Cross-Client Verification
All items below are **Previously unresolved; current status unknown** (require physical hardware or manual third-party client testing):
- **Release NSE soak:** re-run encrypted push soak on a **Release** build (2026-12-02 perf build showed "Encrypted message" at ~13 MB vs 7.1–8.6 MB decrypted on Debug; root cause undetermined).
- **Communication notifications (`V-PUSH-5`, ADR-0048):** the App ID needs the Communication Notifications capability before a device build can be signed. Then check on an iPhone with real pushes: sender name and photo in direct and group chats, a second account's name, App Lock, Reply and Mark as read, locked phone; and NSE memory on a **Release** build (`nse-metrics.jsonl`, `footprintMB`, `contentMs`).
- **LifeShare (`V-LIFE-2`, `V-LIFE-3`):** real HealthKit + Apple Watch totals comparison on physical iPhone (`V-LIFE-2`); manual check of LifeShare rendering in Element Web and Element X (`V-LIFE-3`).
- **Cards & Effects (`M23`, `M25-3`, `V-CARD-2`, `IMV-3`, `IMV-4`, `IMV-5`):** two-phone Effects & Cards checks, Element Web/X rendering of card steps (`V-CARD-2`) and IMP roots (`IMV-3`), cool iPhone 16 perf (`IMV-4`).
- **Halo Coin (`V-COIN-REBUILD-1`):** 5,000-entry ledger rebuild on physical iPhone 16 including encrypted events (simulator cleartext passed in 4.2 s vs 10 s budget).
- **Notifications, Share & Security (`V-PUSH-4`, `V-SHARE-1`, `M18-10`, `M18-12` F-04):** Reply action from terminated app (`V-PUSH-4`), encrypted Share Extension with app closed (`V-SHARE-1`), App Lock / locked-device search-index & app-switcher snapshot check, Gallery limited-access / iCloud-only / Face ID timing.
- **Scale, Accessibility & iPad (`M17-4`, `M21-2`, `M21-5` / `AC-UX-9`, `M21-8`):** 1 h idle + `scale1000` on device, 3-person flow walk-through (`M21-2`), manual VoiceOver / Voice Control / hardware keyboard golden path (`M21-5`), iPad split/inspector/drag-drop (`M21-8`).

## 6. Known Failing or Environment-Dependent Tests

| Test / Suite | Notes | Status |
|---|---|---|
| `ChatListUITests.testMessageSearchOpensAHit` | Fixed drag reach (`0.48 → 0.16`, 24 iterations) when many matching chats sit above the lazy `"Messages"` section; verified passing on `iPhone 17` (`115.7 s`). | **Verified resolved** |
| `LaunchUITests.testSignedInLaunchKeepsOneChatList` | Verified passing in the full `HaloUITests` run on `iPhone 17` (`27.6 s`, entire `LaunchUITests` suite passed). | **Verified resolved** |
| `HaloUITests` simulator & env isolation | Run with `HALO_SIM="iPhone Air"` (not unconfigured `iPhone 17`), and export **only** `TEST_RUNNER_HALO_UI_TEST_*` variables (never full `contract.env`; see [infra/dev/README.md](../../infra/dev/README.md)). | **Confirmed operational constraint** |
| `AdapterContractTests` (`timeline` / `verifyInteractions`, `S29`) | Occasional timing/Synapse-rotation flakes noted historically; `scripts/contract-test.sh` enforces zero leftovers. | **Previously unresolved; current status unknown** |

## 7. Historical Items Verified Resolved or Obsolete

| ID | Summary | Status |
|---|---|---|
| `V-CRYPTO-LINUX-1` | `swift-crypto 5.2.0` builds and passes `HaloCore` on Linux CI (`.github/workflows/swift-linux.yml` green on `main`). | **Verified resolved** |
| `V-PUSH-5` (pushkin) | `infra/sygnal/halo_pushkin.py` implemented, unit-tested (`pushkin.yml`), and verified on APNs sandbox (`2026-11-24`). | **Verified resolved** *(prod deploy tracked in `R-24`)* |
| `V-COIN-E2EE-1` (live MSC4268) | `CoinHistoryShareTests` (`coinInvitedMember`, `coinReinvitedMember`, `coinPartialKeys`) pass against local Synapse; MSC4268 `#if DEBUG` guard verified in Release build + CI. | **Verified resolved** |
| Acknowledgements UI | `FeatureSettings/Acknowledgements.swift` + `acknowledgements.csv` + unit tests implemented (legal review of notices stays in `V-LEGAL`). | **Verified resolved** |
| `M20-2` / `M20-4` / `M20-7` | In-app voice playback (`AVAudioPlayerEngine`), poll voting (`MatrixTimelinePort.sendPollResponse`), and content reporting (`MatrixRoomPort.reportContent`) are implemented in code on `main`. | **Verified resolved** |
| Account lifecycle (Item 9) | In-app account registration (password UIAA dummy/token/terms/email + OIDC `prompt=create`, honest CAPTCHA fallback) and permanent account deactivation (`POST /_matrix/client/v3/account/deactivate` UIAA + OIDC `accountDeactivate` routing with full per-account local cleanup). | **Verified resolved (merged on `main`, PR #214)** |
| `R-21` | `MatrixTimelinePort.sendSticker` now sends `m.sticker` via `timeline.sendRawQueued` for offline retry (upstreaming the SDK patch remains `IMQ-8`). | **Verified resolved** |
| `V-PUSH-2` / `V-RS-7` / `D143` / `D113` | Stock Sygnal count pushes (replaced by `infra/sygnal`), Synapse sliding-sync counts (classic sync used), dedicated review server (replaced by `infra/review`), prebuilt-only SDK (replaced by `ios/SDKVERSION.md`). | **Obsolete** |
