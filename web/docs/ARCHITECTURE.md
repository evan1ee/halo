# Halo Web Architecture

Halo Web extends the Halo ecosystem to desktop and mobile browsers using **React + TypeScript + Vite**, sharing Matrix infrastructure, event contracts, and domain invariants with Halo iOS.

## 1. Matrix SDK Selection

We evaluated two options for Web Matrix integration:

| Criterion | `matrix-js-sdk` + `@matrix-org/matrix-sdk-crypto-wasm` (Selected) | Custom `matrix-rust-sdk` WASM bindings |
|---|---|---|
| **E2EE Engine** | Audited Rust `matrix-sdk-crypto` compiled to WASM — identical crypto core to Halo iOS (`initRustCrypto({ useIndexedDB: true })`) | Same Rust core, but requires custom sync/timeline/media FFI |
| **Custom Halo Events** | Native `sendEvent` / `sendStateEvent` for all `one.mbm.halo.*` encrypted & state events with zero SDK patches | Requires maintaining custom WASM bindings per SDK upgrade |
| **Browser Support** | Works across Chrome, Safari, Firefox, Edge without requiring COOP/COEP SharedArrayBuffer | Often requires COOP/COEP isolation |
| **License Compliance** | **Apache-2.0** (100% compliant with `docs/security/LICENSE_COMPLIANCE.md`) | Apache-2.0 |
| **Maintainability** | Official Matrix.org TypeScript SDK | High ongoing maintenance burden |

**Decision:** Use `matrix-js-sdk` with Rust Crypto WASM (`@matrix-org/matrix-sdk-crypto-wasm`).

## 2. Layered Module Architecture (`web/src/`)

- **`domain/` (Pure TypeScript, zero React/SDK imports):**
  - `readState.ts`: Exact port of Halo iOS `ReadStatePolicy` (`E0`–`E6`) and `BadgeCalculator`. Preserves the invariant that `serverZero` advances `notifiedThroughTs` and **never** `readPosTs`.
  - `canonicalJson.ts`: RFC 8785 Canonical JSON subset + SHA-256 helpers shared by Coin, Badge, and Lucky Wheel.
  - `interactive/`: Full IMP v1 (`one.mbm.halo.interactive` / `one.mbm.halo.interactive.update`) codec, deterministic `(origin_server_ts, event_id)` + `op_id` reducer, and all 7 registered kinds (`play.dice`, `express.effect`, `organize.list`, `manage.ledger`, `play.wheel`, `give.card`, `manage.coin`) plus standard MSC3381 Polls.
  - `coin/`: Halo Coin Protocol (HCP v1) encrypted timeline hash-chain reducer with coordinator device pinning, intent consumption, checkpoint validation, and fork detection/freezing.
  - `badge/`: Halo Badge reducer with salted canonical hash verification against cleartext power-level-gated `one.mbm.halo.badge.anchor` state events and visibility policy.
  - `lifeshare/`: LifeShare (`one.mbm.halo.life.{sleep,activity,workout,recap}`) decoder.
- **`storage/` (`haloDb.ts`):**
  - Derived IndexedDB store (`halo-web-derived`) adhering strictly to the **Single Source of Truth** invariant: holds only rebuildable derived data (`searchIndex`, `cardIndex`), explicit local monotonic intents (`readIntents`), and UI/session metadata (`sessions`, `preferences`). Never duplicates Matrix sync state.
- **`matrix/` (`client.ts`):**
  - `HaloMatrixService` wrapping `matrix-js-sdk`, `.well-known` homeserver discovery, Rust Crypto WASM initialization, unthreaded read receipts (D17), authenticated `mxc://` media caching, and anchored Badge / Coin ledger writers.
  - `timeline.ts`: from a room's loaded events to timeline rows, in steps (`normaliseEvent`, `collectTimeline`, `reduceInteractive`, `toTimelineItem`). Only the first reads SDK events; the rest are plain functions with their own tests.
- **`stores/` (`authStore.ts`, `matrixStore.ts`):**
  - Zustand state containers with debounced sync/timeline updates and per-room derived state caching.
- **`features/` & `components/ui/`:**
  - Responsive split-pane desktop & single-column mobile layout, virtualized room list and timeline (`@tanstack/react-virtual`), and Radix UI + Halo token primitives.

## 3. Performance & Large Rooms (10,000+ Members)

- **Timeline & Room List Virtualization:** Both `RoomSidebar` and `TimelineView` use `@tanstack/react-virtual` with dynamic height measurement (`measureElement`), rendering only visible rows.
- **Debounced Sync Aggregation:** Incoming Matrix sync/timeline bursts are coalesced (80–120 ms) before re-evaluating `ReadStatePolicy` and timeline derived states.
- **Code Splitting:** Vite splits `react`, `matrix-js-sdk`, and `ui` into separate cacheable chunks (`vite.config.ts`).
- **Lazy Media Loading:** Images use native `loading="lazy"` and authenticated blob URL caching with automatic `URL.revokeObjectURL` cleanup on sign-out.
