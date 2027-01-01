# Halo Web Design System

Halo Web maintains strict visual and semantic parity with Halo iOS (`HaloDesignSystem`). All tokens live in [`src/styles/tokens.css`](../src/styles/tokens.css) and [`src/styles/globals.css`](../src/styles/globals.css).

## Color Tokens

| Token | Light | Dark | Role |
|---|---|---|---|
| `--halo-bg-primary` | `#FFFFFF` | `#0E0F12` | Primary canvas |
| `--halo-bg-secondary` | `#F4F5F7` | `#17191E` | Grouped surfaces |
| `--halo-bg-elevated` | `#FFFFFF` | `#1E2128` | Cards, dialogs, popovers |
| `--halo-text-primary` | `#111317` | `#F2F3F5` | Primary body ink |
| `--halo-text-secondary` | `#5B616E` | `#A3A9B6` | Timestamps, secondary metadata |
| `--halo-accent` | `#007AFF` | `#0A84FF` | Primary actions, links |
| `--halo-attention` | `#C2410C` | `#FF7A33` | Unread dots & counts (burnt orange) |
| `--halo-mention` | `#D6336C` | `#F06595` | `@n` mention badges (magenta-rose) |
| `--halo-success` | `#237A35` | `#51CF66` | Confirmed, E2EE active, settled |
| `--halo-warning` | `#8A6100` | `#FCC419` | Pending, unverified, approximate |
| `--halo-danger` | `#C92A2A` | `#FF6B6B` | Failed sends, destructive actions |
| `--halo-bubble-own` | `--halo-paper-own` | `--halo-paper-own` | Own message bubbles, solid with white text |
| `--halo-bubble-other` | `#F4F5F7` | `#17191E` | Other participants' bubbles over a background picture; without one their text has no bubble |

## Paper Layout

The page is the chat; everything else floats on it as a panel (`.halo-panel`, radius `--halo-radius-panel`, 28 px).

| Token | Light | Dark | Role |
|---|---|---|---|
| `--halo-paper-own` | `#0A66DB` | `#1B66DA` | Own bubbles, selected filter |
| `--halo-paper-own-card` | `#E1EEFF` | `#1D3A63` | Selected chat, round actions |
| `--halo-paper-card` | `#F0F6FF` | `#15233A` | Cards, search field, filters |
| `--halo-paper-ink` | `#0757BE` | `#8FC1FF` | Icons and links on those |
| `--halo-paper-over` | white, 92% | `#17191E`, 92% | Text laid over a background picture |
| `--halo-panel-bg` / `--halo-panel-glass` | white / 84% | `#17191E` / 84% | Panel without / with a picture behind it |

- **Icon:** the app's green disc. `scripts/generate-app-icons.swift` draws the tab mark and the home-screen icons with the iOS ones; don't edit them by hand.
- **Sidebar:** the first six favourites are faces above the list and aren't repeated in it. Searching replaces both with chats and messages.
- **Chat backgrounds:** the Apple apps' own. Colors and names live in `src/domain/backdropCatalogue.ts`, which a test compares with the Swift source; the line art in `src/features/appearance/art` is exported from the Swift drawing code by `scripts/export-web-backgrounds.sh` (run it again after changing the art). Times and names sit directly on a scene, and get a surface on a wallpaper or a photo.
- **Chat:** no title bar. The chat's picture opens the info card; a thread opens in the same place, one at a time. Messages step aside for the card when there is room, and it covers them when there isn't.
- **Phone (under 768 px):** the sidebar and the chat are each a full screen.
- **Settings:** a list of pages beside the open one, built from `SettingsGroup` cards and rows (`features/settings/SettingsControls.tsx`). On a phone the list opens each page. A switch changes only once the server has agreed, and a setting that couldn't be read says so.
- The chat list has no lock. The info card says whether a chat is encrypted.

## Accessibility & Honest UI

- **High Contrast (`@media (prefers-contrast: more)`):** Automatically switches to iOS High-Contrast color variants and increases hairline stroke width to `1.5px`.
- **Reduced Transparency (`@media (prefers-reduced-transparency: reduce)`):** `.halo-glass` degrades to opaque `--halo-bg-elevated`, and `.halo-panel` to `--halo-panel-bg`, without backdrop blur.
- **Reduced Motion (`@media (prefers-reduced-motion: reduce)`):** Motion tokens shorten to calm cross-fades/instant transitions.
- **Honest Indicators:** Approximate unread counts render with an outer ring (`UnreadIndicator`), sending messages render with dashed border + `"Sending…"` pill, and failed sends render with a danger border + `"Not sent"` pill.
