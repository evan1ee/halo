# Feature: Settings and Diagnostics

> Priority: P1 · Milestone: M5 (diagnostics in M3) · Modules: FeatureSettings · Requirements: R-P1-SET

## 1. Purpose
One place for account, notifications, privacy, appearance, storage, diagnostics and legal notices.

## 2. User stories
- I control receipts privacy, notifications defaults and media previews.
- I can export diagnostics when something looks wrong.
- I can read the open-source acknowledgements.

## 3. Functional requirements
| Section | Items |
|---|---|
| Account | Profile, sessions (built: list, ADR-0018; sign out one or all others with the password, `POST /delete_devices` with password authentication like ADR-0019, M18-13; an account-page (OIDC) account is pointed to its account page), change password (built, ADR-0019), sign out |
| Security | Verification status (verify row, built), recovery key setup/change (built), key backup state and identity reset ("Lost your recovery key?", built, M18-3), **App Lock** (built, D147, M20-15): a switch (off by default; turning it on or off needs the device's check: Face ID or Touch ID, passcode as fallback) and, while it is on, "Lock after": Immediately, 1 minute (default), 5, 15 minutes, 1 hour |
| Notifications | Permission status, push health, defaults for DMs/groups (built: all messages / mentions and keywords), name and @room mention toggles (built), keywords: add and remove your own, not case sensitive, whole words, up to 25 (built, ADR-0026, M20-14) |
| Privacy | Read receipts: public / private (D7); typing notices on/off; media previews (built) |
| Link previews | Two switches in their own section, **both off by default** (D148, M20-17, built): "Link previews" lets the homeserver fetch the first web link of a message for a card under it; "In encrypted chats" (disabled until the first is on) also covers end-to-end encrypted chats. The footer says the homeserver sees the link and the phone never contacts the site. `PreferencesSnapshot.linkPreviews` / `linkPreviewsInEncryptedChats` (`halo.linkPreviews`, `halo.linkPreviews.encrypted`) |
| Effects | "Effect sounds" and "Effect haptics" (D158, built, both **on** by default): whether celebration effects people send play their sound (which still follows the Ring/Silent switch) and their haptics. `PreferencesSnapshot.effectSound` / `effectHaptics` (`halo.effects.sound`, `halo.effects.haptics`); favourites and recents of the effect picker live beside them (`halo.effects.favorites`, `halo.effects.recents`) |
| Appearance | System / light / dark, text size follows Dynamic Type |
| Stickers | Manage packs (built: list + remove enabled packs), favourites (links to the sticker manager; not built) |
| Bots | Allowlisted bot user IDs for template cards (synced as `one.mbm.halo.bot_allowlist`, an edit changes only what the user changed, D120; see BOT_MESSAGES §3) |
| Storage | SDK store sizes (`getStoreSizes()` breakdown: Media cache, Messages & room state, Encryption keys, Halo database), clear media cache (clears SDK media store via retention cleanup, Halo media temp files, and in-memory caches without touching keys, drafts or unsent messages, AC-SET-3), and media cache retention limits (D55: 1 GB / 30 days default, configurable size and expiry persisted through `PreferencesStore` and applied to the SDK — **built** 2026-11-28, ROADMAP M20-13). Message search has a section of its own: progress, size, pause, mobile data, delete and rebuild (MESSAGE_SEARCH FR-14) |
| Diagnostics | Auditor summary (debug/TestFlight), "Reconcile now", "Export diagnostics (.zip)" (`DiagnosticsZipArchive`, built) |
| Privacy (app switcher) | "Hide content in app switcher" (D61, built); with App Lock on the cover is always shown, whatever this says (D147) |
| Focus | "Follow Focus filters" (D104, built, default **off**): only while on does a Focus's Halo filter (D90) narrow the chat list |
| Setup | First-run checklist (SCREEN_SPECIFICATIONS S15, built) |
| Feedback | "Send feedback": share sheet with an optional diagnostics `.zip` the user chooses to attach (built) |
| About | Version, SDK version, **Acknowledgements** (generated, D39), licence notice, privacy policy and support links (built; `halo.mbm.one`, the pages must be live before Beta 2, ROADMAP M22-6), "What's New" (built) |

## 4. Non-functional requirements
Every setting persisted immediately; server-backed settings show their sync state.

## 5–6. Flows and states
Hub-and-subpage inset-grouped navigation list (founder 2026-12-05):
- **Root hub:** Profile Hero card (`AvatarCircle` 56 pt, display name, `@handle`, and `Verified device` / `Device unverified` pill), conditional `Verify this device` callout banner directly beneath it when verification is needed, then three grouped sections with `28×28` `FeatureIconBadge` rows and live trailing summaries:
  1. **Account & style:** Sessions (device count), Sticker library, Appearance & Effects (current theme).
  2. **Messaging & safety:** Notifications (permission status), Privacy (`Private` / `Standard`), Security & App Lock (App Lock state + warning dot when unverified), Chats, Media & Bots (photo preview mode).
  3. **Data & about:** Storage & Search (total bytes on device), Diagnostics (`0 unexplained` or attention badge), About & Feedback (app version), followed by a standalone destructive **Sign out** section.
- **Focused sub-pages:** Profile, Sessions, Appearance & Effects (segmented theme picker, Effects, Focus), Notifications (Permission, Rooms & mentions, Keywords), Privacy (Privacy toggles + Link previews), Security & App Lock (Verify banner, App Lock, Encryption & backup, Access / Change password), Chats, Media & Bots, Storage & Search (segmented storage usage bar + breakdown + retention + Message search), Diagnostics, and About & Feedback.
- Toggles apply immediately (with rollback on server failure).

## 7. Data models
`PreferencesSnapshot` through `PreferencesPort` (`UserDefaultsPreferencesStore`, `halo.*` keys), read and written only via the shared `PreferencesStore` (audit F-05: `FeatureSettings` has no store of its own); server-backed: push rules, account data.

## 8. API boundaries
`AccountDataPort`, `ProfilePort`, `EncryptionPort`, `PusherPort`, platform ports.

## 9. Error scenarios
A server-backed toggle fails → revert and toast.

## 10. Edge cases
Notification permission revoked in iOS Settings → status shows "Off" with a link.

## 11. Acceptance criteria
- AC-SET-1 The acknowledgements list matches the generated inventory for the build.
- AC-SET-3 "Clear media cache" frees at least 95 % of the size it showed and never removes keys, drafts or unsent messages.
- AC-SET-4 App Lock (D147, M20-15): off by default; the switch moves only after the device authenticated the person (on and off); a device without a passcode keeps it off and says why; a dismissed check changes nothing and shows no error. With it on, a cold start is locked, the lock comes after the chosen delay measured from the background (changing the date or restarting can't keep Halo open), the lock screen shows no chat name and starts the device's check by itself once per arrival (Face ID opens Halo with no tap; Unlock tries again after a failed or dismissed check, D179), and the app-switcher cover is always on. The unread-chats widget then shows counts only and the Share extension asks the device before showing chats. Notifications keep iOS's own preview setting.
- AC-SET-2 Switching to private receipts makes later receipts `m.read.private` (verified on the server).

## 12. Test requirements
Unit: preference persistence; integration S-SET-1 (private receipts).

## 13. Open questions
—
