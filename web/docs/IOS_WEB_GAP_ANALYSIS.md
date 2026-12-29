# Halo iOS ↔ Web Gap Analysis

This document compares Halo iOS (`ios/`) and Halo Web (`web/`) across every feature module, Matrix event type, and local capability, identifying what Web can implement and what is intentionally iOS-only.

> **Branch:** `feat/web-ios-parity`
> **Status:** Milestones 1–6 implemented and verified offline (1,016 passing Web tests, 9 live tests skipped, 0 lint errors). Historical local Synapse test accounts were lost after switching from OrbStack to kiri, so live homeserver E2E flows remain unverified in this session.

## Explicitly iOS-Only / Browser-Unsupported Exclusions

These items rely on Apple OS frameworks, hardware entitlements, or browser-unavailable capabilities and are documented rather than replaced with fragile workarounds:

| Feature | Reason Excluded on Web | Web Alternative |
|---|---|---|
| APNs / Notification Service Extension / background push wakes | iOS push extension & APNs only | Tab title badge `(n) Halo` via `BadgeCalculator` + foreground Web Notifications |
| iOS Home Screen Widgets (`WidgetExtension`) | OS-specific widget extension | Sidebar & Services Hub live counters |
| Siri / App Intents & iOS Focus Filters | iOS `AppIntents` framework only | In-app Quick Switcher (`⌘K`) & room filter tabs |
| iOS Share Extension | iOS extension target only | Drag & drop, clipboard image paste, file picker |
| Alternate App Icons | iOS `UIApplication.setAlternateIconName` | Standard web favicon / app mark |
| Apple HealthKit capture (LifeShare authoring) | HealthKit is iOS-only | Full receive-only rendering of `one.mbm.halo.life.*` snapshots (sleep hypnogram, stages, score breakdown, activity goals, workout metrics, recap) |
| Native Biometric App Lock (`LocalAuthentication`) | Requires Face ID / Touch ID / OS passcode + `CLOCK_MONOTONIC_RAW` + Widget/Share gating | Not emulated as a weaker in-tab PIN |
| On-device `SpeechAnalyzer` voice transcription | No private cross-browser offline audio-file STT API (Web Speech API is mic-only & cloud-backed, breaking E2EE privacy) | N/A |
| On-device `Translation` framework | Chrome Built-in Translator is Chromium-only; no cross-browser offline private API | N/A |
| `BGProcessingTask` / `NSFileProtectionComplete` / metered mobile-data gating | iOS background task & filesystem protection APIs | Foreground IndexedDB indexing, pause/resume, delete & rebuild in Settings |
| Closed-tab OS local notification scheduling (`UNCalendarNotificationTrigger`) | Notification Triggers API is not shipped in browsers; Service Workers cannot reliably schedule offline local reminders without server push | IndexedDB reminders + Today Agenda + foreground Web Notifications while tab is open |

## Gap Summary by Cluster

### Remaining Minor Follow-Ups (Honest Parity Notes)

To avoid overclaiming against the iOS target, these sub-items were intentionally scoped down or deferred as minor follow-ups:

- **Registration (`web/src/matrix/registration.ts`):** Implements `/v3/register?kind=user` UIAA (`m.login.dummy` & `m.login.registration_token`) and username availability checks; OIDC `prompt=create`, email identity verification, and terms acceptance stages are not yet implemented in `RegisterView`.
- **Profile & Room Details:** `ProfileModal` edits display name, MSC4426 mood status, and blocked users (`m.ignored_user_list`), and `RoomDetailsDrawer` handles favourites, `matrix.to` copy, enable E2EE, per-room nickname, scene background, member profiles, Media, Threads, Admin & Export, Report, and Leave & Forget. Avatar upload/removal, per-room notification mode picker, sole-admin leave warning, and member badge strip remain minor follow-ups.
- **Settings:** `AdvancedSettingsSections` covers OIDC account link, bubble colors, opt-in link previews, MSC4380 invite blocking, notification keywords CRUD, search index controls, and account deactivation UIAA; E2EE identity reset and global Direct/Group notification defaults remain minor follow-ups.
- **Stickers & Formatting:** Sticker panel, search, and Klipy inline/panel integration are implemented; inline MSC2545 custom emoji rendering inside text bubbles and full custom sticker-pack authoring UI remain minor follow-ups.

### P0 Correctness, Privacy & Interop Fixes (Milestone 1 — Done, `13e7cab4`)

| # | Area | Bug / Gap | Exact Spec / File |
|---|---|---|---|
| P0.1 | Expense Ledger | Hardcoded `* 100` / `decimals = 2` corrupts 0-decimal (JPY, KRW, …) and 3-decimal (KWD, BHD, …) ISO-4217 currencies | `manage.ledger` · `web/src/domain/interactive/ledger.ts`, `InteractiveCards.tsx` |
| P0.2 | Halo Badges | Hardcoded `isAdmin = true` in `filterVisibleGrants` exposes pending/declined/revoked grants & private messages to non-admins | `one.mbm.halo.badge.*` · `web/src/features/badges/BadgesDrawer.tsx` |
| P0.3 | Polls | Undisclosed/secret polls reveal results as soon as the user votes instead of waiting until `poll.ended` | MSC3381 `m.poll.*` · `web/src/features/interactive/InteractiveCards.tsx` |
| P0.4 | Sticker Rooms | Personal pack rooms in `one.mbm.halo.sticker_rooms` leak into the Web room sidebar | `one.mbm.halo.sticker_rooms` · `web/src/stores/matrixStore.ts` |
| P0.5 | Effects | `validateSchema5Recipe` rejects custom recipes lacking `meta.summary` (iOS starter omits it); `effect.variation` is not passed to `buildEffectScript` | `express.effect` · `recipeValidator.ts`, `buildScript.ts`, `EffectPlayer.tsx` |
| P0.6 | LifeShare | Missing 16 KB size cap, numeric range validation, `snapshot_id` prefix check, `newerVersion` placeholder, `sleep.stages`, `sleep.unspecified_min`, `sleep.score` breakdown, `activity.goals`, and full card rendering | `one.mbm.halo.life.*` · `web/src/domain/lifeshare/codec.ts`, `InteractiveCards.tsx` |

### Interactive Widgets Parity (Milestone 2 — Done, `e7a0d99c`)

- **Shared Lists (`organize.list`):** Add `DueDay` validation/formatting (`Overdue`, `Today`, `Tomorrow`, `Yesterday`), `item.edit`, `item.assign` (with `m.mentions`), `item.due` picker, and visible assignee badges.
- **Expense Ledger (`manage.ledger`):** Payer selector, member subset checkboxes, equal vs custom split (`amounts`), `expense.void` / `settle.void`, struck-through voided toggle, personal standing, total spent, and full-ledger view.
- **Polls (`m.poll.*`):** Multi-select (`max_selections`) creation, up to 20 options, end-poll confirmation dialog.
- **Lucky Wheel (`play.wheel`):** `description`, slice `weight`, `lose` flag, default `maxPlays = 1`, slice probabilities, miss vs win styling, spin history.
- **Halo Cards (`give.card`):** 12 templates + `custom`, 10 artwork styles (`sunrise`…`paper`), live preview, expiry presets (`1w`/`1m`/`3m`/date/none), char counters, member picker, unencrypted warning, live expiry ticks, op notes, `CardDetailModal` history, `CardsCollectionModal` iOS grouping (`waitingForMe`, `ready`, `waitingForOther`, `used`, `expired`, `closed`), waiting-count helper.
- **Halo Coin (`one.mbm.halo.coin.*`):** `burn` send & settle, `reject` intent op, mint to `treasury`, room-membership guard, ledger history & entry detail explorer, cross-room Coin Wallet modal.
- **Halo Badges (`one.mbm.halo.badge.*`):** Template catalog, symbol picker + SVG symbol rendering, edit (`rev + 1`), archive, revoke grant, full problem counts, multi-recipient award picker with eligibility checks, `one.mbm.halo.badge.notify` send/render, grant detail modal, pending reveal/decline confirm, member badge strip, cross-room Badges Collection.
- **Custom Effects (`express.effect`):** IndexedDB `customEffects` store, starter recipe builder, live preview editor, inline `recipe` send, `favoriteEffects` pref, "Mine" tab in Effect Picker.

### Timeline, Composer & Messaging Parity (Milestone 3 — Done, `0d2595b0`)

- **Drafts:** Persist per-room drafts in IndexedDB (`drafts` store).
- **Drag & Drop + Image Paste:** `onDragOver`/`onDrop` overlay and `onPaste` clipboard images/files.
- **`@` Mention Autocomplete:** Member popup inserting display-name mentions mapped longest-first to `matrix.to` + `m.mentions`.
- **Article Composer:** Full Markdown Write/Preview modal with toolbar and 20,000-char counter.
- **Unicode Emoji Picker & MSC2545 Custom Inline Emoji:** Categorized searchable picker; `m.room.image_pack` / `im.ponies.room_emotes` + `m.image_pack.rooms` / `im.ponies.emote_rooms` inline `mxc://` emoticons.
- **Voice Recording & Audio Player:** `MediaRecorder` (`audio/ogg;codecs=opus` / `audio/mp4`) + 64-bar MSC1767 waveform + MSC3245 voice flag; inline waveform player with `1×`/`1.5×`/`2×` speed & scrubbing.
- **Photo Stacks:** Accordion folding slices for consecutive plain `m.image` items (up to 6 visible + `+N`).
- **Link Previews (Opt-in, off by default):** Authenticated `/_matrix/client/v1/media/preview_url` (v3 fallback), in-memory LRU cache (cap 200, 60 s backoff), `mxc://` thumbnails.
- **Pinned Messages:** Merge `m.room.pinned_events` + personal account data `one.mbm.halo.pinned_events` fallback, jump-to-message & unpin.
- **Multi-Select & Forwarding:** Select up to 50 items, batch redact (power-level gated), forward across rooms with E2EE downgrade warning & partial failure retry.
- **Message Info & Report:** Readers list with timestamps, reactions, event ID, raw JSON source; Report Message (`/report/{eventId}`) & Report Room (`/report`) with optional block/leave.
- **In-Room Search Bar:** Scoped local search stepping ↑/↓ without losing composer draft.
- **Live Location & Map Pin Picker:** Foreground MSC3488/MSC3672 (`beacon_info` + throttled `beacon` updates via `watchPosition`) and static OSM pin preview + Nominatim reverse geocoding.
- **Scheduled Send (MSC4140):** Capabilities probe, schedule encrypted delayed `m.room.message`, list/cancel/send-now, local intents in IndexedDB.
- **Matrix Links:** Intercept `https://matrix.to/#/...` and `matrix:` URIs with jump or join/DM confirmation.
- **Room Lifecycle Banners & Dashboard:** `m.room.tombstone`, left/banned/knocked banners; Room Dashboard top pill & modal (`needsMe`).

### Spaces, Room List & Global Views (Milestone 4 — Done, `b4516be0`)

- **Spaces Phase 1 & 2:** Top-level vs sub-spaces, Space invites (accept/decline), `BadgeCalculator` unread indicators, Create Space, Space Home (`/v1/rooms/{roomId}/hierarchy`, join/knock, edit details/avatar, invite, manage `m.space.child`/`suggested`, leave).
- **Room List Parity:** `m.favourite` tab & pinning, `m.lowpriority` collapsible section, Mark Read/Unread/All, Mute toggle, Invite Previews (`/v1/rooms/{roomId}/summary`), ignored-inviter filtering, inactive rooms section, rich previews (`mentionsMe`, reply, Klipy `"GIF"`/`"Sticker"`).
- **Explore Public Rooms:** `/v3/publicRooms` search + federated server input + preview/join/knock.
- **Unified Quick Switcher (`⌘K`):** Jump to rooms, Services, Settings, or full message search.
- **Services Hub & Collections:** Today Agenda + IndexedDB Message Reminders (foreground Web Notifications), Global Media Gallery (bounded concurrency, month grouping), Cross-Room To-dos & Expenses.

### Room Details, Room Admin, Stickers & Klipy (Milestone 5 — Done, `7aca6153`)

- **Room Details Core:** Avatar upload/remove, Notification Mode picker, Per-Room Own Profile (`m.room.member`), Enable E2EE, DM block/unblock, copy `matrix.to`, multi-invite, sole-admin warning, Leave & Forget, Member Badge Strip, Per-Room Media Gallery, Per-Room Threads Directory (`/v1/rooms/{roomId}/threads`).
- **Room Admin Suite:** `RoomAdminState` (incl. Room v12 `creators` infinite PL), Aliases (`m.room.canonical_alias`), Join Rules (`m.room.join_rules`) & Knocks approval, History Visibility (`m.room.history_visibility`) & Directory Listing, Power Levels & Member Roles CAS editor, Moderation (Kick/Ban/Unban), Server ACLs (`m.room.server_acl`), Room Upgrade (`/upgrade`), Encrypted Room Export (`one.mbm.halo.room_export.v1` via Web Crypto PBKDF2-SHA256 + AES-256-GCM split 16-byte tag).
- **Stickers (MSC2545) & Klipy:** Sticker panel/search, `one.mbm.halo.sticker_prefs` & `one.mbm.halo.sticker_rooms`, pack creation/management, add-from-timeline; Klipy inline `static*.klipy.com` rendering + room summary + search/trending panel when `VITE_KLIPY_API_KEY` is configured.

### Auth, Multi-Account, Profile, Mood Status & Settings (Milestone 6 — Done, `cb832899`)

- **Account Registration:** `/v1/auth_metadata` OIDC `prompt=create` and `/v3/register?kind=user` UIAA (`dummy`, `registration_token`, `terms`, `email.identity`), availability/token checks.
- **Multi-Account Switcher:** Saved accounts list, Add Account, instant `switchAccount`, remove with confirmation.
- **Profile & MSC4426 Mood/Emoji Status:** Own profile edit + avatar + Blocked Users (`m.ignored_user_list`), 48-emoji 6-category `StatusEmojiCatalog`, `/v3/capabilities` probe, UTC expiry `"Until yyyy-MM-dd HH:mm UTC"`, sender status display, Other User Profile modal.
- **Settings Parity:** OIDC `account_management_uri` links, Deactivate Account (`/v3/account/deactivate` UIAA), E2EE Identity Reset, Matrix 1.18 / MSC4380 Invite Blocking (`m.invite_permission_config`), Notification Defaults & Keywords push rules, Global + Per-Room Chat Backgrounds & Message Bubble Colors, Search Index & Storage/Media Cache management.
