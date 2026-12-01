# Feature: Authentication and Session

> Priority: P1 · Milestone: M0 (password), M5 (OIDC) · Modules: FeatureAuth, HaloApplication.SessionCoordinator, adapter `SessionPort`, HaloPlatform `KeychainPort` · Requirements: R-P1-AUTH

## 1. Purpose
Sign in to a Matrix homeserver, keep the session safe and restore it silently.

## 2. User stories
- As a user I enter my server (or user ID) and sign in with my server's preferred method (OIDC or password).
- As a user I stay signed in across launches and the NSE can read my messages while the phone is locked (after the first unlock).
- As a user, when my session expires, I re-authenticate without losing my local data.

## 3. Functional requirements
- FR-1 Server discovery from a server name, a URL or a user ID (`server_name_or_homeserver_url`, `server_name_from_user_id`) **[VERIFIED F-FFI-4, F-FFI-22]**.
- FR-2 Show the login methods the server offers (`homeserver_login_details`).
- FR-3 OIDC via `url_for_oauth` + `ASWebAuthenticationSession` + `login_with_oauth_callback`; abort with `abort_oauth_auth` **[VERIFIED F-FFI-22]**.
- FR-4 Password login with `login(username, password, deviceName, deviceId)`.
- FR-5 ~~Reject servers without native sliding sync~~ — **removed by [DECISION D81]** (R-17): since Halo uses classic `/sync` (`D74`), homeservers without native sliding sync are accepted as long as they offer password or OIDC login.
- FR-6 Persist the session (`Client.session()`) in the Keychain, access group shared with the NSE, accessibility `afterFirstUnlockThisDeviceOnly`.
- FR-7 Persist token refreshes from the session delegate immediately: every process (app, NSE, share extension) passes the port a synchronous Keychain writer, called inside the SDK's cross-process refresh lock, so the process that takes the lock next reads the new pair and not the one it replaced (AC-REL-6). The coordinator doesn't write a refresh a second time, later, possibly over a newer pair.
- FR-8 Logout: `logout()`, delete the pusher, wipe the Keychain items, SDK stores and `halo.sqlite` for this account. An
  unreachable server doesn't hold the person on the spinner: the work before logout (unsent receipts and sticker use, the
  pusher; started together) and the server logout each get 2 s (`signOutTimeout`), then sign-out goes on and the local data
  is erased. The requests aren't cancelled; offline, the server may keep listing the session until it's removed elsewhere.
  A request still running after the session is let go of can't read or write the stored session (a late token refresh).
- FR-9 Soft logout (token invalid, data kept): re-auth sheet; after success, continue with the same stores.
- FR-10 Without an account (D130): the server screen says that accounts come from a provider and that Halo doesn't create them, and
  links to the public list at `servers.joinmatrix.org` (opened outside the app; labelled as not run by Halo).

## 4. Non-functional requirements
- Restore to an interactive room list ≤ 1 s (NFR-1). No secrets in logs. Device display name: "Halo (iPhone)".

## 5. User flows
```mermaid
flowchart LR
  A[Welcome] --> B[Enter server / user ID] --> C{Login methods}
  C -- OIDC --> D[Web auth sheet] --> F[Session saved]
  C -- password --> E[Username + password] --> F
  F --> G[Verify this device?] --> H[Room list]
```

## 6. State transitions
`SignedOut → Discovering → ChoosingMethod → Authenticating → Restoring → Ready`, `Ready → SoftLoggedOut → Authenticating`,
`Ready → SigningOut → SignedOut` (see [../architecture/SYSTEM_DESIGN.md](../architecture/SYSTEM_DESIGN.md) §3).

## 7. Data models
`ServerDetails { homeserverURL, supportsOIDC, supportsPassword, slidingSync: Bool }`;
`StoredSession` (opaque, serialised upstream session; only the adapter decodes it); `AccountID = UserID`.

## 8. API boundaries
`SessionPort` (adapter), `KeychainPort` (platform). FeatureAuth uses `SessionCoordinator` only.

## 9. Error scenarios
Unknown server · a server without password or OIDC sign-in (`unsupported`) · wrong password (`unauthorized`) · OIDC cancelled (`cancelled`) ·
network down (`network`) · Keychain unavailable before the first unlock (`storage`) → each with a specific message.

## 10. Edge cases
Server delegation (`.well-known`) · a user ID on a different server than the delegated homeserver · two quick taps on login ·
app killed during OIDC (the callback arrives on relaunch — discard it if there's no pending state).

## 11. Acceptance criteria
- AC-AUTH-1 Password login on the dev Synapse reaches the room list.
- AC-AUTH-2 Killing and relaunching the app restores without the network (D103: the stored homeserver URL is used as is; before 2026-11-23 the restore ran server discovery first, which needed the network). `HaloUITests.testSignedInLaunchOpensOnChats` times a cold launch to the first chat row.
- AC-AUTH-3 Revoking the token on the server → soft-logout sheet; after re-auth, cached rooms are still there.
- AC-AUTH-4 Logout removes every per-account file and Keychain item — and the Spotlight entries, widget data and pusher. `AccountDataEraser` removes the stores folder (SDK stores, `halo.sqlite`), the share inbox, the search folder, the chat-shortcuts file (and with it Spotlight and the widgets' chat names), the database key and the KLIPY shelf; the pusher is removed before sign-out and the badge reset by the read-state reset. `AccountDataEraserTests` list a container before and after. The same erase runs at launch when no session is stored but files are (a restore from a backup, an app killed while signing out). **Not tested:** the Spotlight index and the pusher on a device 📱, and a restore to a new device (ROADMAP M18-4).
- AC-AUTH-5 A complete OIDC sign-in, refresh in the app and the NSE, soft logout and sign-out work against MAS (V-OIDC-1). **Verified on the MAS stack** (M18-6, `OIDCContractTests`, `scripts/contract-test.sh`, see [../../infra/dev/README.md](../../infra/dev/README.md)); the stack gives access tokens 60 s, so every refresh is real. Automated: sign-in through MAS's own login and consent pages with no browser (`MASAuthorizationDriver`), completed through `SessionCoordinator` and sync started · a refresh after the access token expired, the stored session holding the new pair and still good for a relaunch · **AC-REL-6**, the app and a notification-extension port (restored from the same stored session and store folder, wired as `NotificationService` wires it) refreshing at once, and the extension refreshing while the app's own Keychain write is still in flight, neither signed out and the last stored pair alive · a session ended at MAS: the app signs out with `unauthorized`, the Keychain item and stores are erased (an OIDC session MAS revoked has a dead refresh token, so it is a hard sign-out; the re-auth sheet of FR-9 is for a token the server may accept again) · sign-out erasing the Keychain item and the stores. **Not automated, founder by hand on one public server:** that sign-out ends the session at MAS. The SDK revokes through MAS's revocation endpoint and refuses one that is not HTTPS, which the dev stack's is (the test checks the revoked refresh token only against an `https://` server); and the whole flow against a real provider's web pages, `ASWebAuthenticationSession` and a real push. The extension's lightweight runtime is not exercised: a test process has one SDK runtime.

## 12. Test requirements
Unit: `SessionCoordinator` state machine with a fake `SessionPort`. Integration: S-AUTH-1..4 against the dev
Synapse + MAS ([../testing/INTEGRATION_TESTS.md](../testing/INTEGRATION_TESTS.md)). UI: the login smoke test and
`testSignInExplainsWhereToGetAnAccount` (FR-10; it needs a signed-out simulator).

## 13. Open questions
None. (Q-SIGNUP decided: D130. Q-MAS-ACCOUNT decided: web account page, D117.)
