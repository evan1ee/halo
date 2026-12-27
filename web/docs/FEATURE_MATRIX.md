# Halo iOS ↔ Web Feature & Protocol Compatibility Matrix

| Feature | Wire Protocol / Event Type | Halo iOS | Halo Web | Notes |
|---|---|---|---|---|
| **Matrix Auth & Sessions** | `m.login.password`, `.well-known`, OAuth 2.0 / OIDC | Full | Full | Password + OIDC Authorization Code (PKCE) with token refresh + in-app password change (`logout_devices: false`) + multi-session IndexedDB metadata |
| **E2EE & Crypto** | Olm/Megolm (Rust `matrix-sdk-crypto`) | Full | Full | Identical Rust crypto core via `@matrix-org/matrix-sdk-crypto-wasm` |
| **Device Verification & Backup** | SAS / Cross-Signing / Recovery Key | Full | Full | Interactive SAS emoji/decimal verification (incoming + outgoing), device list/trust/rename/sign-out, recovery key setup & restore |
| **Read State & Badge Policy** | `ReadStatePolicy` (`E0`–`E6`), `BadgeCalculator`, `m.read` (unthreaded) | Full | Full | Exact deterministic port; `serverZero` never advances `readPosTs` |
| **Core Messaging** | `m.room.message`, replies, `m.replace` edits, `m.reaction`, redactions, typing | Full | Full | Markdown, `/me` emotes, spoilers, mentions; never reacts to `organize.list` messages (AGENTS.md §3) |
| **Formatted Text** | `formatted_body` (`org.matrix.custom.html`) | Shows a safe subset; sends Markdown, mentions, spoilers, `/me`, and custom inline emoji | Shows the same subset; sends Markdown, mentions, spoilers, and `/me` | Styles, links, lists, quotes, code, tables, spoilers; remote images are never loaded. iOS also supports MSC2545 `im.ponies.room_emotes` inline emoji (`mxc://` only). Web edits preserve formatting via Markdown reconstruction |
| **Threads** | `m.thread` | Shows a thread and replies in it | Full | Dedicated thread panel, `m.thread` replies with `is_falling_back` fallback, and explicit in-thread replies |
| **Media Sharing** | `m.image`, `m.video`, `m.audio`, `m.file` | Full | Full | Authenticated `mxc://` fetch, encrypted attachments + image lightbox, visible media captions, and optional caption when sending |
| **Stickers** | `m.sticker` | Full | Render | Plain and encrypted pictures; no sticker packs or sending on Web |
| **Locations** | `m.location` (static), MSC3488 `m.beacon_info` / `m.beacon` (live) | Full (static + foreground live sharing) | Full (static) | Card opens OpenStreetMap; both send static coordinates. iOS also shares timed foreground-only live beacons with stop/expiry handling |
| **Spaces** | `m.space`, `m.space.child` | Full (Phase 1 & 2) | Filter & exclude | iOS supports Space switcher, invites, hierarchy browse/join/knock, `BadgeCalculator` unread indicators, create Space, edit details/avatar, invite members, and manage `m.space.child`/`suggested`; Web filters joined Spaces and excludes them from chat lists and badges |
| **Client-Side Search** | Derived local index (`searchIndex` in IndexedDB) | Full (FTS5) | Full | Indexes decrypted messages locally; `⌘K` / `Ctrl+K` modal |
| **Polls** | MSC3381 (`m.poll.start` / `response` / `end`) | Full | Full | Disclosed & undisclosed polls, multi-select, end poll |
| **Shared Todo / Checklist** | IMP v1 `organize.list` | Full | Full | Tombstones, creator/item permissions, close/reopen |
| **Shared Expenses** | IMP v1 `manage.ledger` | Full | Full | Pure integer minor units, deterministic remainder split, greedy `settleUp` |
| **Lucky Wheel** | IMP v1 `play.wheel` | Full | Full | Exact SHA-256 `halo.wheel.v1` draw, weighted slices, `max_plays` |
| **Coin Flip** | IMP v1 `play.wheel` (2-slice Heads/Tails preset) | Renders natively as Wheel | Full | Uses standard `play.wheel` — zero undocumented protocol extensions |
| **Dice** | IMP v1 `play.dice` | Full | Full | 1–5 dice, 4–100 sides |
| **Express Effects** | IMP v1 `express.effect` | Full (63 effects) | Full (63 effects) | Exact 63-effect catalog + FNV-1a 64-bit seed derivation |
| **Halo Cards** | IMP v1 `give.card` | Full | Full | Pre-dedup anti-spoofing filter, full lifecycle + cross-room collection |
| **Halo Coin** | HCP v1 `one.mbm.halo.coin.*` + `manage.coin` | Full | Full | Encrypted chain, coordinator device pinning, fork freezing, mint/transfer/settle |
| **Halo Badges (Honors)** | `one.mbm.halo.badge.*` + `one.mbm.halo.badge.anchor` | Full | Full | Parametric SVG medals (4 shapes × 9 materials), salted anchor verification |
| **LifeShare** | `one.mbm.halo.life.{sleep,activity,workout,recap}` | Full (HealthKit capture + render) | Render | Displays snapshots sent from Halo iOS (HealthKit is iOS-only) |
| **Room Management** | Create room, join by alias/ID, invites, room details/members/leave | Full | Supported | Create DM/group, join `#alias:server` / `!id:server`, edit name/topic, invite, member roles, leave |
| **Push Notifications / Widgets** | APNs / NSE / iOS Widgets | iOS-only | N/A | Web updates tab badge title `(n) Halo` via `BadgeCalculator` |
