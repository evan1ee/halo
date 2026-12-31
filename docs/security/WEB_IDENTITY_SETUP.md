# Identity setup on Halo Web

**Status: approved and implemented.** Level 3 in [FEATURE_WORKFLOW.md](../development/FEATURE_WORKFLOW.md). Builds on
[WEB_RECOVERY_KEY.md](WEB_RECOVERY_KEY.md), which covers restoring an identity that exists.

An account used only on the web had no cross-signing identity, so its browser could never be verified. Halo Web can now create the
identity, a message backup and the recovery key that opens both.

## When it is offered

`identityState` in `web/src/matrix/identity.ts` asks the server, never only this browser:

| State | Meaning | Offered |
|---|---|---|
| `none` | No identity, no recovery key, no backup | Set up |
| `unfinished` | This browser holds the published identity, and can open the backup if there is one, but no recovery key opens everything | Finish, keeping the identity and the backup |
| `set` | Everything else, including an identity from another device and an old recovery key or backup without an identity | Nothing. Settings shows the recovery key field and verifying with another device |

A failed request is an error, not `none`. The offer is a banner above the room list, which can be closed per account and state, and a
button in Settings & Security.

## Flow

1. Check the state.
2. Make the recovery key in the browser and show it once, with Copy and Download. Closing here changes nothing.
3. "I've saved it" continues at once after copying, downloading or selecting the key. Otherwise Halo warns first, as iOS does.
4. Check the state again, then create, in this order: identity, message backup, secret storage with all secrets.
5. Read the state from the server once more. Only `set` counts as success.

iOS creates everything first and shows the key afterwards. A browser tab is closed more easily than an app, so the web shows it first.

## Rules

- **An identity is never replaced.** New signing keys are made only in state `none`. They are first sent without a password: servers take a
  first identity that way, but not a replacement. If the server asks for authentication, Halo looks for an identity again before asking for
  the password and before sending it, because the password would also authorise a replacement.
- **The SDK's local view is not the account's.** After publishing fails, `isCrossSigningReady` is true for keys the server never received, and
  `bootstrapCrossSigning({})` then does nothing. So a new attempt passes `setupNewCrossSigning`, and Settings doesn't show "Verified" in
  state `none`.
- **The backup comes before secret storage.** Interrupted in between, the missing recovery key marks the account as unfinished. In the other
  order it would look like an account whose owner turned the backup off.
- **An existing backup is kept.** Creating one deletes the backup on the server, so it only happens when there is none.
- **The key is not stored.** It is in the open dialog and, while secrets are written, in the same `RecoveryKeyHolder` that recovery uses. Halo
  can't clear the clipboard later, unlike iOS.

## Limits

- Another client could create an identity between Halo's last check and the upload. On servers that don't ask for a password this is
  harmless, since they refuse to replace one without it. On the others a very small window remains.
- An account that authenticates with something other than a password, on a server that asks for it, is sent to Halo on iPhone.
- Someone who lost the recovery key and every verified device needs a reset: **Settings → Reset Encryption Identity**. It deletes the message
  backup, so messages that only the backup could open are lost, and the old recovery key opens nothing. If it fails after the identity was
  replaced, the new key is still shown, because nothing else can show it; "Finish setup" then makes another one if that key doesn't work.

## Tests

- **Unit:** every state, failed requests, order of the steps, resuming, password handling, an identity that appears meanwhile, sign-out.
- **Component:** the dialog and the banner.
- **Live, local Synapse** (`HALO_LIVE_SYNAPSE=1`): `identity.live.test.ts` covers interruption at each step and a second device;
  `e2e/identity.live.spec.ts` sets up a new account in the browser and restores it in another. Synapse takes a first identity without a
  password, so the password step is covered by unit and component tests only.
