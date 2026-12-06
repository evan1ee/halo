# Halo Web Design System

Halo Web maintains strict visual and semantic parity with Halo iOS (`HaloDesignSystem`). All tokens live in [`src/styles/tokens.css`](../src/styles/tokens.css) and [`src/styles/globals.css`](../src/styles/globals.css).

## Color Tokens

| Token | Light | Dark | Role |
|---|---|---|---|
| `--halo-bg-primary` | `#FFFFFF` | `#0E0F12` | Primary canvas |
| `--halo-bg-secondary` | `#F4F5F7` | `#17191E` | Sidebar, composer, grouped surfaces |
| `--halo-bg-elevated` | `#FFFFFF` | `#1E2128` | Cards, dialogs, popovers |
| `--halo-text-primary` | `#111317` | `#F2F3F5` | Primary body ink |
| `--halo-text-secondary` | `#5B616E` | `#A3A9B6` | Timestamps, secondary metadata |
| `--halo-accent` | `#007AFF` | `#0A84FF` | Primary actions, links |
| `--halo-attention` | `#C2410C` | `#FF7A33` | Unread dots & counts (burnt orange) |
| `--halo-mention` | `#D6336C` | `#F06595` | `@n` mention badges (magenta-rose) |
| `--halo-success` | `#237A35` | `#51CF66` | Confirmed, E2EE active, settled |
| `--halo-warning` | `#8A6100` | `#FCC419` | Pending, unverified, approximate |
| `--halo-danger` | `#C92A2A` | `#FF6B6B` | Failed sends, destructive actions |
| `--halo-bubble-own` | `rgba(91, 75, 219, 0.14)` | `rgba(140, 127, 240, 0.28)` | Own message bubbles |
| `--halo-bubble-other` | `#F4F5F7` | `#17191E` | Other participants' bubbles |

## Accessibility & Honest UI

- **High Contrast (`@media (prefers-contrast: more)`):** Automatically switches to iOS High-Contrast color variants and increases hairline stroke width to `1.5px`.
- **Reduced Transparency (`@media (prefers-reduced-transparency: reduce)`):** `.halo-glass` degrades to opaque `--halo-bg-elevated` without backdrop blur.
- **Reduced Motion (`@media (prefers-reduced-motion: reduce)`):** Motion tokens shorten to calm cross-fades/instant transitions.
- **Honest Indicators:** Approximate unread counts render with an outer ring (`UnreadIndicator`), sending messages render with dashed border + `"Sending…"` pill, and failed sends render with a danger border + `"Not sent"` pill.
