# Security, Privacy, Licensing & Testing

## 1. Security & Privacy Guarantees

- **End-to-End Encryption:** Powered by `@matrix-org/matrix-sdk-crypto-wasm` (Rust `matrix-sdk-crypto`). Room keys remain in browser-isolated IndexedDB crypto storage and are never sent to any third-party service.
- **Encrypted Attachments:** In encrypted rooms, files are encrypted on this device before upload; the homeserver gets neither their content, name nor type. Nothing is uploaded when encryption isn't ready. Received files are verified and decrypted on this device; one that fails shows nothing of its content. Only known image, audio and video types are shown, everything else is a download. See [the design](../../docs/security/WEB_ENCRYPTED_ATTACHMENTS.md).
- **Formatted Messages:** A sender's HTML never becomes markup of the page. It is read in an inert document into plain data, from an allow-list of tags and the link schemes `http`, `https`, `mailto` and `matrix`; the app then makes its own elements. Remote images are never loaded. HTML with too many tags isn't even parsed, because parsing nested tags can freeze a browser: the plain text shows instead.
- **Locations:** A shared place shows no map, so no map service learns of it until someone clicks the card. The link holds only the coordinates.
- **Recovery Key:** Unlocks the account's secret storage in memory for one attempt, then verifies this browser and restores the message backup. It never creates or replaces account keys. See [the design](../../docs/security/WEB_RECOVERY_KEY.md).
- **Identity Setup:** An account with no identity, recovery key or backup can create them here, which verifies this browser. The recovery key is shown once, before anything changes on the account, and an existing identity is never replaced. See [the design](../../docs/security/WEB_IDENTITY_SETUP.md).
- **No Extra Backend:** Halo Web talks directly to the user's Matrix homeserver.
- **Halo Coin Authority:** Only encrypted timeline events in encrypted rooms are accepted (`isEncrypted === true`). Coordinator ops are pinned to `(coordinator.user, coordinator.device)`; unresolved forks freeze the ledger.
- **Halo Badge Authority:** Admin definitions, awards, and revocations are verified against cleartext power-level-gated `one.mbm.halo.badge.anchor` state events using salted RFC 8785 Canonical JSON SHA-256 hashes.
- **Account Isolation & Clean Sign-Out:** Signing out calls `client.logout(true)`, `client.clearStores()`, deletes the session record, and clears only that user's derived IndexedDB rows (`readIntents`, `searchIndex`, `cardIndex`).
- **Clean-Room & License Compliance:** All runtime dependencies are permissive (`MIT`, `Apache-2.0`, `ISC`, `BSD`). Zero AGPL/GPL/LGPL code or assets are used.

## 2. Testing Strategy

### Unit & Component Tests (Vitest + Testing Library + `fake-indexeddb`)
```bash
cd web
npm test
```
Covers:
- `src/domain/__tests__/readState.test.ts` — `ReadStatePolicy` (`E0`–`E6`), `serverZero` `readPosTs` invariant, `INTENT_STALE`, encrypted `SERVER_BLIND` / `ENC_SERVER_OVERCOUNT` / `ENC_SERVER_ONLY`, `BadgeCalculator` low-priority exclusion.
- `src/domain/__tests__/interactive.test.ts` — `play.dice`, `express.effect`, `organize.list` (tombstones & permissions), `manage.ledger` (remainder splits & `settleUp`), `play.wheel` (deterministic SHA-256 draw + Coin Flip preset), `give.card` (anti-spoofing & expiry), MSC3381 Polls.
- `src/domain/__tests__/coin.test.ts` — Halo Coin encrypted chain walk, device pinning, mint + transfer intent settlement, fork freezing.
- `src/domain/__tests__/badge.test.ts` — Halo Badge salted anchor verification, accept flow, non-admin visibility stripping.
- `src/domain/__tests__/richText.test.ts` — Formatted messages: the allowed subset, HTML injection, unsafe links, deep or oversized HTML.
- `src/matrix/__tests__/timeline.test.ts` — Timeline rows: edits, reactions, stickers, locations, thread replies and their count.
- `src/storage/__tests__/haloDb.test.ts` — Monotonic read intents, account isolation on clear, client-side message search.
- `src/features/auth/__tests__/LoginView.test.tsx` — Homeserver presets and form validation.

### End-to-End Tests (Playwright)
```bash
cd web
npm run build
npm run test:e2e
```
Runs against the built production preview server across Desktop Chrome and Mobile Chrome (`Pixel 7`).

With local Synapse running, `HALO_LIVE_SYNAPSE=1` also runs the live tests, in both `npm run test:e2e` and `npm test`. The recovery, identity and points tests create and deactivate their own accounts. The others sign in as `halowebtest` and `halowebtest2`: `infra/dev/create-fixtures.py` makes them, and `--check` tells whether the server still accepts them (they are gone after a change of container engine or `down -v`).

### Live Interoperability Testing with Local Synapse + Halo iOS
1. Start the repo's local Synapse stack:
   ```bash
   docker compose -f infra/dev/docker-compose.yml up -d
   infra/dev/create-user.sh alice
   ```
2. Start Halo Web:
   ```bash
   cd web && npm run dev
   ```
3. On the sign-in screen, click **Local Synapse (:8008)** and log in as `@alice:halo.localhost` to test real-time E2EE messaging, IMP widgets, Halo Coin, and Halo Badges directly against Halo iOS.
