# Points ledger on Halo Web

How the web client decides what a Halo Coin ledger is, and when it may say so. The protocol and its authority rules are
[ADR-0032](../ARCHITECTURE_RATIONALE.md); this records what a client must do so that a balance it shows is true.

## The problem it solves

The web client called a ledger `complete` whenever the entries it could read made a valid chain. It said nothing about entries it
couldn't decrypt, that were deleted, or that followed a gap, and it looked only at the messages loaded in the chat. A long room showed
"No ledger exists yet" with a button to create a second one. A coordinator writing on an old head would fork the ledger, which freezes it.

## Status

The status has the same meaning and the same words as on iOS. The first that applies wins.

| Status | When | Balances | Writing |
|---|---|---|---|
| `frozen` | Two valid entries follow the same one and the issuer hasn't chosen | Last verified | No |
| `degraded` | The issuer or a coordinator deleted an entry, built on an invalid one, or a settled request was deleted | Last verified | No |
| `incomplete` | An entry of theirs can't be decrypted or read, its predecessor or request isn't held, its device is unknown, its sender isn't proven, or the server couldn't be read to the end | Hidden | Only the coordinator, by hand, and only past unproven entries |
| `rebuilding` | The server is still being read | Hidden | No |
| `complete` | None of these | Shown | Yes |

Only events in the name of the issuer or of a coordinator the chain names can make a ledger incomplete or degraded. Other members can't
stall it. An unproven event can make it incomplete at most.

If the room's marker names a genesis this device can't decrypt, or a genesis isn't from a proven sender, the client says that a ledger
exists and offers nothing else. A new
ledger can be created only after the server was asked and named none.

## One set of rules, two reducers

`CoinReducer` (Swift) and `reducer.ts` are separate implementations. `docs/coin/conformance/coin_reducer_v1.json` holds ledgers with the
state each must give, including why events didn't count. iOS writes the file and checks it (`CoinConformanceTests`); the web checks the
same file. A rule change starts in Swift, and the web test fails until it follows.

A fraction or duplicate key makes an event malformed on both. The web sees content after `JSON.parse`, so it can't tell `1.0` from `1`
or see a duplicate key; no Halo client writes either.

## Collecting the events (`matrix/coinHistory.ts`)

1. **Find the genesis**: from the room's markers, and from any loaded Coin event's relation. The earliest valid one is the room's ledger.
2. **Read every relation** of the genesis from the server, page by page, and decrypt. A read that ends early leaves the ledger incomplete.
3. **Follow the sync** after that. A gap in the sync, or opening the room again, starts a new read.

Rules on what counts:

- **Only encrypted events.** Cleartext in an encrypted room could have been written by the server.
- **The sender must be proven.** The SDK is asked who encrypted the event: a device signed by the sender's identity counts, also without
  verifying that person. An unsigned or unknown device, or a key from the backup, doesn't. Events that aren't proven are asked about again at
  each view, because their device may be verified later. A key that belongs to somebody else makes the event as good as cleartext.
- **A changed identity must be accepted** (`matrix/identityChanges.ts`). Until then nothing of that person counts, old entries included. The
  change is remembered in `localStorage`, because the SDK forgets it when the old identity comes back. The ledger window shows who changed
  and has the button to accept. iOS keeps the same list in `halo.sqlite` and uses the notice in the chat.
- **The account's own events** count only while this browser is verified.
- **The device is found by the key** that encrypted the entry. The `device_id` beside the ciphertext isn't authenticated, so it is used only
  for a proven event whose device is no longer in the sender's list. Without that exception every ledger whose coordinator signed out an old device
  would be unreadable.
- **A message still being sent isn't an entry.**
- **Deletions are remembered.** A deleted event loses its type and relation, so the client keeps both while the page is open.

## Writing

An unverified browser sends nothing: no ledger, entry or request. The others couldn't tell who sent it.

Before each entry the client reads the ledger again and sends nothing unless it is complete, its head is the one on screen, and the rules
accept the new entry. One entry is sent at a time. If a send fails without an answer, the next attempt reads the ledger first, so an entry
that did arrive is seen.

Two tabs of the same session can still write at the same moment. That needs a lock shared between tabs and isn't solved here.

## Limits

- Keys restored from the message backup don't say who sent them, so what was read with them doesn't count and no balance is shown.
  iOS is the same.
- A new page load can't know that the **newest** entry was deleted before it: the server no longer lists it, and nothing refers to it.
  Later entries reveal the gap. iOS has the same limit on a device that never saw the entry.
- Without a marker, a ledger outside the loaded messages is found only when older messages are loaded.
- Nothing is stored, so the ledger is read again on each visit. That is one request per 100 entries.

## Rejected

- **Only adding the leftovers check to the old reducer.** The reducer would still not be given undecryptable entries or older history.
- **Loading the whole room history.** Relations return the ledger's events alone.
- **Compiling the Swift reducer to WebAssembly.** One implementation, but a second runtime in the bundle for 400 lines of rules.
- **Showing balances with a warning while entries are missing.** They are not anybody's balance; iOS hides them too.
