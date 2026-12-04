# Feature: Room List

> Priority: P1 (indicators P0) · Milestone: M1 (list), M3 (indicators) · Modules: FeatureRoomList, `RoomListPort`, `ReadStateCoordinator` · Requirements: R-P1-LIST, R-P0-*

## 1. Purpose
Show every conversation, sorted by activity, with indicators you can trust.

## 2. User stories
- I see my rooms instantly from cache, newest activity first.
- A badge appears only when a room needs me; a bold title shows quiet unread.
- I can filter to Unread, People (DMs), Rooms, Favourites, Invites.
- I can swipe to mark read/unread, mute, favourite.
- I can tuck a chat away as Low priority (row menu) and mark everything read in one go (⋯ menu → Mark all read) [D149].

## 3. Functional requirements
- FR-1 Entries from `Client.rooms()` (joined and invited, spaces excluded), rebuilt for the rooms each classic `/sync` response names (D74; `RoomListService` is sliding sync and isn't used).
- FR-2 Filters are applied by the adapter over the summaries.
- FR-3 Row: avatar, name, latest-event preview (`LatestEventValue`), timestamp, indicator from `RoomReadState` (`.count`, `.mentions`, `.dot`, none), muted icon, `hasUnread` bold.
- FR-4 The indicator comes **only** from `ReadStateCoordinator` (never from `RoomInfo` directly).
- FR-5 Invites section at the top; accept/decline.
- FR-6 Swipe actions: mark read (`ReadMarkerPort.markRoomRead(room)` + clear the flag — see READ_RECEIPTS §1), mark unread (`setMarkedUnread(true)`), mute (mode), favourite (`Room.set_is_favourite` **[VERIFIED F-FFI-18]**).
- FR-7 Sync indicator in the header (`sync-indicator`), driven only by `SyncCoordinator.connectionStates()` (D135): nothing while initializing, connecting (launch, session restore, initial catch-up) or connected; "Reconnecting…" when trouble outlasts the 4 s grace while a retry runs; "Offline — waiting for network" when the device has had no network path for 4 s; "Can't reach the server — retrying" when two or more requests failed over 4 s with a network path. A successful sync removes it at once (animated, Reduce Motion respected). Verified by `ConnectionStateMachineTests`, `SyncCoordinatorTests` and `testLaunchShowsNoOfflineBanner`.
- FR-8 Pull to refresh runs a sync round trip (built; DESIGN_SYSTEM §11); a manual "Reconcile" also exists under Diagnostics.
- FR-9 **Preset Global Media Gallery entry** **[DECISION D83]**: the room list presents a preset virtual room entry for the global media gallery (D34, R-P2-GALLERY) instead of a dedicated tab. It is strictly a local UI entry—**not** a Matrix room (no server room ID, no Matrix sync state, excluded from `ReadStateCoordinator` / unread counts / app badge, and does not expose Matrix room actions such as mark read/unread, mute, room details, or leave). Tapping it opens the global media gallery view to display and organize media across rooms. **LifeShare** (ADR-0029), **Cards** (the Card Collection, ADR-0030) and **Points** (the Coin wallet, debug builds only until the legal sign-off, D190) are preset rows of the same kind beneath it (`preset-lifeshare`, `preset-cards`, `preset-points`, `RoomListView.Preset`); they replace the More menu entries; all of them show in All only, and while searching only when the title matches (D194).
- FR-10 **iPad (D91, D145):** the list is the sidebar of a split view and the open chat's row is drawn selected (accent fill, selected trait) on a regular-width iPad; the iPhone list is unchanged. Hardware-keyboard shortcuts are one command set of the app, tested in `HaloIPadUITests`: ⌘N new chat, ⌘, Settings, ⌘F search (in the open chat, else the list's field), ⌘I Room info of the open chat, ⌘1–⌘6 the filters All, Unread, People, Rooms, Favourites, Invites.

- FR-11 **Low priority and Mark all read [DECISION D149, M20-18]:** chats with the `m.lowpriority` tag (the tag Element uses; `RoomSummary.isLowPriority`, joined chats only) are listed in a collapsible "Low priority" section below the other chats (`low-priority-section`; collapsed on every launch; the header shows the count and a quiet dot while collapsed and unread). They keep their own indicator but add nothing to the app badge, the widgets or the extension's fallback (UNREAD_STATE §4: `BadgeCalculator.attentionCounts(lowPriority:)`). The main list pages without them; filters apply to both parts; while searching, results are one flat list. The row's context menu and VoiceOver actions offer "Low priority" / "Remove from low priority" (`RoomPort.setLowPriority`; a chat is never a favourite and low priority at once). ⋯ menu → "Mark all read" (`mark-all-read`, disabled while nothing shows unread or a run is going) calls `ReadStateCoordinator.markAllRead()`: every joined chat with a count, a dot, a bold title or a manual unread flag, low-priority ones included, is read through `ReadReceiptCoordinator.markRoomRead` (the swipe's path) four at a time; failures are counted and said once.

## 4. Non-functional requirements
NFR-1 (cold start ≤ 1 s for 300 rooms); diff application without full reloads (*not met: the list is sent as one reset on every change*, ROADMAP M19-3); stable row identity (room id); one stable `List` from launch to loaded: skeleton rows live inside it, a shown list is never replaced (D134).

## 5. User flows
Launch → list from cache → sync updates rows in place → tap → timeline. Swipe → action → the row updates when the state returns.

**Launch (D134).** On a restored launch the root keeps the launch background over the already-built chat shell until the list has its first content, at most 800 ms (`RoomListViewModel.holdsLaunchCover`, `launchCoverLimit`); the shell is built once, behind the cover. A fresh sign-in has no cover. The list is one `List`: skeleton rows (`RoomListPlaceholderRows`) are rows inside it, hidden for `LoadingState.roomListDelay` (500 ms) and then shown without animation. Before the first rows are published, the avatars of the first 10 rows are fetched in parallel through `MediaLoader` and decoded at row size (`AvatarCircle.imagePixelSize`, `ImagePipeline`), waiting at most 150 ms (`avatarPrefetchLimit`); a MainActor bytes cache (`cachedAvatar`, ≤ 300 entries) lets `AvatarView` draw the picture in its first frame. The session → list start runs on the coordinator actor. The startup pipeline as a whole: [../architecture/SYSTEM_DESIGN.md](../architecture/SYSTEM_DESIGN.md) §3. Measured on the iPhone 16: [../testing/TEST_STRATEGY.md](../testing/TEST_STRATEGY.md) §7.

## 6. State transitions
`Idle → Loading → Loaded → Updating`; filter changes reset paging. Launch cover (restored launch only): `cover on → cover off` with the first content (rows, or 0 rooms after a restore), or after 800 ms, when the skeleton shows in the list. `Loaded → Loading` never shows the skeleton again: a resubscription keeps the rows. `→ Idle` (sign-out, account switch) clears rows and the avatar cache, so no stale rows cross accounts. A fresh sign-in shows the skeleton, not the empty state, until the first sync response (`RoomReadSnapshot.present != nil`); a restored launch with 0 rooms shows the empty state at once (D134). Indicator transitions follow [../matrix/UNREAD_STATE.md](../matrix/UNREAD_STATE.md) §6.

## 7. Data models
`RoomSummary { id, name, avatar, isDirect, isEncrypted, latest: LatestEventPreview?, membership, isFavourite, mode }` +
`RoomReadState` joined by id in the view model.

## 8. API boundaries
`RoomListPort` (adapter), `ReadStateCoordinator` (application), `ReadMarkerPort` via use cases.

## 9. Error scenarios
Room list service error → banner + retry; action failures → toast with retry.

## 10. Edge cases
Room upgraded (tombstone) → show the successor (*not built*, ROADMAP M20-8); a DM with a left user; 0 rooms (empty state); very long names; a room in the list but `get_room` fails.

## 11. Acceptance criteria
- AC-RL-1 The badge on a row equals `RoomReadState.display` for that room in every test scenario.
- AC-RL-2 The order matches the SDK's sort (recency) after updates; no duplicate rows.
- AC-RL-3 Cold-start performance per NFR-1 (measured).
- AC-RL-4 With 1,000 rooms, a change in one room updates one row and moves at most that row.
- AC-RL-5 Launch with caches (D134): no skeleton is visible, the rows `List` is built once and never removed, there is no loading state after loaded, cached avatars are drawn in their first frame (no initials frame, no late avatar, no picture decoded after the cover lifts), and the launch cover lifts with the rows; after home and reactivate nothing is rebuilt and no cover or loading shows. Verified by `testSignedInLaunchKeepsOneChatList` on the iPhone 16 (2026-11-30). Not verified: offline or slow network, 300/1,000 rooms on a device, Release.
- AC-RL-6 Low priority and Mark all read (D149): a low-priority chat shows in the section, not the main list, and never in the badge (`BadgeCoordinatorTests.lowPriorityIsOutOfTheBadge`); Mark all read leaves no unread indicator and a badge of 0 for the read chats (`MarkAllReadTests`), also with hundreds of chats (at most four at once); the tag round trip works against the dev homeserver (`AdapterContractTests.lowPriority`).

## 12. Test requirements
Unit: view-model diff application, filter switching, swipe actions with fakes. Snapshot: row variants (all indicator states, dark/light, AX sizes). Integration: S-RL-1 (list matches server rooms). Launch (D134): `RoomListFirstPaintTests` (cover and its 800 ms bound, never loaded → skeleton, `.idle` clears rows and avatars, fresh sign-in shows the skeleton until the first sync response, avatar prefetch bound and cache); UI: `testSignedInLaunchKeepsOneChatList` reads the debug `launch-trace`.

## 13. Open questions
V-RL-1.
