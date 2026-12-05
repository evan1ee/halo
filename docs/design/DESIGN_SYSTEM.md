# Design System

Module: `HaloDesignSystem`. Halo has **its own visual identity** — it isn't derived from Element X's colours,
icon set, layouts or component shapes (D37). Values below are the starting tokens; they change only via this document.

**North star (D84):** Halo feels like a first-party Apple app — Messages, Mail and Photos are the reference for behaviour —
with its own colours, icon and artwork. **Implementation status (2026-11-22):** tokens (§2–§6), asset catalogues (Light/Dark/Increase Contrast + placeholder `AppIcon`), WCAG AA contrast test (`ColorContrastTests`, AC-UX-2), `HaloFeedback`, shared components (`RoomRow`, `UnreadIndicator`, `HaloBanner`, `LoadingState`, `ErrorState`, `EmptyState`), and the token gate (`scripts/check-design-tokens.sh`, AC-UX-1) are implemented in `HaloDesignSystem` (M11).

## 1. Principles
1. **Calm**: neutral surfaces, colour reserved for meaning (attention, mentions, errors).
2. **Honest states**: pending, failed and uncertain states always look different from confirmed ones.
3. **Native**: SF Pro, SF Symbols, system materials, standard gestures; no custom fonts in the MVP.
4. **Accessible first**: Dynamic Type, VoiceOver, contrast ≥ WCAG AA (4.5:1 text, 3:1 large text/UI).
5. **System before custom** (D84): use the SwiftUI/system component when one exists (`List`, `NavigationStack`, `.searchable`,
   `.swipeActions`, `.contextMenu`, `ContentUnavailableView`, `PhotosPicker`, `ShareLink`, Quick Look); a custom control
   needs a reason in its doc comment. Match Apple's interaction patterns before inventing new ones (§11).

## 2. Colour tokens
Defined as asset-catalogue colours with light/dark variants; code uses semantic names only.

| Token | Light | Dark | Use |
|---|---|---|---|
| `bg.primary` | #FFFFFF | #0E0F12 | Screens |
| `bg.secondary` | #F4F5F7 | #17191E | Grouped backgrounds, composer |
| `bg.elevated` | #FFFFFF | #1E2128 | Sheets, panels |
| `text.primary` | #111317 | #F2F3F5 | Body |
| `text.secondary` | #5B616E | #A3A9B6 | Meta, timestamps |
| `accent` | #007AFF (Apple system blue; ≥ 3:1 as a control colour, Increase Contrast ≥ 4.5:1) | #0A84FF | Primary actions, own bubbles, links |
| `onAccent` | #FFFFFF | #111317 | Text/glyphs on an `accent` fill (6.04:1 / 5.68:1) |
| `attention` | #C2410C (burnt orange) | #FF7A33 | Unread badge fill |
| `onAttention` | #FFFFFF | #111317 | Count on the unread badge (5.18:1 / 7.16:1) |
| `mention` | #D6336C | #F06595 | Mention badge fill `@` |
| `onMention` | #FFFFFF | #111317 | Count on the mention badge (4.62:1 / 6.20:1) |
| `success` | #237A35 | #51CF66 | Bot completed, sent |
| `warning` | #8A6100 (amber) | #FCC419 | Pending, unverified — a yellow-amber hue, kept clearly apart from `attention` so "pending" never reads as "unread" |
| `danger` | #C92A2A | #FF6B6B | Failed, destructive |
| `bubble.own` | accent at 14 % on bg | accent at 28 % | Own messages |
| `bubble.other` | `bg.secondary` | `bg.secondary` | Others' messages |
| `bubble.quote` | white at 80 % | white at 10 % | The card a reply quotes its original in, laid over either bubble; `text.primary` on it ≥ 4.5:1 over both (tested) |

A unit test over the asset catalogue (M0) checks every foreground/background pair used: `text.*`, `accent`, `success`, `warning`, `danger`
on `bg.primary`, `bg.secondary` and `bg.elevated` (≥ 4.5:1), and each `on*` token on its fill (≥ 4.5:1), in light and dark. The values
above were chosen to pass it (ratios computed with the WCAG 2.x formula; badge pairs shown in the table).

## 3. Typography
Text styles map to Dynamic Type: `title` (.title2 semibold), `headline` (.headline), `body` (.body), `bodyEmphasis` (.body semibold),
`meta` (.footnote), `caption` (.caption1), `code` (.body monospaced). No fixed font sizes anywhere.

## 4. Spacing, radius, elevation
- Spacing scale (pt): `xxs 2 · xs 4 · s 8 · m 12 · l 16 · xl 24 · xxl 32`.
- Radius: `small 6` (chips), `medium 12` (cards), `bubble 18` (message bubbles, continuous corners), `sheet 24`.
- Elevation: system materials (`.regularMaterial`) for panels; no custom shadows except the sticker preview (y 8, blur 24, 20 %).

## 5. Iconography
SF Symbols only (MVP). Halo-specific glyphs (app icon, empty-state illustrations) are original artwork commissioned or drawn for Halo — never taken from Element.

## 6. Motion
- Standard spring: `.spring(response: 0.35, dampingFraction: 0.85)`; sticker panel: `.spring(response: 0.3, dampingFraction: 0.9)`.
- Badges change with a fade + scale (0.15 s). Bubbles appear with a 0.2 s fade + 4 pt rise.
- **Reduce Motion (`HaloMotion`, AC-MOT-2):** all animations, `withAnimation` calls (`HaloMotion.animate`), transitions (`HaloMotion.slide`, `HaloMotion.scalePop`), and symbol effects (`haloSymbolReplace`, `haloSymbolPulse`, `haloNumericTextTransition`) route through `HaloMotion` (enforced by SwiftLint `no_raw_with_animation` and `no_raw_animation_modifier`). Under Reduce Motion, springs/slides/scales degrade to calm cross-fades, programmatic scrolls jump without sliding (`HaloMotion.scroll(reduceMotion: true) == nil`), and stickers show their first frame.
- **Reduce Transparency, Increase Contrast, Bold Text (`HaloAccessibility`):** bars (`.haloBarBackground()`), media overlay pills (`.haloOverlayPillBackground()`), and the app-switcher privacy cover fall back to opaque high-contrast surfaces under Reduce Transparency or Increase Contrast; cards and inline states gain crisp borders (`.haloContrastBorder`) and custom strokes thicken under Increase Contrast and Bold Text (`legibilityWeight == .bold`).

## 7. Components (MVP)

| Component | Variants / states |
|---|---|
| `Avatar` | sizes 24/32/40/52/56/96; image / initials (deterministic colour from id hash: a pale circle of the hue with the letter darkened in light mode and lightened in dark mode, ≥ 4.5:1, `AvatarTint`), optional outer ring frame (`showsOuterFrame`) and inner border (`avatarBorderColor`); presence dot (P2) |
| `FeatureIconBadge` | continuous squircle (radius ~27%, sizes 52/36/28) with soft semantic tint (`FeatureIconTone`: blue, rose, violet, amber, indigo, orange, teal, green; ≥ 4.5:1 Light/Dark, ≥ 7:1 Increase Contrast + border) and monochrome SF Symbol or `LuckyWheelSymbol` fitted inside a normalized `50%` optical glyph box (`FeatureIconBadge.glyphBoxSize`); separates Chats presets, Composer tiles, Timeline cards, Settings, Room Info, User Profile, and Card Designer icons from circular chat avatars |
| `HaloGlassButtonStyle` | `.haloPrimary` (tactile Liquid Glass capsule with `text.primary` ink and hairline rim, falling back to elevated opaque capsule under Reduce Transparency/Increase Contrast) and `.haloSecondary` (quiet recessed capsule for secondary or completed actions, ≥ 4.5:1 across surfaces); sizes `.regular` / `.compact` (minHeight 44) and `.small` (34) |
| `RoomRow` | plain list row with text-aligned divider, 52 pt borderless circular avatar, 2-line preview with emphasized sender prefix, timestamp top-trailing with `UnreadIndicator` (`.none/.dot/.count/.mentions`) stacked underneath, bold (`hasUnread`), muted, favourite, invite |
| `UnreadIndicator` | dot · count (1–99, "99+") · mention (`@n`) · approximate (dot with a ring) |
| `MessageBubble` | own/other · grouped first/middle/last · states sending/sent/failed · edited · reply quote: a `bubble.quote` card (radius `medium`) at the top inside the bubble, the original sender in semibold on one line and up to two lines of its text, as wide as the bubble; a reply with no text bubble (photo, sticker, file, GIF, jumbo emoji, bot card) shows the card in a small bubble above its content |
| `ReactionChip` | count, own-selected, pending |
| `TimelineSeparator` | date · read marker ("New") |
| `MediaTile` | image/video/file/audio; loading/failed/blurhash |
| `StickerView` | static/animated, paused, unavailable |
| `BotCard` | checklist, task, reminder, compact status; "Bot card" affordance; row states open/pending/completed/failed/unavailable |
| `Banner` | offline, unverified device, soft logout, push disabled |
| `EmptyState` | icon, title, message, optional action |
| `ErrorState` | inline (tile/row) and full-screen with retry |
| `haloToolbarTitle()` | the glass capsule title in the navigation bar's principal slot: min height 44, grows with the text, header trait, large content viewer; the bar still clamps its Dynamic Type (M21-5) |
| `LoadingState` | skeleton rows/bubbles (no spinners for lists) |

## 8. Loading, empty and error states
Every screen spec ([SCREEN_SPECIFICATIONS.md](SCREEN_SPECIFICATIONS.md)) defines all three. Rules: show cached content first; skeletons only when nothing is cached;
errors inline where the data is; never a blank screen.
The chat list's placeholder appears only after 500 ms (`LoadingState.roomListDelay`): cached chats go from the launch screen
straight to the list. Skeleton rows live inside the real list (`RoomListPlaceholderRows`, hidden for those 500 ms, then shown without animation); a shown list is never replaced by a skeleton, not by a resubscription either, and the list is never swapped for a separate skeleton `List` (D134).

## 9. Accessibility checklist (per component)
VoiceOver label + value + hint (e.g. RoomRow: "Alice, 3 unread messages, last message 'see you', 10:42"); minimum hit target 44×44;
Dynamic Type up to AX5 without truncating essential info (controls with a fixed place, the composer's buttons and the panel tabs, stop growing at `xxLarge` / `xxxLarge` and offer the large content viewer); colour is never the only signal (badges have text/shape); Bot-card states have text labels.

## 10. Themes
System (default), Light, Dark. P2: accent colour choices.

## 11. Apple-native patterns (D84)
| Pattern | Rule |
|---|---|
| Materials (iOS 26) | Navigation bars, toolbars, sheets and menus keep the system Liquid Glass material; never paint an opaque background behind them. Floating controls (composer, sticker preview) use system materials; Reduce Transparency falls back automatically. The "Jump to unread" pill is the exception: `textPrimary` on an opaque `bgElevated` capsule in every mode, because it floats over bubbles and must pass contrast. |
| Titles | Large titles on the root ("Chats") and on Settings, Stickers and Activity; inline titles on deeper screens. No empty titles. |
| Primary actions | Compose top-trailing (`square.and.pencil`), secondary destinations in a more menu (D85); destructive actions last, red, with confirmation: a centred `.alert` with the red action and Cancel, like Sign out (D180), never a `confirmationDialog` popover. |
| Room top bar | Search (`magnifyingglass`, `⌘F`) and the room avatar (Room info, `⌘I`) share one Liquid Glass capsule at the trailing edge: one pill with two 44 pt buttons, not two circles (founder, 2026-11-29). In-chat search opens in the composer's place, never as a bar under the navigation bar. |
| Rows | Swipe actions carry an SF Symbol and a label; leading = read/unread, trailing = mute/favourite (Mail). Long-press opens a context menu with a preview. |
| Timeline | Swipe right to reply, double-tap to react 👍, long-press for the reaction bar and actions (Messages). |
| Refresh | `.refreshable` only where a manual refresh does something (room list → a sync round trip). |
| Permissions | Ask in context, after a priming screen that explains the benefit (notifications S14, photos on first attach). |
| Haptics | Through `HaloFeedback` only (`.sensoryFeedback`): send `.impact(weight: .light)`, reaction `.selection`, swipe threshold `.impact`, success `.success`, failure `.error`. Never on scroll or on every sync change. |
| Symbols | SF Symbols with `.symbolRenderingMode(.hierarchical)` by default; `.symbolEffect` for state changes (sending → sent), off under Reduce Motion. |

## 12. Voice and tone
Short, plain, sentence case, no blame, no jargon, one action. Say what happened and what to do: "Couldn't send. Tap to try again."
— not "Error M_UNKNOWN (500)". Matrix words are allowed only where the user needs them (homeserver, recovery key) and get a
one-line explanation the first time. Technical detail goes to diagnostics, never into an alert.

**One error map** (M21-7): `HaloErrorCopy` (HaloDomain) is the only place a `HaloError` becomes words. `message(for:)` is the
general sentence; `message(for:during:)` takes what the person was doing and says what happened to it ("Can't reach the server.
Your message was kept."). A new screen adds an `Activity` or uses an existing one; tests cover every case for every activity,
and `scripts/check_localisation.py` fails on a sentence chosen by error case elsewhere, or a message that shows an error code.
Where a code was shown before, the failure is logged with it instead.
Offline sentences open with "Can't reach the server".

