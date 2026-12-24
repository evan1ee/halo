# Recovery key on Halo Web

**Status: approved and implemented.** Level 3 in [FEATURE_WORKFLOW.md](../development/FEATURE_WORKFLOW.md). The decision is recorded
as ADR-0036 in [ARCHITECTURE_RATIONALE.md](../ARCHITECTURE_RATIONALE.md).

## Problem

Someone who signs in on a new browser can enter their recovery key in Settings. Before this change it never worked, even with the right
key, so older encrypted messages stayed unreadable there.

A recovery key doesn't open the message backup directly. It opens *secret storage*: a small set of encrypted secrets in the account,
which holds the backup's own key and the keys that verify a device.

```
recovery key  →  secret storage  →  backup key         →  message keys  →  older messages
                                 →  cross-signing keys  →  this device is verified
```

Halo Web called `restoreKeyBackupWithPassphrase`, which skips secret storage and treats the text as an old-style backup passphrase.

### Confirmed

Run on 2026-12-24 with matrix-js-sdk 45.2.0 in Node, against local Synapse, with a temporary account whose recovery was set up by
matrix-js-sdk:

| Case | Result |
|---|---|
| The old code, right key | Fails: "Salt and/or iterations not found" |
| The old code, backup that has a passphrase salt | Fails, and leaves a wrong backup key stored on the device |
| Decoding the key and using it as the backup key | Fails: doesn't match the backup. Decoding alone is not a fix. |
| Through secret storage, on a device that had stored a wrong key | Restores 1 of 1, replaces the wrong key, and another device sees this one as verified |
| Through secret storage, well-formed but wrong key | Rejected; nothing stored |
| Key with one changed character | Rejected by its checksum |
| Key pasted with a line break or non-breaking space | Rejected by the SDK's decoder, though the key is right |
| Passphrase chosen when recovery was set up | Works once turned into the secret storage key |

A key created by Halo iOS (iOS 27 simulator) was then used in the finished web app: the browser was verified, signed by the account's
identity, and a message sent from iOS before the browser existed became readable.

## Goals

1. The recovery key from Halo iOS, or another Matrix client, restores message history on the web.
2. The same step verifies the browser, as it does on iOS.
3. A wrong key changes nothing, on the device or in the account.
4. Halo says what happened, including a partial result.

**Not included:** creating or replacing a recovery key on the web, resetting the identity, and backups from old clients that have no
secret storage. See "Follow-ups".

## Decision

`web/src/matrix/recovery.ts` holds the logic. `client.ts` supplies the SDK's `getSecretStorageKey` callback, which it lacked.

### Steps

1. **Find the secret storage key description.** If there is none, stop: this account has no recovery key.
2. **Read the input.** Remove all whitespace and decode it as a recovery key. If that fails and the description includes a passphrase,
   derive the key from the text exactly as entered. Otherwise it is mistyped.
3. **Check the key** against the description before using it. A mismatch stops here.
4. **Verify this device:** only if all three cross-signing secrets are in secret storage *and locked with this key*, call `bootstrapCrossSigning({})`. It imports them and
   signs this device.
5. **Load the backup key** with `loadSessionBackupPrivateKeyFromSecretStorage`, which checks it against the server's backup before storing it.
   The server is asked directly before Halo says there is no backup, because the SDK reports a failed request the same way.
6. **Turn on the backup and restore:** `checkKeyBackupAndEnable`, then `restoreKeyBackup`. Messages on screen refresh through the existing
   `Decrypted` listener.

Steps 4 and 5–6 are independent. If one fails, the other still runs, and both results are shown.

### Rules

- **Recovery never creates or replaces account keys.** When the secrets are missing, `bootstrapCrossSigning` doesn't fail: it makes a new
  identity and overwrites secret storage before asking the server. Step 4's check prevents that. It must stay directly before the call and
  have its own test.
- **The key lives only for the attempt.** The callback returns it only while an attempt runs and returns nothing otherwise. It is cleared on
  success, failure and sign-out, and never logged or saved by Halo. The SDK keeps the *backup* key in its crypto store, as it does today.
- **One attempt at a time.** If the session changes during an attempt, its remaining steps and result are dropped.
- **Limit the server's passphrase settings.** The server supplies the iteration count, so Halo refuses more than 5,000,000 rather than
  freezing the page.
- **`restoreKeyBackupWithPassphrase` is no longer used.** It stores a key before checking it.

### Wrong keys already stored

No migration is needed. The SDK doesn't trust a key that doesn't match the backup, so it uploads nothing with it, and a successful recovery
replaces it, as the test above shows.

## What people see

The section becomes "Recovery key", with the note "Verifies this browser and restores your older encrypted messages." The field turns off
autofill. The Verified status and device list refresh afterwards.

| Result | Shown |
|---|---|
| Working | "Restoring…" with the number of keys so far |
| Verified, all keys restored | "This browser is verified. Restored 120 message keys." |
| Some keys unreadable | "Restored 118 of 120 message keys. Some older messages may stay unreadable." |
| Keys exist, none readable | An error, never "Restored 0 of 120" as if it had worked |
| Verified, no backup | "This browser is verified. There's no message backup on this account." |
| Verified, restore failed | "This browser is verified, but your older messages couldn't be restored. Try again."; the input stays |
| Restored, not verified | "Your messages were restored, but this browser couldn't be verified." |
| Mistyped or wrong key | "That recovery key doesn't match. Check it and try again." (the iOS text); the input stays |
| No recovery key on the account | "This account has no recovery key. Set one up in Halo on iPhone, or verify with another device." |
| Offline or server error | "Couldn't reach the server. Try again."; the input stays |

The input stays after every failure, so there is no separate Retry button. It is only in the open form and goes when Settings is closed.

`getDeviceSecurityInfo` used to report a backup as active when one merely existed. Nothing shows that value; it now means that this
device uses the backup.

## Risks

- **Verifying is a real change in trust.** Once verified, the browser receives message keys from the person's other devices. That is the
  purpose, and it needs the recovery key, but the note must say so before they press the button.
- **A script running in Halo's origin** could read the key as it is typed. This is true of any web client and is not made worse here.
- **Large backups** are downloaded in one response by the SDK. Progress is shown; the page may be slow on a phone.
- **A key replaced on another device** a moment ago may not have synced yet. The old key could then pass step 3, but step 5 rejects a backup key
  that doesn't match the server's backup.

## Rejected

- **Only decoding the key:** tested, doesn't work.
- **Restoring without verifying:** a smaller change, but other people's devices could still withhold new keys from this browser, and iOS does
  both with the same key.
- **Separate fields for key and passphrase:** people don't know which one they have, and the two can be told apart reliably.
- **Trying the key directly on the backup when there is no secret storage:** only helps accounts set up by very old clients.

## Tests

- **Unit, fake crypto:** step order; missing cross-signing secrets never call `bootstrapCrossSigning`; wrong key stores nothing; each partial
  result; sign-out mid-attempt; the callback returns nothing before and after an attempt; the iteration limit.
- **Unit, real decoder:** line breaks, non-breaking spaces, a changed character, a passphrase containing spaces.
- **Component:** every row of the table above, including that the input stays after a wrong key.
- **Live, local Synapse:** set up recovery on one device, restore on a fresh one, read an older message and see it verified; a wrong key; a
  device that already stored a wrong key; an account with no cross-signing secrets keeps its identity.
- **By hand, iOS 27 simulator:** a key created in Halo iOS restores on the web. The iOS session list has no verified label, so the browser's
  signature was checked on the server.

The live tests create an account per run with `infra/dev/create-user.sh` and deactivate it: matrix-js-sdk loses the new signing keys when it
resets the identity of an account that already has one.

## Stages (done)

1. `recovery.ts`, the callback, unit and live tests, and the iOS check.
2. The Settings section with its messages, the refresh, and the corrected backup value.

Both land together: stage 1 alone would leave the old, misleading texts in place.

## Follow-ups

- Create or replace a recovery key on the web. Until then, a person without iOS or another client can't set one up.
- Offer recovery right after sign-in, as iOS does, instead of only in Settings.
