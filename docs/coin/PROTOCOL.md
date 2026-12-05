# Halo Coin — Event Protocol (HCP v1)

> Status: accepted (D185–D187, [ADR-0032](../adr/0032-halo-coin.md)) · Evidence: [FEASIBILITY_AUDIT](FEASIBILITY_AUDIT.md) ·
> Code: `HaloDomain/Coin/` (Phase 1: models, canonical JSON, hashing, reducer)

## 1. Rules
1. **Matrix events are the only history.** Every Halo client computes every ledger from the room's events with the same pure
   reducer (`CoinReducer`); nothing else is authoritative. Projections are derived and may be dropped at any time.
2. **Encrypted rooms only (D185, K5).** All four event types are message-like events sent through the SDK's queued raw send, so
   in an encrypted room the server sees only `m.room.encrypted` plus the cleartext `m.relates_to`. Halo never sends or reads a
   Coin event in an unencrypted room. **No Coin event is a state event** (D186, §2). The one state event is the discovery
   marker (§4.7, D193): it says only that a ledger exists and carries no Coin data.
3. **Points, not money (D185, K9).** A Coin balance has no cash value; there is no exchange, cash-out or transfer outside Halo.
4. **Identity and authority come from Matrix, ordering from the chain.** Who acted is the event's `sender` (and, for the
   coordinator, the sending device from the decryption's `EventEncryptionInfo.senderDeviceId`). The order of the ledger is the
   chain's `seq`/`prev`, never `origin_server_ts` or arrival order.
5. **One coordinator writes the chain (D185, K7).** Matrix can't prevent two writers; the protocol makes a second writer
   *visible*: two valid entries with the same predecessor are a **fork** and freeze the ledger until the issuer resolves it.
6. **Integers only (K4).** Amounts, supplies and balances are integers in `1 … 2^53 − 1` (amounts) or `0 … 2^53 − 1` (sums).
   A JSON number with a fraction or an exponent makes the event invalid.

## 2. Why the config is an encrypted timeline event, not state (D186)
| | State event (`m.room` state, key `""`) | Message-like timeline event (chosen) |
|---|---|---|
| E2EE in Halo's build | **No.** State is encrypted only with the SDK feature `experimental-encrypted-state-events` (MSC4362) *and* a room created with encrypted state; Halo's FFI is built with features `sentry` only (`ios/SDKVERSION.md`) **[VERIFIED SDK `b93751e` `crates/matrix-sdk/src/room/mod.rs` `send_state_event_raw`, `room/futures.rs` `should_encrypt`]** | **Yes.** `Timeline.sendRawQueued` encrypts in encrypted rooms (V-SDKPATCH-2, `InteropTests.queuedRawSend`) |
| Readable through the SDK | Yes on classic sync with Halo's patched `Room.stateEvents(stateEventTypeFromString:)` **[VERIFIED `coinDiscoveryMarker`, 2026-12-04]**; the older note in `MatrixStickerPorts.swift` predates it | Yes, decrypted, like interactive updates (IMV-1) |
| History of versions | Last writer wins per state key; earlier versions only by walking the timeline | Every version is a chain entry (`config` with `seq`) |
| Who may change it | Room power levels (server-enforced) | The chain's authority rules (client-enforced, §6) |

A state-event config would show the currency, cap and coordinator to every homeserver in the room, so the claim "Coin events
are end-to-end encrypted" would be false. Halo therefore sends the config as an encrypted timeline event. What stays visible to
homeservers in an encrypted room, for every Coin event: the sender, the time, the room, the size, the fact that an event is a
`m.reference` to the ledger's genesis event, and the number of such events.

## 3. Event types and relations

| Type | Role | Relation | Sender |
|---|---|---|---|
| `one.mbm.halo.coin.config` | **Genesis** (`seq` 0): creates the ledger and currency | none | the issuer |
| `one.mbm.halo.coin.config` | Chain entry (`seq` ≥ 1): update, authority transfer, takeover, fork resolution | `m.reference` → genesis | coordinator or issuer (§6) |
| `one.mbm.halo.coin.intent` | A holder asks for a transfer or burn | `m.reference` → genesis | any member |
| `one.mbm.halo.coin.settlement` | Chain entry: mint, reward, transfer, burn, system transfer, reject | `m.reference` → genesis | coordinator |
| `one.mbm.halo.coin.checkpoint` | Chain entry: the coordinator's statement of supply and balances | `m.reference` → genesis | coordinator |

**Ledger ID = currency ID = the genesis event ID.** Both are immutable (an event ID can't change). The relation keeps every
event findable through `/relations/{genesis}/m.reference` even in encrypted rooms. Halo never edits Coin events; an `m.replace`
of a Coin event is ignored and only the original content counts (as IMP §8, D177).

## 4. Content

Every Coin content has `"v": 1`. Unknown fields are ignored for reading but are part of the hash (§5). Content larger than
32,768 bytes is invalid. Accounts are Matrix user IDs, or the reserved account `"treasury"` (the ledger's own reserve).

### 4.1 Genesis (`one.mbm.halo.coin.config`, no relation)
```json
{
  "v": 1, "seq": 0, "epoch": 0, "op": "genesis",
  "currency": { "code": "STAR", "name": "Book club stars", "decimals": 0 },
  "supply_cap": 1000000,
  "coordinator": { "user": "@alice:example.org", "device": "ABCDEFGHIJ" }
}
```
| Field | Rule |
|---|---|
| `currency.code` | 1–12 of `A-Z 0-9`; display only (two ledgers may share a code; identity is the genesis event ID) |
| `currency.name` | 1–64 characters |
| `currency.decimals` | 0–6; display only (amounts are always integers) |
| `supply_cap` | optional; 1 … 2^53 − 1; absent = no cap below 2^53 − 1 |
| `coordinator` | the first coordinator: a user ID and a device ID (D185, K6: the issuer's device or a bot account's device) |

The issuer is the genesis event's `sender`.

### 4.2 Chain entries (all have these fields)
| Field | Rule |
|---|---|
| `seq` | integer ≥ 1; exactly the predecessor's `seq` + 1 |
| `prev` | 64 lowercase hex characters: the predecessor's entry hash (§5) |
| `epoch` | the authority epoch the entry is written in (§6) |
| `op` | operation, per type below |

### 4.3 `one.mbm.halo.coin.settlement`
| `op` | Extra fields | Effect |
|---|---|---|
| `mint` | `to` (user or `"treasury"`), `amount` | supply += amount; `to` += amount |
| `reward` | `to` (user), `amount`, optional `reason` (≤ 200) | as `mint`, labelled a reward |
| `system_transfer` | `to` (user), `amount`, optional `reason` | `treasury` −= amount; `to` += amount |
| `transfer` | `intent` (event ID), `from`, `to`, `amount` | `from` −= amount; `to` += amount |
| `burn` | `intent`, `from`, `amount` | `from` −= amount; supply −= amount |
| `reject` | `intent`, `reason` (`insufficient_balance`, `expired`, `invalid`, `declined`, `cap_exceeded`, `not_member`: the recipient wasn't a joined member at settle time, D190) | none; the intent is consumed |

`transfer` and `burn` copy the intent's terms; the reducer checks that they match the intent (§7).

### 4.4 `one.mbm.halo.coin.intent`
```json
{ "v": 1, "op_id": "0b6f6c1e-8a51-4a5e-9f3a-2f3c6d1c9e47", "action": "transfer",
  "to": "@bob:example.org", "amount": 25, "memo": "for the snacks", "expires_at": 1798761600000,
  "m.relates_to": { "rel_type": "m.reference", "event_id": "$genesis" } }
```
`action` ∈ {`transfer`, `burn`}; `to` only for transfers (a user ID other than the sender); `memo` ≤ 200; `expires_at` optional
(milliseconds). `op_id` (1–64 characters) de-duplicates retries from several devices of the same sender. **There are no account
nonces (K8):** an intent is identified by its event ID and can be consumed at most once.

### 4.5 `one.mbm.halo.coin.config` chain entries
| `op` | Sender | Extra fields | Effect |
|---|---|---|---|
| `update` | coordinator | optional `name`, optional `supply_cap` (≥ current supply) | display name / cap change; `code` and `decimals` never change |
| `authority` | coordinator | `coordinator` {user, device}; `epoch` = current + 1 | hands the chain to a new coordinator |
| `takeover` | issuer | `coordinator` {user, device}; `epoch` = current + 1; optional `abandon` | the issuer replaces an unreachable coordinator |
| `resolve` | issuer | `abandon`: [entry hashes]; `epoch` = current | ends a fork (§8) |

### 4.6 `one.mbm.halo.coin.checkpoint`
```json
{ "v": 1, "seq": 812, "prev": "…", "epoch": 2, "op": "checkpoint",
  "supply": 54000, "balances": { "@alice:example.org": 1200, "treasury": 50000, "…": 2800 } }
```
Must equal the computed supply and the non-zero balances after its predecessor; ≤ 500 accounts. In v1 a checkpoint is checked,
never used as a starting point (K8: no Merkle trees; a trusted start for late joiners is future work, V-COIN-E2EE-1).

### 4.7 Discovery marker (state `one.mbm.halo.coin.ledger`, D193)
A member who can't decrypt the genesis (they joined later, history isn't shared, V-COIN-E2EE-1) would otherwise not see the
ledger at all: an undecryptable event's type is hidden, so it can't be told apart from a chat message. The issuer's device
therefore sets one **cleartext** state event per ledger:

```json
// type one.mbm.halo.coin.ledger, state_key = the ledger ID
{ "protocol": "one.mbm.halo.coin", "v": 1, "ledger": "$genesis" }
```
- **Content: exactly these three keys.** `ledger` is the ledger ID, which is also the creation reference (the genesis event
  ID, §3). There are no balances, amounts, transactions, currency, cap, coordinator or member data. A marker with any other key
  is `malformed`.
- **Sender:** the issuer's device, through the coordinator loop, once per ledger. The room's power levels decide whether it
  may (`state_default`). Without a marker the ledger still works; only newcomers who can't decrypt it don't see it.
- **What it proves: only that the issuer declared a ledger.** It doesn't prove the ledger is valid, complete or has any
  balance. It is not a coordinator signature or a cryptographic proof, and the reducer never reads it.
- **Trusted only when consistent.** All of these must hold:
  - the content is well formed and the version is 1;
  - the state key is `ledger`;
  - the server has that event in the room;
  - the event's cleartext `sender` is the marker's sender;
  - the event went over the wire as `m.room.encrypted` with a ciphertext and isn't redacted;
  - it has the shape of a genesis: the server answers with exactly that event ID and room, it isn't a state event, and it has
    no cleartext `m.relates_to` (a genesis has no relation, §3).

  Anything else (`malformed`, `wrongProtocol`, `unsupportedVersion`, `keyMismatch`, `genesisMissing`, `senderMismatch`,
  `notEncrypted`, `genesisRedacted`, `notGenesis`) shows nothing.
- **How it is used:**
  - A consistent marker whose genesis this device **can't decrypt** is listed as a ledger whose status is `incomplete`. It has
    no currency, balance or history; no zero is shown, and nothing can be requested, appended or settled on it.
  - A genesis this device **can decrypt** decides by itself: a valid genesis is read as usual (the marker adds nothing), and
    anything else is no ledger, whatever the marker says.
- **No marker, no inference.** An encrypted event without a consistent marker is never taken for a Coin event.
- **States** (`CoinLedgerStatus`):
  - *not discovered*: no consistent marker and no readable genesis. There is no value; nothing is shown.
  - `declaredUnreadable`: shown like `incomplete`. It is never produced by the reducer.
  - `incomplete`, `complete`, `degraded` and `frozen`: from the reducer, as in §8.

**Lifecycle (D193 review).** Room state can't be deleted, only replaced, and the server keeps one current event per type and
state key.
- **Emptied or redacted marker.** Its content is `{}`, so it is `malformed` and the ledger is hidden again (*not
  discovered*). The issuer's device sets it again at its next start.
- **Replaced by another member allowed to set state.** Even with the same content, the sender no longer matches the genesis
  (`senderMismatch`), so the ledger is hidden: a replacement is never taken for the issuer's declaration.
- **Replaced by the issuer's own account** (any device) with the same content. This is the same claim by the same account;
  Halo can't tell it from the original and doesn't need to. Different content is `malformed` or `keyMismatch`.
- **Conflicts.** Ledgers never share a state key. Two writers of one key end with the single value state resolution picks.
  A member with enough power can keep hiding a ledger from newcomers (the issuer's device puts the marker back at each start),
  but can never make it show as someone else's or as readable.

**What can and can't be verified.**
- **Power levels.** The server checks them when the marker is sent. A client sees only the room's *current* power levels
  (the SDK has no state-at-event), so Halo doesn't claim to check that the original sender was allowed, and doesn't use power
  levels for markers at all.
- **What trust rests on.** The evidence is the marker event's `sender` and the genesis event's `sender`. Both are asserted by
  the senders' homeservers, as for every Matrix event, and they must be the same account. A homeserver that forges its own
  users' events could forge both, exactly as it could forge any Coin event's sender.
- **What a marker can't show.** It can't prove that the event it names decrypts to a genesis. The issuer's account could
  point a marker at one of its own encrypted messages; a newcomer would then see a "points you can't read yet" row with no
  balance and no actions, and nothing else.
- **Where it lives.** Markers are read from the SDK's copy of room state at each look, and Halo stores nothing about them.
  Deleting or rebuilding the search index leaves them untouched, and two devices agree as soon as both have synced the
  room's state.
- **Visible to the homeserver,** which also sees the sender and time of every Coin event anyway:
  - that the room has a Halo Coin ledger;
  - which event starts it;
  - who declared it.

  Everything else stays encrypted. That is the trade-off of D193: newcomers can see a ledger exists, in exchange for the
  server knowing the room uses Coin.

### 4.8 One ledger per room; points only to members (D194)
- **One ledger per room.** Of the valid geneses in a room, the one with the earliest `(origin_server_ts, event_id)` is the
  room's ledger. Every client with the same geneses picks the same one. Any other genesis in that room is ignored: it is not
  shown, and nothing is requested on, appended to or settled on it. A client refuses to send a genesis to a room where it
  already knows a ledger, read or declared (§4.7). Two geneses sent at once both reach the room; the earlier one wins. A device
  that hasn't read the earlier one (history it can't decrypt, D193) may treat a later one as the room's ledger until it does.
- **Points only to members.** A transfer, mint, reward or system transfer to a user is sent only when the sender's client knows
  the recipient is joined to the room; an unknown answer refuses too. The coordinator rejects a transfer to someone who isn't
  joined (`not_member`). When it can't read the membership, it waits for a later pass instead of settling or refusing.

## 5. Canonical form and hashes (K3)
- **Canonical JSON** = RFC 8785 (JCS) restricted to Halo's value set: objects, arrays, strings, `true`/`false`/`null` and
  integers in ±(2^53 − 1). Keys sorted by UTF-16 code units; strings escaped as JCS/ECMAScript `JSON.stringify` (`\"`, `\\`,
  `\b \f \n \r \t`, other controls `\u00xx` lowercase, everything else literal UTF-8); integers in plain decimal. Duplicate keys,
  fractions, exponents and out-of-range integers are rejected when parsing. Implemented in Halo (`CanonicalJSON`), not taken from
  a library.
- **Entry hash** = lowercase hex SHA-256 (swift-crypto `Crypto.SHA256`, D187) of the canonical form of
  `{"content": <content without "m.relates_to">, "ledger": <genesis event ID>, "room": <room ID>, "sender": <sender>, "type": <event type>}`.
  The genesis hash omits `"ledger"` (its own event ID isn't known when it is written). Event IDs, timestamps and devices are not
  hashed.

## 6. Authority
- **Epoch 0** coordinator = genesis `coordinator`. An `authority` or `takeover` entry starts the next epoch with its coordinator.
- A `settlement`, `checkpoint`, `update` or `authority` entry is valid only if `sender` = the epoch's coordinator user **and** the
  sending device = the epoch's coordinator device **and** `epoch` = the current epoch. An entry with no known device is never a
  coordinator entry (this is what makes Coin encrypted-room only).
- An entry from the coordinator *user* whose device the reader can't tell (decrypted with a key shared on invite or forwarded,
  read without encryption info) is not applied **and** not skipped: the walk stops before it and the ledger is `incomplete`
  (`unknownDevice`, D192). A known other device, or another user, is `unauthorized` and skipped as before.
- A `takeover` or `resolve` entry is valid only if `sender` = the issuer (any device).
- Room power levels are **not** consulted when reading (D185, K7; the SDK has no state-at-event, audit §D6). The composer only
  lets admins create a ledger; the server itself can't check custom types in encrypted rooms.

## 7. Reduction (`CoinReducer`)
Input: the genesis and every event that relates to it (decoded, redacted or undecryptable), in any order. Output: the ledger
state, a status and the ignored events with reasons. Steps:
1. **Decode** each event; malformed content, wrong `v`, wrong relation or an `m.replace` → ignored.
2. **Filter by author before anything else:** chain entries and undecryptable events count only when their sender is the issuer
   or a coordinator user the verified chain names; others are ignored (they can't fork, gap or freeze a ledger).
3. **Hash** every decodable chain entry; build the tree by `prev`.
4. **Walk** from genesis. At each entry, its children are the entries whose `prev` is its hash, `seq` is one more and that are
   **valid** in the state reached so far (§6 authority plus the op's rules). Invalid children are ignored.
5. **Apply** a settlement with checked arithmetic: balances never negative, never above 2^53 − 1; supply never above the cap.
   `transfer`/`burn`: the intent must exist, belong to this ledger, have `action`, `sender = from`, `to` and `amount` equal to the
   entry's, not be expired at the settlement's `origin_server_ts`, and its event ID and `(sender, op_id)` must not have been
   consumed before in the chain. Otherwise the entry is invalid (the coordinator should have sent `reject`).
6. **Ends:** one valid child → continue; none → this is the head; two or more → fork (§8).
7. **Pending intents** = valid intents not consumed on the verified chain, ordered by `(origin_server_ts, event_id)` (display
   only).

## 8. Status, forks, gaps, redactions

| Status | When | Balances shown |
|---|---|---|
| `complete` | Genesis to head verified; no fork, gap, redaction or unreadable chain event | at the head |
| `rebuilding` | Set by the application while events are still being read (never by the reducer) | last known |
| `incomplete` | A chain entry or intent the chain needs is missing or undecryptable (gap: an orphan entry from a known author, or a settlement whose intent isn't available) | at the last verified entry |
| `degraded` | A chain entry or its intent was redacted, a checkpoint disagrees, or the coordinator built on an invalid entry | at the last verified entry |
| `frozen` | Two valid entries share a predecessor and no valid `resolve`/`takeover` abandons all but one | at the fork point |

Priority when several apply: frozen > degraded > incomplete > complete. **Never report `complete` for a history the device
hasn't fully read and verified.** "Complete" means: contiguous from genesis to the newest head this device holds; Matrix can't
prove that no newer entry exists (audit §F.8).

**Duplicates:** two entries with the same hash on the same predecessor are one entry delivered twice (the same sender sent the
same content, for example after a re-queued send): the one with the lower event ID counts, the other is a `duplicate` and is not a fork.

**Fork resolution:** the issuer sends a `resolve` (or `takeover`) entry *on the branch to keep* whose `abandon` lists the first
entry hash of every other branch at that fork. Exactly one branch may abandon all the others; otherwise the ledger stays frozen.

**Redactions:** a redacted chain entry keeps its sender and relation but loses its content, so it can't be hashed: the walk stops
before it (`degraded`). If the server strips the relation on redaction (room versions differ), the entry no longer relates to the genesis and shows as a gap (`incomplete`) instead; either way the ledger stops at the last verified entry. A redacted intent: its settlement still applies if `from` is the intent's sender (known after redaction),
with `degraded` (the terms can no longer be checked). A redacted genesis removes the ledger.

**Membership (open, Q-COIN-LEAVE):** membership is not part of the ledger. Leaving, a kick or a ban sends no Coin event, so the
account's balance stays and every reader still sees it; the person can't spend it because the homeserver refuses their intents.
Their own client drops its projection on leave. On rejoin it rebuilds from the genesis: entries sent while they were away have
no Megolm keys on their devices, so the walk stops there and their ledger is `incomplete` (V-COIN-E2EE-1), while the coordinator,
which has the full chain, settles their new intents normally. v1 doesn't yet say whether settlements to non-members are
rejected, whether the issuer can reclaim a balance, or how a rejoiner gets the missing keys.

## 9. Personal ledger
For one account, the personal ledger lists every ledger in which the person holds a balance or has a pending intent: ledger ID,
room, currency, balance, status. It is a projection over the room ledgers (`CoinPersonalLedger`); currencies never mix.

## 10. Limits and what Matrix does not guarantee
- A homeserver accepts any event from a joined member; every rule above is applied by every Halo client when reading.
- Timestamps come from the sender's homeserver: they decide only intent expiry and display order.
- Withholding the newest entries is undetectable; late joiners without old Megolm keys see `incomplete` (V-COIN-E2EE-1).
- Coin events are invisible in other Matrix clients and create no unread count or push; a transfer doesn't notify its recipient
  in v1 (Q-COIN-NOTIFY).
- Cross-homeserver ledgers follow from Matrix federation but are not yet tested (V-COIN-FED-1).
