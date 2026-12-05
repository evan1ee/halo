# Feature: Composer and keyboard panels

> Priority: P1 (post-1.0 polish, M16) · Milestone: M16 · Owner modules: `HaloDesignSystem/InputPanel`, `FeatureTimeline` (composer, emoji and attachment panels), `FeatureStickers` (sticker tab, KLIPY grids), `HaloDomain/Klipy`, `HaloDomain/Emoji/EmojiKeyboard`, `HaloApplication/Klipy`, `HaloPlatform/Klipy*` · Decisions: D97, D98, D173, D174, D175 · Related: [STICKERS](STICKERS.md), [MESSAGING](MESSAGING.md), [MEDIA_ATTACHMENTS](MEDIA_ATTACHMENTS.md)

## 1. Purpose
One messaging input in the spirit of Telegram's, built natively in SwiftUI and in Halo's own look (Liquid Glass controls,
Halo tokens): the system keyboard and Halo's own panels (emoji, stickers, GIFs, attachments) take turns in the same
place under the composer, with no jumps while they swap.

## 2. User stories and user flows
- I tap the field and type with the iOS keyboard (dictation, predictive text, other languages: all native).
- I tap the sticker/smiley button inside the field and the keyboard turns into the emoji/sticker/GIF panel at the same height; tapping it again (now a keyboard icon) brings the keyboard back.
- In the panel I switch Emoji · Express · GIF · Sticker with a floating pill, each an icon alone, named for VoiceOver, in a compact pill that stays centred (D167, D168, D172); it opens on Emoji the first time, then on the last tab used.
- I search GIFs and KLIPY stickers, keep favourites, and find what I sent recently.
- I long-press a GIF or sticker to preview it, send it or favourite it.
- I tap the paperclip and pick photos from the Gallery grid (the camera first) or a file; an image on the clipboard pastes into the message field.
- Dragging or tapping the conversation puts the keyboard or panel away.

### 2a. Composer layout (founder, 2026-11-23, D99)
Telegram's arrangement in Halo's look: a round **paperclip** (attachment panel) · the **field** with a **face** icon inside
(opens the expression panel; a keyboard icon while it is open) · one round button on the right: the **mic** when the field
is empty and nothing is open, **↑** while a panel is open (pulls it up to a tall, sheet-like height that leaves room for the
navigation bar and composer) and **↓** to bring it back. Once there is text, the right button becomes a blue **send** button
(founder 2026-11-23: with send inside the field, a long message left an empty column down the field's right side; only the
face icon stays inside). A pasted image (edit menu, or the keyboard's paste suggestion) joins the pending photos (D106). The panel's content is laid out at the taller height while its area animates, so resizing
slides without a flash. **Voice messages:** tap the mic to record (the system asks for the microphone the first time), the
field shows a red dot, the time and Cancel; the right button sends. The recording is AAC `.m4a`, at most 5 minutes, sent
through the file path as `m.audio` (encrypted in encrypted rooms) and deleted from the device afterwards.
**In-chat search** (founder, 2026-11-29) uses the same place: while it is open the field becomes the search field
("Search"), the paperclip and the face icon go, and beside the field sit **↑ / ↓** (older / newer match, one capsule) and a round **×** in the right button's place that closes
search. No match count is shown (founder, 2026-11-29); "No matches", "Open thread", errors and the indexing state sit above
the field where the accessory rows go (`RoomSearchInput`, MESSAGE_SEARCH
FR-8). The search field reports its focus to `ComposerInputController` like the message field, so the keyboard area behaves the
same (D97, D102); opening search over a panel lets the keyboard replace the panel. The draft, a reply or an edit stay in
`TimelineViewModel` and come back when search closes; a voice recording in progress is cancelled when search opens.

**Bottom edge (D175).** A panel reaches under the home indicator like the system keyboard: its grids scroll on to the
screen edge behind the floating tab pill, and scroll views keep the inset as content space so the last row clears the pill.
Only scrolling tabs do this; File, Share (Location) and Article keep the safe area, so their buttons stay above the pill.

## 3. Functional requirements: input state (D97)
`ComposerInputState` (pure, `HaloDesignSystem/InputPanel`) is the single source of truth for what is under the composer:
`idle`, `keyboard` or `panel(expression | attachments)`, plus `panelSearching` (a field inside the panel raised the
keyboard), `lingeringPanel` (the panel being replaced while the keyboard rises) and `panelExpanded` (↑ / ↓, reset when the panel closes or the keyboard returns). `ComposerInputController` drives it
from the field's focus, the composer's toggles and UIKit keyboard notifications.

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> keyboard: field focused
  idle --> panel: toggle(panel)
  keyboard --> panel: toggle(panel)
  panel --> keyboard: toggle(same panel) / field focused
  panel --> panel: toggle(other panel)
  keyboard --> idle: field loses focus
  panel --> idle: tap/drag on conversation
  keyboard --> idle: tap/drag on conversation
```

- **No jump (D102).** Halo owns the whole space under the composer: the timeline ignores the keyboard safe area, and the area's height (`ComposerPanelMetrics.areaHeight`) is the keyboard's height while the keyboard is up and the larger of the panel and keyboard heights while a panel is shown or the two hand over (keyboard + search strip while searching inside a panel). The panel's height is the docked keyboard's last height above the bottom safe area (250–420 pt; a hardware keyboard's shortcut bar never shrinks it), remembered for the whole app and across launches per window width (`KeyboardHeightMemory`); before the keyboard was ever seen at a width it is estimated from the window height (fitted to iPhone 16 and iPhone Air: within a point). So in a keyboard ⇄ panel swap the area does not change and the composer cannot move. The keyboard's own movement is followed with its measured curve (a critically damped spring, ω ≈ 22/s, `ComposerInputController.keyboardAnimation`). Measured per drawn frame on an iPhone 16 (`ComposerMotionTrace`, AC-CP1): letting the system move the composer while the panel compensated made the field dip 69–106 pt in every swap, with the old overdamped curve and with the measured one alike (founder: "keyboard panel, shake"); owning the space: 0.0 pt on every frame, and opening the keyboard from nothing follows the keyboard within a frame (founder: "not smooth"). The replaced panel stays drawn under the rising keyboard until it is covered. A finger dragging the conversation closes the keyboard or panel at once (a drag gesture: the list never dismisses the keyboard itself, and the scroll phase also changes for programmatic moves); interactive keyboard dismissal isn't used because iOS sends no keyboard frames while a finger drags it, so the composer could not follow. Switching the keyboard safe-area setting at run time rebuilds the message field, which loses focus, so it is applied always.
- **The conversation moves with the composer (D133).** The space under the composer is the timeline's bottom inset, so whenever the viewport's bottom edge moves (the keyboard or a panel opening or closing, the message field growing a line) the content at that edge stays at that edge, in the same layout pass: at the newest message the newest row stays just above the composer, scrolled up into history the same messages stay above it, and closing puts them back. One rule (`ViewportEdgeFollow`) for every position, applied through the list's scroll view (`TimelineScrollViewHandle`), because SwiftUI moves the edge two ways (opening: the inset grows frame by frame; closing: the list's frame shrinks and grows back, with no SwiftUI geometry callback per frame). SwiftUI's own bottom anchor followed only at the newest message and coarsely; scrolled up nothing followed. Measured per drawn frame on an iPhone 16 (`testTimelineMovesWithKeyboard`, 2026-11-30): before, at the newest message a 6.7 pt flicker near the end of the keyboard's motion and a 5.7 pt creep after it, scrolled up 294 pt of messages covered by the keyboard; after, 0.2–0.4 pt in all four cases (opening and closing, at the newest message and scrolled up). A rotation (width change) isn't followed: the rows re-flow.
- **Focus bounce.** Opening a panel resigns the field's first responder; the field sometimes takes focus back by itself a moment later (a race with SwiftUI focus and the button tap, seen once in the prepush UI run). A focus gain within 500 ms of a panel opening is resigned again instead of swapping the panel for the keyboard; a later tap on the field swaps as usual.
- **Keyboard hides, field keeps focus.** Only the field losing focus ends keyboard mode; the on-screen keyboard hiding doesn't. A hardware keyboard's first key (and XCUITest typing on a device, which sends key events) hides the on-screen keyboard while the field keeps typing; ending the mode then took the field's focus away after one character (iPhone 16, 2026-11-30, `ComposerInputStateTests.keyboardHidesFieldKeepsFocus`).
- **Search inside a panel** raises the keyboard; the panel shrinks to its search height (190 pt) above it and its tab pill hides.
- **Composer independence.** The composer reads the mode only for its two toggle icons (paperclip ↔ keyboard, sticker/smiley ↔ keyboard) and sends events; panels insert or send through the timeline's view model and never reference the composer.

## 4. Emoji panel
The full emoji set from `EmojiKeyboard` (HaloDomain): sections by Unicode block (Smileys & People, Animals & Nature,
Food & Drink, Activity, Travel & Places, Objects, Symbols, Flags), only scalars with default emoji presentation, each
listed once; flags from ISO 3166 codes. Recently used first; the category icons sit inside the search bar after a short
"Search" and scroll sideways, as in the system emoji keyboard (D166), each a filter showing that category alone, as Express's shelves do (tapped again: everything, D178); search matches curated
shortcodes, then word prefixes of Unicode names. Tapping inserts and keeps the panel open; a delete key removes one
whole emoji (flags and ZWJ families included). VoiceOver reads names.

## 5. Sticker tab
"My stickers" is the existing sticker panel (STICKERS §4) embedded in place of a sheet: sending keeps the panel open, and
the one-time "sticker images aren't encrypted" notice for encrypted rooms (STICKERS §3) is unchanged. With a KLIPY key a
segmented control adds the **KLIPY** source (a separate grid, D98); the choice is remembered.

## 6. GIFs and KLIPY stickers (D98)
KLIPY ([VERIFIED F-KLIPY-1]) provides GIF and sticker search. Its integration rules decide the design:

| Rule (KLIPY) | Halo |
|---|---|
| Load media directly from the returned URLs; never store, mirror, re-host or alter them | Previews and messages load from KLIPY's CDN through an ephemeral `URLSession`; media is held only in a 48 MB memory cache; nothing is written to disk |
| Requests come from the end-user client | `KlipyClient` (HaloPlatform) calls `api.klipy.com` from the device; no proxy |
| Keep search/trending order and composition; no blending with other sources | Trending/search pages are shown in KLIPY's order in their own grid; Halo packs and KLIPY are separate sources |
| "Search KLIPY" placeholder (required); "Powered by KLIPY" (optional) | Both |
| Share trigger | After a successful send, `POST …/share/{slug}` with the search text (best effort) |

**Sending.** A GIF or KLIPY sticker is sent as an ordinary text message whose body is the item's KLIPY media URL,
unchanged (a medium GIF for GIFs, a medium WebP for stickers). It goes through the SDK like any message, so it is
**end-to-end encrypted in encrypted rooms**; the media itself is public KLIPY content, never the user's. Re-uploading the
file as an encrypted `m.image` would re-host KLIPY media, which its rules forbid without written approval (Q-KLIPY-REHOST).

**Rendering.** A message whose whole text is one https KLIPY media link (`KlipyLink`) plays inline without a bubble,
at most 220 pt wide, only when KLIPY is configured and the room's media previews are on; otherwise it stays a link. Other
clients show the link.
In the chat list and notifications such a message reads "GIF" (a `.gif` rendition) or "Sticker" instead of its link
(D174); the body carries no title, so the item's name isn't shown.

**Filters (D173).** The GIF and KLIPY sticker grids put twelve icon filters inside the search bar, as the Emoji tab does
(§4): love, happy, laugh, sad, hello, yes, no, thanks, party, wow, good night, animals. KLIPY offers no category list to
Halo, so each filter runs a preset KLIPY search; typing replaces it, and tapping the chosen filter returns to trending.

**Data sent to KLIPY.** The app key, the search text, the device region, `content_filter=medium`, and `customer_id`, a
random per-install UUID (never a Matrix ID). Loading media tells KLIPY's CDN the device's IP address, like any link
preview; recipients' Halo loads it too (only with previews allowed). See [PRIVACY](../security/PRIVACY.md) §2.

**Favourites and Recent** (`KlipyShelf`) are kept on the device per account (UserDefaults, keyed by a hash of the user
ID): item metadata and URLs only, at most 200 favourites and 30 recents; dropped from memory on sign-out (D69).

**Key.** `HALO_KLIPY_API_KEY` in the git-ignored `ios/Config/Local.xcconfig` → Info.plist `HaloKlipyAPIKey`. Without it the
GIF tab and the KLIPY source are hidden and KLIPY links stay links. A client-side key is visible in the app binary by
design (KLIPY requires client-side calls); its limits live in KLIPY's Partner Panel. A testing key allows 100 requests per
hour (Q-KLIPY-PROD).

## 7. Attachment panel (D100, D154)
Telegram's attach sheet as a panel: **Gallery · File · Share · Article · More** (Article per D101, §7a; More per D154, §7b; Share per D163, §7d, in place of Location; Poll moved into More so it isn't duplicated in the bar, founder 2026-12-02; Express, §7c, moved to the expression panel, D168) in a floating
pill of icons alone (titles for VoiceOver and the large content viewer; Share uses the system share icon, D168), always opening on Gallery.
- **Gallery (D178):** Halo's own grid of the photo library, five to a row on the panel's background, the **camera as its first square** (permission requested in context on tap, denied/unavailable sheet with Settings link, 60 s short-video cap, EXIF/GPS stripped via `ImagePreparer`/`VideoPreparer`, M20-5), then the newest photos and videos with a check numbered in pick order and a video's length. Read access is asked when the Gallery first opens (`NSPhotoLibraryUsageDescription`); with limited access a last **More photos** square changes the selection (the automatic limited-access alert is off); without access the camera stays, an **All photos** square opens the system picker as a sheet (which needs no access) and a line offers Settings. The library is read in `HaloPlatform` (`SystemPhotoBrowsing`) through the design system's `PhotoLibraryBrowser` environment value (audit F-07). Checked or captured photos and videos join the composer's pending strip (M13/M20-3 batching, caption on the first), unchecked ones leave it. GIFs keep their animation (`ImagePreparer`).
- **File:** Files picker (≤ 50 MiB, sent as is as `m.file`/`m.audio`/`m.video`); no Paste image button (founder, D178): an image on the clipboard pastes into the message field.
- **Location:** a map with the user's position; **Send my current location** (`m.location`, `geo:` URI with accuracy, asset `m.self`) once a position is known, and **Send the pinned place** for the map's centre (asset `m.pin`). "While using" location access is asked for only when this tab opens; without it the pin still works. Sent through `Timeline.send_location` [VERIFIED F-FFI pinned SDK], encrypted in encrypted rooms. Received locations already render (TimelineMapper `.location`).
Domain: `OutgoingLocation`, `OutgoingPoll` (validation); ports `TimelineSession.sendLocation` / `createPoll` (adapter, fake, coordinator).

### 7a. Article (D101)
"Article" is a long message composed in Markdown (founder, 2026-11-23). The tab offers **New article** (or **Continue
article** when a draft exists) and opens a full-screen editor:
- **Write:** a monospaced `TextEditor` bound to `TimelineViewModel.articleDraft`, with a formatting bar (heading, bold,
  italic, strikethrough, link, bulleted and numbered lists, quote, inline code, code block) that acts on the selection
  (`ArticleMarkdown.apply`: inline formats wrap or unwrap, line formats prefix every touched line or remove the prefix,
  a link selects its `https://` placeholder) and a character count that turns red past 20,000 characters.
- **Preview:** headings, paragraphs, lists, quotes, fenced code and rules from `ArticleMarkdown.blocks`, inline styling
  by Foundation's Markdown parser; close to what Halo draws from the sent `formatted_body`.
- **Send** (enabled with text that fits) sends one text message through the ordinary path (`send` / `reply`): the SDK
  turns the Markdown into `formatted_body`, encrypted in encrypted rooms. **Close** keeps the draft in memory for the
  room; a failed send keeps it and says why. Nothing is stored on disk.

### 7b. More (D154, M23-4)
Interactive messages ([INTERACTIVE_MESSAGES](INTERACTIVE_MESSAGES.md)), compact enough that every section fits above the tab pill at the panel's normal
height: **Play** (two tiles side by side like Give's: **Roll a die**, one d6 in one tap, D196; **Lucky Wheel**, D197, which opens
`WheelComposer`), and **Create** (**List**, **Expenses**, **Poll** — the native poll form `PollComposer` with 2–20 answers, multiple choice, and hidden results). A send closes the panel; a failure keeps it open with the reason (`InteractivePanel.swift`; UI tests `testExpressTabSendsEffectsAndMoreTabRollsDice`, `testMoreTabMakesAListAndTicksIt`, `testMoreTabStartsALedgerAndAddsAnExpense`).
Below Create, a **Give** section holds **Card** and **Points** tiles side by side, each like Chats' Media Gallery row (accent disc, title, what it does). Points (`more-points-button`, DEBUG only until the Coin legal sign-off) opens the send sheet of FeatureCoin (coin/CLIENT §7a). The **Card** tile (`more-card-button`, ADR-0030) opens the Card Designer of FeatureCards as a sheet over the chat (`CardDesignerPanel`, made by the app: a feature never imports another feature); after a card is queued both sheet and panel close (UI test `testCardDesignerSendsCardAndCollectionShowsIt`). Without a signed-in account the section is hidden.
Effects moved out of More into their own tab (founder, 2026-12-02, D159).
### 7d. Share (D163)
Replaces the Location tab. A chip row — **Location · Sleep · Activity · Workout · Recap** — over the content; it opens on
Location, which is the former Location tab (`LocationTab`: map with a pin taking the room, then **My location** and
**Pinned place** side by side, D170; VoiceOver reads "Send my current location" and "Send the pinned place"); the
current-location button is always there (D165): "Locating…" until a fix arrives, **Allow access** (opens Settings) when
access is off. The other chips show LifeShare for this chat, made by the composition root (`TimelineView(lifeShare:)`,
`LifeSharePanel`); without LifeShare the tab is the location view alone (`ShareTab.swift`; UI tests
`testLifeShareCardInChatAndDashboardFromMoreMenu`, `testComposerPanelsSwapWithKeyboard`).

### 7c. Express (D159, D168)
In the expression panel, after Emoji (D168; it was in the attachment panel). Every celebration effect ([EFFECTS_ENGINE](../interactive-message/EFFECTS_ENGINE.md) §3) in its own tab: a search field
(name, description, category or wire name; the tab pill hides while it has the keyboard) holding the shelves inside the bar,
scrolling sideways, as in the system emoji keyboard (D166): **Featured**, **Favorites** and
**Recent** when not empty, the seven categories and nine collections for occasions, each an icon alone named for VoiceOver
(D165). With none chosen the grid shows every effect; tapping the chosen filter again goes back to every effect (D169). While the field is focused or has text, it takes the whole bar. Below, a five-column grid of effect icons with no
name and no tile behind them (D166; the name is in the preview, the long-press menu and VoiceOver).
A tile opens the effect's preview sheet at three quarters of the screen (D171; `EffectPicker`: live silent preview, description, its category's other effects,
intensity, optional message, favourite star, Send); a long press offers **Send Now** and the favourite toggle. A send closes
the panel (`ExpressTab.swift`).

## 8. Data models and API boundaries
| Piece | Module | Uses |
|---|---|---|
| `ComposerInputState`, `ComposerPanelMetrics`, `ComposerInputController`, `ComposerPanelArea`, `PanelTabPill`, `ComposerCircleButton`, `PanelSearchField`, `AsyncAnimatedImage` | HaloDesignSystem | SwiftUI, UIKit keyboard notifications |
| `Composer`, `ExpressionPanel`, `EmojiPanel`, `AttachmentPanel` (Gallery/File/Share/Article/More tabs, `PollComposer`), `ExpressTab` (in `ExpressionPanel`), `VoiceRecorder`, `KlipyMessageMedia` | FeatureTimeline | `TimelineViewModel` (`sendKlipy`, `insertEmoji`, `deleteBackward`, `attachPhoto`, `sendFile`, `sendLocation`, `createPoll`) |
| `StickerTabView`, `KlipyPanelView`, `KlipyPanelModel`, embedded `StickerPanelView` | FeatureStickers | `KlipyCatalog`, `StickerPanelViewModel` |
| `KlipyKind/Item/Rendition/Page`, `KlipyResponseParser`, `KlipyLink`, `KlipyShelf`, `KlipyPort`, `KlipyShelfPort`, `EmojiKeyboard`, `OutgoingLocation`, `OutgoingPoll`, `TimelineSession.sendLocation/createPoll` | HaloDomain | — |
| `KlipyCatalog` (actor) | HaloApplication | `KlipyPort`, `KlipyShelfPort` |
| `KlipyClient`, `KlipyShelfStore` | HaloPlatform | URLSession (ephemeral), UserDefaults |
The composition root injects the Stickers and GIFs tabs into `TimelineView` as closures (features never import each other).

## 9. Error scenarios
KLIPY unreachable or slow → the grid shows a spinner, then "Couldn't load GIFs" with Try again · send fails → the panel stays open with "Can't reach the server. It wasn't sent." · share trigger fails → ignored · a preview fails → its tile stays a placeholder · a KLIPY message's media fails → the link is shown.

## 10. Non-functional requirements and edge cases
Panels appear within one frame of the tap (no loading for emoji; KLIPY grids show placeholders until previews arrive); grid previews are decoded off the main thread at tile size with at most 40 frames each, and KLIPY media stays within a 48 MB memory cache.

Hardware keyboard (no docked keyboard: panels use the minimum height, focus timeout clears the lingering panel) · iPad split views and floating keyboards (overlap measured against the key window) · Reduce Motion / Low Power Mode (first frame only) · a page repeating an item (shown once) · ads or items without usable files in a KLIPY page (skipped) · a thread timeline (emoji and attachments only).

## 11. Acceptance criteria
- AC-CP1 Switching keyboard ↔ panel keeps the composer at the same height (no visible jump) on iPhone. Debug builds launched with `-halo.debug.composerTrace YES` record the field's drawn position every display frame (`ComposerMotionTrace`); the UI test attaches each swap's frames and their largest deviation.
- AC-CP1b The conversation moves with the composer while the keyboard opens and closes, at the newest message and scrolled up into history: on every drawn frame the distance between the message field and the content stays within 1.5 pt of its resting value (`HaloUITests.testTimelineMovesWithKeyboard`; the debug trace also records `timeline-trace`, the drawn bottom of the timeline's content, D133).
- AC-CP1c In a short room (no scrolling) the newest message stays just above the composer with the same gap while the keyboard opens and closes, and the oldest stays below the top bar (`testShortRoomStaysAboveComposerWithKeyboard`). AC-CP1d The message field growing several lines while scrolled up moves the composer and the message above it by the same distance and doesn't scroll to the newest message (`testGrowingMessageFieldKeepsScrolledUpMessagesInPlace`). AC-CP1e Landscape (iPad only, rooms stay upright on an iPhone): the composer and newest message stay above the keyboard (`testLandscapeComposerAndNewestMessageStayAboveKeyboard`; needs a software keyboard, so it skips on the simulator with the Mac keyboard attached).
- AC-CP2 An emoji, a Halo sticker and a KLIPY GIF can each be sent within two taps of opening the panel.
- AC-CP3 A KLIPY GIF sent into an encrypted room arrives as an encrypted message whose body is the KLIPY URL; Halo shows it animated, Element shows the link.
- AC-CP5 ↑ / ↓ resizes an open panel smoothly and returns the composer to the same place (UI test measures it).
- AC-CP6 The Article editor's formatting bar writes Markdown, the preview draws it, Close keeps the draft and Send posts one formatted message (`ArticleMarkdownTests`, `ArticleComposerTests`, `testComposerPanelsSwapWithKeyboard`).
- AC-CP4 No KLIPY media file is written to disk (ephemeral session, memory cache only).

## 12. Test requirements
Unit: `ComposerInputStateTests` (transitions, hand-over sum), `ViewportEdgeFollowTests` (D133), `ComposerInputControllerTests`, `EmojiKeyboardTests`, `KlipyModelsTests` (parser against a real response shape, links, shelf), `KlipyCatalogTests`, `KlipyClientTests`/`KlipyShelfStoreTests`, `KlipyPanelModelTests`, `ComposerKlipyTests` (send URL, refuse others, row detection, gating, delete). UI: `HaloUITests.testComposerPanelsSwapWithKeyboard`, `testStickerPanelAndPackCreationFlow`, `testInChatSearchTakesTheComposersPlace` (search in the composer's place, draft kept, one top-bar pill). Device (📱): AC-CP1 feel on hardware, AC-CP3 against Element.

## 13. Open questions
Q-KLIPY-REHOST, Q-KLIPY-PROD ([OPEN_QUESTIONS](../OPEN_QUESTIONS.md)).
