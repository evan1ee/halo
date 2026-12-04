# ADR-0032: Halo Coin — a Matrix-native points ledger with a coordinator-written hash chain

- **Status:** Accepted (founder answers K1–K9, 2026-12-04); Phase 1 (pure domain) built
- **Date:** 2026-12-04
- **Decision IDs:** D185, D186, D187 (Coin was "a future feature, nothing to scope now" in the multi-account brief's answers, D181, [ADR-0031](0031-multi-account.md))
- **Validation:** V-COIN-DEVICE-1, V-COIN-E2EE-1, V-COIN-FED-1, V-COIN-REBUILD-1, V-CRYPTO-LINUX-1

## Context
The founder's brief "Halo Coin Protocol (HCP) v1.0" asks for room-scoped currencies, a personal ledger across rooms,
admin-authorised settlement, double-spend protection, a hash chain and checkpoints, all on Matrix events with no Coin backend,
cross-homeserver from the start. A read-only audit ([coin/FEASIBILITY_AUDIT](../coin/FEASIBILITY_AUDIT.md)) found the brief
feasible only after changes: Matrix can't make settlement exclusive, the SDK can't read historical power levels, timestamps
can't order a ledger, the search lanes don't see custom event types, nonces and Merkle trees add no protection under one
coordinator, and state events aren't encrypted in Halo's SDK build.

## Problem
Give every member of an encrypted room the same, verifiable balances from the room's events alone, with a single writer whose
mistakes or rivals are detected rather than silently merged, without a server of Halo's own and without weakening E2EE.

## Considered alternatives
1. **HCP as written** (four event types, room-admin authority, nonces, Merkle checkpoints, Matrix order). Rejected in part: see
   the audit §F; authority and ordering can't be implemented as described.
2. **An IMP kind** (`one.mbm.halo.interactive`, ADR-0028). Recommended by the audit; the founder chose separate event types
   (K1): Coin has its own lifecycle, its own index and stronger rules than IMP's last-writer-wins, and keeping it apart keeps
   IMP's reducer and its readers untouched.
3. **Config as a state event.** Rejected (D186): not encrypted without MSC4362 support, unreadable through `stateEvents` on
   classic sync, last-writer-wins.
4. **A lock or settlement service.** Rejected by the brief (no Coin backend) and by AGENTS §4.1.

## Decision
- **Protocol:** [coin/PROTOCOL](../coin/PROTOCOL.md), HCP v1: four message-like event types
  `one.mbm.halo.coin.{config,intent,settlement,checkpoint}`, all `m.reference` to the genesis config except the genesis itself.
  Ledger ID = currency ID = genesis event ID (D185).
- **The nine founder answers (D185):** K1 separate event types; K2 projections in `search-index.sqlite` (schema 4, derived); K3
  swift-crypto for SHA-256 (D187); K4 integers 0 … 2^53 − 1; K5 encrypted rooms only; K6 the genesis names the coordinator: the
  issuer's device or a bot account's device; K7 authority pinned in the chain (user + device per epoch), fork ⇒ frozen; K8 no
  account nonces, no Merkle checkpoints in v1 (checked `{supply, balances}` checkpoints only); K9 community points only.
- **Config is an encrypted timeline event (D186)**, never state; Coin is therefore end-to-end encrypted except for the metadata
  listed in PROTOCOL §2.
- **Code:** `HaloDomain/Coin/` holds the models, `CanonicalJSON` (RFC 8785 subset, Halo's own), `CoinHash` (SHA-256 via
  `import Crypto`), `CoinReducer` and `CoinPersonalLedger`. `HaloDomain` may import `Crypto` and nothing else outside Halo
  (MODULE_BOUNDARIES, `check_boundaries.py`).

## Rationale
A chain written by one pinned device gives every client the same total order without trusting timestamps, and turns every
concurrency failure Matrix allows (two admins, two devices, a failover race) into a visible fork instead of a silent merge.
Authority read from the chain itself avoids the SDK's missing state-at-event and stays correct when room power levels change
later. Encrypted-room-only makes the device identity available and keeps amounts from homeservers.

## Trade-offs
- Exclusivity is not guaranteed, only detected; a fork stops the ledger until the issuer resolves it.
- A phone coordinator settles only while Halo runs; a bot coordinator is an always-on service the founder runs (a Matrix user,
  not a Coin backend).
- Coin events are invisible in other Matrix clients and don't notify the recipient in v1 (Q-COIN-NOTIFY).
- Redaction by a moderator degrades a ledger; late joiners without old keys see `incomplete`.
- A new third-party dependency (swift-crypto 5.2.0, Apache-2.0) in the pure domain layer; on Apple platforms it forwards to
  CryptoKit, on Linux it compiles BoringSSL.
- Separate event types need their own send path and listener lists (Phase 2), unlike an IMP kind.

## Consequences
- Phase 1 (this change): domain code and tests only. No transport, UI, migration, notification or backend.
- Phase 2: adapter send path over `sendRawQueued`, the Coin types in `includeCustom` lists (timeline and history lane), live
  listeners via `messageLikeEventTypeFromString`, device from `EventEncryptionInfo` (V-COIN-DEVICE-1).
- Phase 3: `search-index.sqlite` schema 4 (`coin_event`), per-ledger status, targeted rebuild through relations
  (V-COIN-REBUILD-1). Bumping the schema refills the whole message index once.
- ROADMAP M27; dependency inventory row; SOURCES F-LIC-9, F-SDK-STATE-1.

## Verified facts and assumptions
- [VERIFIED F-SDK-STATE-1] `Room::send_state_event_raw` encrypts only with `experimental-encrypted-state-events` and a room with
  encrypted state; Halo's build uses features `sentry` only.
- [VERIFIED V-SDKPATCH-2] `sendRawQueued` encrypts custom events in encrypted rooms.
- [VERIFIED audit §D6] No bindings API returns state at an event; Halo reads current power levels only.
- [VERIFIED F-LIC-9] swift-crypto 5.2.0 (`b0b1963`) and swift-asn1 are Apache-2.0; bundled BoringSSL files are Apache-2.0, XKCP is
  public-domain dedication; both compile only off Apple platforms.
- [ASSUMPTION V-COIN-DEVICE-1] The decrypted event's `senderDeviceId` is available for timeline and history items, not only for
  live listeners.
- [ASSUMPTION V-COIN-E2EE-1] Late joiners can't decrypt older Coin events without key backup or shared history.
- [ASSUMPTION V-COIN-FED-1] Cross-homeserver ledgers behave like single-server ones.
- [ASSUMPTION V-COIN-REBUILD-1] A ledger with thousands of entries rebuilds within budget through relations.
- [ASSUMPTION V-CRYPTO-LINUX-1] swift-crypto 5.2.0 builds in the Linux CI image (`swift:6.2-noble`).
