# Feature: Several accounts

> Status: in progress on `feat/multi-account` (M26, D181) · Decision: [ADR-0031](../adr/0031-multi-account.md) ·
> Design, investigation and migration: [architecture/MULTI_ACCOUNT.md](../architecture/MULTI_ACCOUNT.md)

## 1. Purpose
Keep several Matrix accounts signed in on one iPhone and switch between them without signing in again, with nothing
(messages, keys, counts, drafts, pictures) crossing from one account to another.

## 2. User stories
- As a person with a work and a personal account, I switch between them from my avatar in one tap.
- I get notifications from every account and a tap opens the right account and chat.
- I remove one account without touching the others.

## 3. Functional requirements
- FR-1 Add an account (password or OIDC sign-in, the same screens as the first sign-in) from the account switcher; Cancel
  leaves the current account as it was. Signing in to an account already added switches to it.
- FR-2 The switcher lists each account: avatar, display name, Matrix ID, homeserver, unread indicator, "Sign in again"
  when its session ended; the active one is checked.
- FR-3 Switching shows the target account's chat list and its last navigation state; no sign-in, no lost drafts.
- FR-4 Remove an account: Sign out style alert (D180); signs that device out, removes its pusher and deletes only its
  local data. Removing the last account behaves as today's sign-out.
- FR-5 Pushes of every account are delivered and decrypted with that account's store; a notification for a non-active
  account names the account (Q-MA-3); tap, Reply and Mark read act on that account.
- FR-6 The app icon badge is the sum of every account's count (ADR-0021 rule applied per account).
- FR-7 One App Lock for all accounts; appearance, effects and emoji preferences are shared.

## 4. Non-functional requirements
At most 3 warm clients (Q-MA-2); inactive accounts catch up every 5 minutes and on their pushes; switching between warm
accounts shows the list within the D134 budget; V-MA-1 memory and energy on a device.

## 5. User flows
Avatar → switcher sheet → tap account (switch) · Add account → sign-in sheet → active · swipe → Remove → alert → removed.

## 6. State transitions
Per account: `notRestored → warm (idle) ⇄ active`; `any → needsSignIn` (soft logout or token rejected); `any → removed`.
Details: [architecture/MULTI_ACCOUNT.md](../architecture/MULTI_ACCOUNT.md) §2.2.

## 7. Data models
`AccountProfile` (id, homeserver, display name, avatar, added/last active, database location) in the account registry;
Keychain `session.v2.<hash>` per account. Architecture §2.1, §3.

## 8. API boundaries
`AccountManager`, `AccountSession` (HaloApplication); `AccountRegistryPort`, `KeychainPort.session(AccountID)` (HaloDomain);
`MatrixSessionPort` and `MatrixPushPort` per account (HaloMatrixAdapter); `AccountDataEraser` per account (HaloPlatform);
switcher in `FeatureProfile`, add-account mode in `FeatureOnboarding`.

## 9. Error scenarios
A session item that can't be read (Keychain locked) keeps the account and its files, marked unavailable, never erased.
A failed restore of one account leaves the others working. A pusher registration failure retries on the next token/session event.

## 10. Edge cases
Two accounts in the same room (every key is account + room); two accounts on different homeservers; the same account added
twice (switch, no second device); upgrade from one account (stays signed in); downgrade (Q-MA-1).

## 11. Acceptance criteria
- AC-MA-1 Signing out (removing) account B leaves account A's stores, database, search index, Keychain items and pusher.
- AC-MA-2 Two accounts on one homeserver both receive pushes after both registered.
- AC-MA-3 After a relaunch both accounts restore without sign-in and each decrypts its encrypted rooms.
- AC-MA-4 Switching shows only the target account's rooms, pictures, drafts and counts.
- AC-MA-5 A one-account install upgrades without signing in and behaves as before.

## 12. Test requirements
Architecture §8: `AccountDataEraserTests` (per account, orphans), `MatrixPushPort` payload tests, pushkin `halo_account`
passthrough, `AccountManager` tests, two-account contract tests (pushers, encryption, restoration), upgrade fixture,
targeted UI test for add → switch → remove.

## 13. Open questions
V-MA-1 passed (D183). Decided: Q-MA-1…4 ([OPEN_QUESTIONS](../OPEN_QUESTIONS.md)).
