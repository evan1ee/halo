# ADR-0031: Several Matrix accounts, each with its own client, stores, sync and pusher

- **Status:** Accepted (founder brief and decisions, 2026-12-04) · **Date:** 2026-12-04
- **Decision IDs:** D181
- **Validation:** V-MA-1 (memory and energy of warm idle clients on an iPhone, 📱); two-account pusher contract test (M26-1)

## Context
The founder asked for several Matrix accounts in one install, switched without signing in again. The investigation
([architecture/MULTI_ACCOUNT.md](../architecture/MULTI_ACCOUNT.md) §1) found that each login already has its own SDK store,
passphrase, device and crypto store, and that `halo.sqlite` rows are keyed by account; but the app holds one session graph
(`AppRoot`), one Keychain session item, a sign-out eraser that removes every account's files, and a pusher registered with
`append: false`.

## Problem
Holding several accounts without any data, key or push crossing between them, and without ever signing one out because of
another, while one-account installs upgrade without signing in again.

## Considered alternatives
1. **One process-wide client, swapped on switch** (today's sign-out + restore): no second sync, but every switch is a
   cold restore and other accounts get no pushes. Rejected: fails the brief's "switch without logging in" in spirit and
   push for inactive accounts.
2. **All accounts fully live** (sync loop each): simplest switch, cost grows with each account. Rejected by Q-MA-2.
3. **One `AccountScope` per account, only the active one looping; up to 3 warm clients** (chosen).

## Decision
Option 3, as specified in [architecture/MULTI_ACCOUNT.md](../architecture/MULTI_ACCOUNT.md) §2–§3 (behaviour: [features/MULTI_ACCOUNT.md](../features/MULTI_ACCOUNT.md)). In short: an `AccountManager`
(HaloApplication) owns one `AccountSession` per account built by an `AccountScope` factory in the app target; one
`MatrixSessionPort` per account; one Keychain session item per account (`session.v2.<hash>`); a new `halo.sqlite` per added
account, the existing file kept for the migrated account; one pusher per account with `append: true` and the account hash
in the default payload; sign-out erases one account's files only. Founder decisions Q-MA-1…4 (§9 of the spec).

## Rationale
It reuses the SDK's per-store isolation and the classic sync path (D73) unchanged, moves no existing file, and turns the
two places that would silently harm another account (eraser, pusher) into per-account operations first (M26-1).

## Trade-offs
More memory per warm account (V-MA-1); inactive accounts are up to 5 minutes behind without a push; the NSE restores the
addressed account's client per push.

## Consequences
`AppRoot` splits into a process-wide root and per-account scopes; the NSE, share extension, widgets, notification actions
and background refresh select an account; `AttentionCache` keys by account and the badge sums accounts.

## Verified facts and assumptions
- [VERIFIED, Matrix client-server spec `POST /pushers/set`] `append: false` removes other users' pushers with the same app
  ID and pushkey; `append: true` keeps them.
- [VERIFIED, `infra/sygnal/halo_pushkin.py` `build_apns_envelope`] the pusher's `default_payload` top-level keys reach the
  APNs body unchanged except `aps.badge` and count fields.
- [VERIFIED, V-MA-1, D183] three warm idle clients fit: iPhone 16, Release, 85–110 MB idle with three accounts, CPU 0.05% → 0.07%
  over an hour against one account.
