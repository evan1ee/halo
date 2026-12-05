# Coin and history sharing on invite (MSC4268): test report

V-COIN-E2EE-1 · 2026-12-04 · D192, D193 · tests: `CoinHistoryShareTests.swift`, `CoinDiscoveryContractTests.swift` · Q-COIN-HISTORY decided (D193)

**Question:** a member arrives after a ledger started. Can they read it if Halo turns on the SDK's experimental "share room
history on invite" (MSC4268)? And does Coin stay safe when they can read only part of it?

## 1. The test-only switch

- `MatrixSessionPort.sharesHistoryOnInvite`. Only the internal initialiser takes it (default `false`), and it calls
  `ClientBuilder.enableShareHistoryOnInvite(true)`. The public initialiser that the app, the NSE and the share extension use
  never sets it.
- `HistoryShareSwitchTests.productionDefault` checks the default. A session with the switch on leaves the next session
  unchanged: the setting is per client, with no global state.
- Nothing outside the tests passes the switch (checked with a grep: the only reference is `MatrixSessionPort.swift`).
  Halo's room history visibility and global settings are unchanged.

## 2. How it was tested

These are contract tests against the local Synapse: `infra/test/run.sh interop 'coinInvitedMember(sharesHistory:)'
coinReinvitedMember coinPartialKeys`.

- **Accounts.** Every member is a fresh account's first device, which cross-signs itself. The tests wait until that device
  is `verified`.
- **Coordinator.** Ann creates the ledger and mints through `CoinService`.
- **What each newcomer's device is checked for:**
  - what it decrypts, read the way a rebuild reads it;
  - what the search indexer's repair writes to `search-index.sqlite`;
  - what `CoinReducer` makes of those rows.
- **Comparison.** Every decrypted payload is compared with Ann's own decrypted copy.
- **Invariant, checked in every view.** If any event can't be decrypted, or can't be tied to a device, the ledger is
  never `complete`. A `complete` ledger always has Ann's head and balances.

## 3. Results (pinned SDK b93751e + Halo patch)

| # | Scenario | Decrypts | Ledger on the newcomer's device |
|---|---|---|---|
| 1–2 | Invited after the genesis and 2 mints, sharing **off** | 0 of 3 | absent (the genesis can't be read, so there's no ledger) |
| 1, 3 | The same, sharing **on** | 3 of 3 | `incomplete` (`unknownDevice`) |
| 3 | Another room, joined without an invite (sharing on) | 0 of 2 | absent: sharing only happens through invites |
| 4 | Invited, leaves, 1 mint sent while away, invited again | 3 of 3 (the entry sent while away decrypts) | `incomplete` (`unknownDevice`) |
| 4 | …then a later entry | 4 of 4; the new entry carries Ann's device | `incomplete` (the earlier entries still have no device) |
| 6 | Bob leaves, a mint is sent, Bob rejoins **without** an invite | 3 of 4; the entry sent while he was away doesn't decrypt | `incomplete` (`undecryptable`, `unknownPredecessor`) |
| 6 | Dave is invited by Bob, who holds part of the keys | 3 of 4 (Bob passes on keys he got from Ann's bundle) | `incomplete` |

All decrypted payloads were the same as Ann's. No view was `complete` while it had a key or a device missing.

## 4. SDK limitations found

1. **Sending requires a verified device.** With the switch on, sending from a device that isn't cross-signed fails with
   `SendingFromUnverifiedDevice`. This applies to every encrypted room, not just Coin.
2. **The bundle goes only to cross-signed devices.** Ann's client didn't share history with a device that hadn't
   cross-signed itself yet, and there was no error: the invitee simply couldn't decrypt.
3. **The invite must arrive before the join.** The invitee imports the bundle only if it knew the inviter before it
   joined (`pre_join_room_info.inviter`). If it joins by room ID before its sync has delivered the invite, nothing is
   imported. A later invite fixes it.
4. **No sending device for bundle keys.** Events decrypted with a key from a bundle came back without a sending device:
   `EncryptionInfo.sender_device` was empty. Coin needs the coordinator's device (PROTOCOL §6), so it can't check those
   entries. Halo reads the device through its debug-dump workaround (D188); the planned accessor is Q-COIN-FFI-DEVICE.
   Recheck at the next SDK bump.
5. **The feature is marked experimental in the SDK.** Retrying an interrupted bundle download is still on its own TODO
   list.

## 5. Coin rule tightened (D192)

- **Before.** Coin skipped a coordinator entry with no known device as `unauthorized`. So a ledger whose only entries were
  decrypted from a bundle could show **`complete` with balance 0**.
- **Now.** The reducer stops at such an entry and marks the ledger `incomplete` (`unknownDevice`). An entry from a
  *different* known device, or from another user, is still `unauthorized` and skipped. The issuer's `takeover` and
  `resolve` entries are valid from any device, as before.
- This makes Coin stricter, never looser: the coordinator only settles on a `complete` ledger, so nothing is decided on
  entries it can't check.
- **Accepted risk.** Someone holding the coordinator's own account could post an unencrypted entry with no device and
  stall the ledger at `incomplete`. PROTOCOL §6 already treats the coordinator's account as trusted.

## 6. Security implications of turning it on

- **Invitees read old messages.** An invitee can decrypt everything the inviter's device holds for rooms with `shared`
  history. That covers every chat message, not only Coin, from before they were invited. Halo users today expect new
  members to see nothing old.
- **Partial history spreads.** What gets shared depends on which keys the inviter holds. A member who holds only part
  can pass that part on (scenario 6), and nobody sees a warning about it.
- **Trust in bundles rests on the inviter.** Shared keys depend on the inviter's cross-signing. The SDK sends bundles only
  to cross-signed devices; Halo makes sure of the inviter's own cross-signing only when the account is set up.
- **It is all or nothing.** The switch applies to every room the client is in. Turning it on for Coin rooms alone would
  need a per-room flag, which the SDK doesn't have.

## 7. Recommendation for the product decision (Q-COIN-HISTORY)

**Keep it off in 1.0.** Reasons:

- It doesn't make a newcomer's ledger usable: limitation 4 leaves every shared entry without a device, so the ledger
  stays `incomplete`.
- It changes what new members can see in every chat.
- It blocks sending from devices that aren't verified.

**Revisit when both of these hold:**

- the SDK gives a sending device for keys imported from a bundle (or Halo's patch exposes the bundle's forwarder, so
  Coin can accept "forwarded by a verified inviter");
- the founder wants history-on-invite for chats in general, as its own privacy decision.

**For Coin newcomers in the meantime**, the targeted fix is still a coordinator-signed checkpoint as a trusted starting
point (PROTOCOL §4, future work). Key backup also helps a member's own new devices.

**Decided (D193): sharing stays off; a discovery marker closes the gap below** (PROTOCOL §4.7, `coinDiscoveryMarker`).

**Product gap (closed by D193).** When a newcomer can't read the genesis, the ledger doesn't appear at all, rather
than appearing as `incomplete`. An undecryptable event's type is hidden, so Halo can't tell it is a ledger.

## 8. Discovery marker results (D193, `coinDiscoveryMarker`)

Setup: history sharing off. Ann's coordinator loop sets the marker; Bob is a member from the start; Dave joins later.

| Case | Result |
|---|---|
| Genesis decryptable (Bob) | Read from the genesis, `complete`; the marker adds no second entry |
| Genesis undecryptable, marker present (Dave) | One declared ledger, `incomplete`, issuer Ann; no state, balance or history; `request` refused |
| Genesis undecryptable, no marker (Dave, second room) | Nothing listed; the encrypted genesis isn't taken for a Coin event |
| Marker present, later history incomplete (Bob after leave and rejoin) | `incomplete` (`undecryptable`, `unknownPredecessor`); not declared twice |
| Malformed or inconsistent markers | Each refused, for its own reason: an extra `balance` key → `malformed`; state key ≠ ledger → `keyMismatch`; no such event → `genesisMissing`; Bob's message → `senderMismatch`; a cleartext message → `notEncrypted`; Ann's reply (a relation) → `notGenesis`; a redacted event → `genesisRedacted` |
| Marker alone | Never a `CoinLedgerState`, never `complete`, never a balance (unit tests too: `CoinDiscoveryTests`, `CoinServiceTests`, `CoinWalletViewModelTests`) |

The marker as stored on the server has exactly `protocol`, `v` and `ledger`.

Lifecycle (`coinMarkerLifecycle`, Ann's phone and tablet, Bob with power 50):

| Case | Result |
|---|---|
| Two devices, one not syncing | The phone lists the declared ledger, the tablet doesn't yet; after sync both list it. Neither ever gets a ledger state; `request` throws `COIN_LEDGER_NOT_READY` |
| Index deleted and rebuilt | The marker is still found (it lives in room state); the issuer's rebuilt service doesn't send it again |
| Replaced by Bob | `senderMismatch`, ledger hidden on both devices; the issuer's restarted service sets it again |
| Emptied (`{}`) | `malformed`, hidden on both devices until the issuer sets it again |
