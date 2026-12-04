# Halo Coin — Client architecture (M27-2…M27-4)

> Status: accepted (D188, D189; [ADR-0032](../adr/0032-halo-coin.md)) · Wire: [PROTOCOL](PROTOCOL.md) · Roadmap: M27

How a Halo client sends Coin events, finds and reads ledgers, keeps a projection and, on the coordinator's device, writes the
chain. The reducer (`CoinReducer`, PROTOCOL §7) stays the only place that decides balances and status; everything here moves
events to it.

## 1. Layers
| Layer | Type | Role |
|---|---|---|
| HaloDomain | `CoinTransportPort`, `CoinLedgerSourcePort`, `CoinIndexPort` (ports); `CoinEvent`, `CoinReducer` | Contracts and rules, no I/O |
| HaloApplication | `CoinService` (per account, started by `MessageSearchEngine.attach`) | Reads ledgers, builds outgoing events, runs the coordinator loop on the pinned device |
| HaloMatrixAdapter | `MatrixCoinTransport`, `CoinEventExtractor` | Queued raw send; reading Coin events and their sending device from the SDK |
| HaloPersistence | `SearchIndexStore` (`coin_event`, `coin_outbox`, schema 4) | Derived rows, written only by `SearchIndexer` (as cards, D176) |

## 2. Sending (M27-2)
- `CoinTransportPort.send(_:to:)` queues one Coin event with `Timeline.sendRawQueued(eventType:contentJson:)` (ADR-0027) on a
  live timeline of the room, exactly as interactive updates (`MatrixInteractiveSendPort`). The queue survives a restart and
  being offline.
- Content is `CoinWire.content(of:)` plus `m.relates_to: {rel_type: m.reference, event_id: <genesis>}` for everything but a
  genesis. Built only in HaloDomain (`CoinOutgoing`), so the open timeline and the coordinator can't diverge.
- **Refused in an unencrypted room** (PROTOCOL §1.2): the adapter checks the room's encryption state first and throws
  `.invalidInput("COIN_ROOM_NOT_ENCRYPTED")`; nothing is queued.

## 3. Reading the sending device (D188, V-COIN-DEVICE-1)
The coordinator's entries are valid only from the pinned device (PROTOCOL §6), so every Coin event needs the device that sent it.
Verified in the pinned SDK (`b93751e` + Halo patch):
- **Live lane:** `Room.subscribeToMessageLikeEvents` delivers `RoomMessageLikeEvent.encryptionInfo.senderDeviceId`
  (`bindings/matrix-sdk-ffi/src/room/message_like_events.rs`). Used as is.
- **Timelines (history lane, ledger reads):** `EventTimelineItem` has no device accessor. The item's
  `lazyProvider.debugInfo().model` is the SDK's `{:#?}` dump of the item, which contains `encryption_info: Some(EncryptionInfo {
  … sender_device: Some("DEVICE") …})`. `CoinEventExtractor.senderDevice(inDebugModel:)` reads exactly that field.
  This is a debug format, not an API: the contract test `coinLedgerEncrypted` fails if it changes, and the proper fix is a
  `senderDeviceId()` accessor in Halo's FFI patch at the next SDK bump (Q-COIN-FFI-DEVICE, founder: it changes the SDK build).
- The device is "as claimed by the sender" (`EncryptionInfo` docs); Matrix authenticates it only when the sender's device is
  verified. The protocol uses it to keep *one device* writing (fork avoidance), not as a security boundary against the
  coordinator's own account.
- No device (unencrypted event, missing field): the event is read with `senderDevice = nil`, and the reducer doesn't apply a
  coordinator entry without a device and stops there: the ledger is `incomplete` (`unknownDevice`, D192).

## 4. Finding and reading ledgers (M27-2, D189)
- **Discovery** of genesis events (a genesis has no relation, and in an encrypted room the server can't filter by type):
  - live lane: a `one.mbm.halo.coin.config` listener per followed room (about 7 KB each, the same budget as polls: the 200 most
    recent rooms), next to the existing message, encrypted and redaction listeners. A room with a ledger (seen live or in the
    index) also gets listeners for the other three types, so its intents and settlements arrive live;
  - history lane: the history timeline's filter becomes `includeCustom` with the four Coin types, so backfill finds old
    ledgers too;
  - an open room's timeline (`MatrixTimelinePort`) admits the Coin types in its `includeCustom` list.
- **Reading one ledger** (`CoinLedgerSourcePort.read(ledger:in:)`):
  1. `/v1/rooms/{room}/relations/{genesis}/m.reference` (paged, `dir=f`) lists every event ID that relates to the genesis,
     whatever sync left out; the server keeps `m.relates_to` in the clear in encrypted rooms (as card resync, D177).
  2. An event-focused timeline at the genesis with the Coin `includeCustom` filter paginates **forwards** until every listed ID
     was seen or the end is reached; each item becomes a `CoinEvent` (content from `lazyProvider.latestJson()`, or `.redacted`,
     or `.undecryptable`; device per §3).
  3. Listed IDs never seen become "missing": the reducer sees a gap and the ledger is `incomplete` (PROTOCOL §8).
  The read is bounded (`maximumEvents` 10,000, `maximumPages` 100); a ledger beyond it is `incomplete` with the reason
  recorded. Its cost is V-COIN-REBUILD-1.

### Declared ledgers (D193, PROTOCOL §4.7)
- **Reading markers.** `MatrixCoinTransport.markers(in:known:)` reads the markers from the device's copy of room state
  (`Room.stateEvents`). For each ledger the index can't read, it checks the named event: its sender and wire type come from
  `GET /rooms/{room}/event/{id}`, and whether this device decrypts it comes from the SDK (`loadOrFetchEvent`; still
  `roomEncrypted` means not decrypted).
- **Listing.** `CoinService.declaredLedgers()` lists the consistent ones (`CoinDiscovery.declared`), and the wallet shows them
  as "Points you can't read yet", `incomplete`, with no balance or action.
- **Writing.** The issuer's device sets the marker in its coordinator pass (`declare`), once per ledger. A `forbidden` answer
  isn't retried until the next start.
- **No partial balances.** `CoinService.request` needs a `complete` ledger, and `append` refuses an `incomplete` one
  (`COIN_LEDGER_INCOMPLETE`). The wallet shows "Not known" instead of a balance computed from part of the history.

## 5. Projection (M27-3)
- `search-index.sqlite` schema 4 adds `coin_event` (room, event ID, ledger ID, type, sender, sender device, timestamp, state
  content/redacted/undecryptable, content JSON). Bumping the schema refills the whole index once (ADR-0032).
- Written only by `SearchIndexer` from both lanes and from `repair` (ledger read of §4), like `card_event`. A redaction or a
  recheck that finds the event gone turns the row into `redacted`; leaving the room deletes its rows.
- A decrypted row is never replaced by an undecryptable copy of the same event; a redacted copy replaces any other.
- `repair` writes the whole read: rows the read has are upserted; a row the server no longer relates to the genesis (its
  relation went with a redaction) becomes `redacted`, unless the read was truncated.
- `CoinIndexPort` returns, per ledger, the genesis and every row; `CoinService` reduces them with `CoinReducer` each time.
  No balance is ever stored.
- A ledger is repaired (§4 read, then rows replaced) when it is opened (`CoinService.open`) and, on the coordinator's device,
  when it reduces as `incomplete` (once per head).

## 6. Coordinator runtime (M27-4)
Runs only on the device a ledger pins as coordinator (`state.coordinator == (me, this device)`) and only while the app runs.
- After every index write (`MessageSearchEngine.indexWrites`), `CoinService.settle` reduces each ledger it coordinates, takes
  the **oldest pending intent** (PROTOCOL §7 order) and appends one settlement (`CoinSettler`, pure): `reject(expired)` if the
  intent expires within 60 s, else `transfer`/`burn` if the balance covers it, else `reject` with the reason. `seq = head.seq + 1`,
  `prev = head hash`, `epoch = state.epoch`. Only on a `complete` ledger: an incomplete, degraded or frozen one waits for a
  repair or the issuer.
- **One entry in flight per ledger.** Before queueing, it records `(ledger, seq, hash, type, content)` in `coin_outbox`; it
  decides nothing else for that ledger until the chain's head reaches that `seq` (then the row goes, whichever entry got there).
  The SDK's send queue delivers the event after a crash or restart.
- An entry not seen on the chain after 10 minutes is sent again **from the outbox**, byte for byte. If both copies reach the
  server they have the same hash, and the reducer treats two children with one hash as a duplicate (`duplicate`), not a fork.
- A transfer to a user who isn't a joined member when it is settled is rejected with `not_member` (D190); membership that
  can't be read never rejects.
- When its own entry reaches the chain and it is a `transfer`, the coordinator queues a notify `m.text` mentioning the
  recipient (`CoinNotice`, D190), once, as the outbox row goes. It has no relation, so ledger reads never see it.
- Mint, reward, update, authority transfer, takeover, resolve and checkpoint are person-written entries (`CoinService.append`)
  through the same outbox; a second one while the first is in flight is refused (`COIN_ENTRY_IN_FLIGHT`).
- The outbox is in the derived index file: deleted with it on a schema change. The loop then decides again from the chain;
  only an intent that expired in between could be settled differently, and only if the first copy is still queued.
- A bot coordinator (K6) runs the same loop in a bot account's Halo client; Halo ships no server-side coordinator.

### 6a. Transfer notice card (D190, amended)
A notification only, never a ledger record. HCP is unchanged: intents and settlements stay HCP events, and HCP never reads a notice.

- **Sent by the coordinator**, once, when the outbox row of its own `transfer` settlement goes because the entry is on the verified
  chain (§6). `CoinNotice.after(entry, in: state)` builds it from that applied entry (`CoinAppliedEntry.operation`), never from
  the outbox copy or an intent. Queued with `notify` after the row is removed: a failure is logged and dropped, the settlement
  stands and nothing is sent again; a lost notice is not made up later.
- **Shape** (smallest change to the D190 message): the same `m.room.message` / `m.text` with the English sentence as `body`, the
  recipient in `m.mentions.user_ids` and no relation, plus the IMP object (IMP root, PROTOCOL §3):
  ```json
  "one.mbm.halo.interactive": { "kind": "manage.coin", "v": 1,
    "data": { "ledger": "$genesis", "seq": 2, "hash": "<entry hash, 64 lower-case hex>", "from": "@bob:x.org",
              "to": "@carol:y.org", "amount": 30, "code": "STAR", "decimals": 0 } }
  ```
  Valid only with real Matrix IDs, `from ≠ to`, `seq ≥ 1`, `amount` 1…2^53−1, a 64-hex hash, the code and decimals rules of
  PROTOCOL §5; anything else, a newer `v` or a relation shows the sentence (IMP §9).
- **Read by every Halo** (`CoinTransferModule.verify`) against its own reduced ledger (`CoinService.ledgerState`, no server
  read), again after every index write (`TimelineCoinModel`): **Settled** only when the entry at `seq` has the same hash, was
  written by the notice's sender, and is a `transfer` with the same `from`, `to` and `amount` in the same currency;
  **Checking the ledger…** while the ledger isn't here or hasn't reached `seq`; **Can't be checked on this device** on an
  incomplete or declared-only ledger (D193); **Doesn't match the ledger** otherwise. Names and avatars come from the room's
  timeline (the sender's display name, "You"; an avatar only when the person has a picture, no monogram), amounts in the currency's decimals; the card's words are localized, the
  fallback sentence stays English (D129).
- **View in Wallet** (only on a settled card, and only where the wallet is: debug builds until the legal sign-off) pushes
  `ChatsRoute.coinLedger(ledger, seq:)`: that entry's explorer-style page (§7a), which links to the ledger with it marked.
- **Duplicates** (a retried send, a copy by another member) are more notices about the same entry: no transaction, balance or
  history changes; a copy sent by anyone but the entry's writer reads "Doesn't match the ledger".
- **Privacy:** the card repeats what the room's members can already read in the ledger (both IDs, amount, currency, position);
  it is encrypted like every Coin room event (Coin rooms are encrypted, PROTOCOL §1).
- **No rows for HCP events.** The open timeline admits the Coin types (§4) for the wallet, but config, intent, settlement,
  checkpoint and the discovery marker (`CoinEventType.isProtocolEvent`, any `one.mbm.halo.coin.*` type) get no row; before this
  they showed as "Unsupported event". The notice is the chat's only trace of a transfer.

## 7. Wallet (M27-6, D190)
`FeatureCoin` (`CoinWalletViewModel`, `CoinWalletView`): every ledger the projection has, the person's balance and every status
other than `complete` with what it means; a ledger opens with a repair (§5), balances, history and the actions the role allows
(send and give back for holders, add points for the coordinator); new points start in a joined encrypted chat. Amounts are typed
with the currency's decimals and kept as integers (`CoinAmountText`). Refusals use `HaloErrorCopy` (`.useCoin`). Reached from
the chat list's Points row in DEBUG builds only, with the draft copy of [LEGAL_COPY_DRAFT](LEGAL_COPY_DRAFT.md), until the founder signs it off.
Accessibility (M27-6): `testCoinWalletPassesAccessibilityAudit` and `…AtLargestText` audit the list, New points, a ledger and
Add points. At the accessibility text sizes rows put the value under the name (`CoinRowLayout`), fields wrap, the chat menu's
label wraps and the actions drop their icons; a dimmed action's hint is the ledger's status. Rows open with a destination link:
the app's stack holds its own typed routes, so a value link pushed nothing. Not checked by hand with VoiceOver.
End to end (`testCoinEndToEndCreateMintSendGiveBack`, dev homeserver): the app's account starts a ledger in an encrypted chat,
adds 100 to itself, sends 30 to the other member and gives 10 back; the wallet shows 60 / 30 / 90 in circulation and
history #1–#3, settled by the app's own loop. It found that a ledger's page didn't refresh: the list's task, which follows
the index's writes, ends while a pushed page covers it, so the page follows them itself.

### 7a. Sending from a chat, and an entry's page (D190 amended, D194)
- **More tab ▸ Give** (`MoreTab`, `COMPOSER_PANELS`): Card and Points tiles in the style of Chats' Media Gallery row (accent
  disc, title, a line on what it does), side by side so the panel stays clear of the tab pill. Points opens `CoinSendSheet`
  (FeatureCoin, made by the app as `TimelineCoinModel.sendPanel`, DEBUG only): this chat's ledger and the person's balance,
  the chat's members to pick from (no typed Matrix ID), and an amount. A chat without points offers "Start points here"
  (`CoinCreateSheet` with the chat chosen). New points list only encrypted chats without points (D194).
- **Chat list:** a Points row like Media Gallery (`preset-points`, ROOM_LIST FR-9) opens the wallet; Cards sits beside it.
- **Entry page** (`CoinEntryView`, explorer-style): kind, amount, "Verified on this device"; entry number and how many follow;
  time; from and to (names and Matrix IDs); the entry hash, previous hash, event and request IDs, the writer; the ledger's
  points, chat, coordinator and ID, each copyable; previous and next entry. History rows show kind, parties, amount and age
  and open it. A notice's "View in Wallet" (`ChatsRoute.coinLedger`) opens this page, which links to the whole ledger with
  the entry marked. Everything shown comes from this device's reduced chain, never from a notice.
- **Rules (D194, PROTOCOL §4.8):** `CoinService` lists and settles each room's ledger only (`CoinIndexedLedger.roomLedgers`),
  refuses a second genesis (`COIN_ROOM_HAS_LEDGER`) and points to a non-member (`COIN_NOT_MEMBER`), and waits when the
  membership can't be read. Tests: `CoinRoomRulesTests`; e2e: a new chat per run, send from More, the entry page, audits.

## 8. Federation (M27-5, V-COIN-FED-1)
`infra/test/docker-compose.fed.yml` runs `hs1:8448` and `hs2:8448`; each server name resolves to a TCP gate (`tcp_gate.py`) in front
of that server's TLS federation listener (a self-signed certificate nobody checks; test only), so a test can cut federation both
ways (`POST /down`) and restore it. `FederationContractTests.coinFederated` (run with `infra/test/run.sh federation`) passes.
