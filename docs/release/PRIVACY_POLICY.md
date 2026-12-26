# Halo Privacy Policy

*Last updated: 2026-12-26 — Publish at `[https://YOUR_DOMAIN/privacy]` before Beta 2 / App Store submission. Draft: publish only text verified against the shipped build (`APP_STORE_METADATA.md` §4).*

Halo is an independent iOS and iPadOS client for the Matrix messaging protocol. Privacy is a core design principle: Halo contains **no third-party analytics, advertising, tracking, or crash-reporting SDKs**.

## 1. Data Halo Does Not Collect
- Halo's developer does **not** operate a central analytics server and does **not** collect your messages, contacts, Matrix ID, room list, or usage telemetry.
- Crash diagnostics use Apple's built-in opt-in Crash Organizer and on-device MetricKit only (D114). MetricKit reports stay on your device for at most 30 days and are included only in a diagnostics archive you export and share yourself.

## 2. Where Your Data Goes
Data leaves your device only when required for the features you use:
- **Your Matrix homeserver:** Messages, media, reactions, read receipts, typing notices (optional), and Halo preference account data (`one.mbm.halo.*`) are sent to the Matrix homeserver you sign in to. In end-to-end encrypted (E2EE) rooms, message content and media are encrypted on your device before upload.
- **Push notifications (Sygnal & Apple APNs):** When notifications are enabled, your homeserver sends push metadata (room ID and event ID) via the push gateway to Apple Push Notification service (APNs). Halo fetches and decrypts the event on your device inside the Notification Service Extension.
- **KLIPY GIF & sticker search (optional):** When you open the GIFs tab or search KLIPY, your search query, region, share events, a random per-install identifier (never your Matrix ID, access token, or message text), and your device IP address are sent directly to KLIPY (`api.klipy.com` / `static*.klipy.com`). Received KLIPY links load only when media previews are enabled.
- **Link previews (optional, off by default):** If you turn on Link previews (and separately opt in for encrypted chats), Halo asks your Matrix homeserver (`GET /_matrix/client/v1/media/preview_url`) to fetch the preview. Your homeserver operator learns the previewed URL; the destination website sees only your homeserver, never your device IP.
- **Location & voice messages (explicit user action only):** Location coordinates (`m.location`) and voice recordings (`m.audio`) are accessed and sent only when you explicitly choose to send them, and are encrypted in E2EE rooms. While you choose a place on the map, Apple Maps receives the area shown and the place under the pin to draw the map and name the place.
- **Apple Health summaries (LifeShare, explicit user action or opt-in):** Halo reads Apple Health only after you connect it, and only to show you your own sleep, activity and workouts. Raw Health samples never leave your device. A summary (for example "slept 7h 30m" or "8,432 steps") is sent only when you tap Send after previewing it, or to a chat where you turned on automatic sharing for that signal. It is sent as a message to your homeserver: encrypted in E2EE chats; readable by the homeserver in unencrypted chats (Halo warns you before sending). Health data is never used for advertising or tracking and is not stored in iCloud by Halo.
- **Diagnostics export (explicit user action only):** Logs and unread-state diagnostics never leave your device unless you explicitly choose **Settings → Send feedback** and share the archive yourself.

## 3. On-Device Storage & Security
- Session credentials and database encryption keys are stored in the iOS Keychain (`afterFirstUnlockThisDeviceOnly`, non-synchronizable).
- Local drafts in `halo.sqlite` are encrypted at rest with AES-256-GCM using a per-account Keychain key, in addition to iOS file protection (`completeUntilFirstUserAuthentication`).
- **Reminders:** When you ask to be reminded of a message, Halo keeps the time, the sender's name and up to 200 characters of the message on this device, encrypted like drafts, until you finish or remove the reminder. If the message is deleted, its text is removed too. Reminders are never sent anywhere; the notification is made on your device and says nothing about its content while App Lock is on.
- **Scheduled messages:** If your homeserver offers it, you can have it send a message later. Halo gives it the message when you schedule it: already encrypted in encrypted chats, readable by your homeserver in others. Your homeserver learns that a message is planned, for which chat and for when. Until it's sent, Halo keeps a copy on this device, encrypted like drafts. Signing out cancels scheduled messages when your homeserver can be reached.
- **Voice message transcripts:** Halo shows what voice messages say, for those you send and those you receive. Your device does this itself with Apple's on-device speech models; neither the recording nor the text is sent to Halo, to Apple or to the other people in the chat. iOS may download the model for a language from Apple first. The text is kept on this device, encrypted like drafts, for at most 30 days. It is removed when Halo learns that the message was deleted, when you leave the chat, when you sign out, or when you turn off **Settings → Chats & Media → Transcribe voice messages**.
- **Translations:** When you choose **Translate** on a message, your device translates it itself with Apple's on-device translation. The text is not sent to Halo or to a translation service. iOS asks you before it downloads a language from Apple. The translation is not stored; it is gone when the chat closes.
- **On-device message search index:** Stored locally in `search-index.sqlite` with iOS `complete` file protection (unreadable while locked) and excluded from backups. Search queries never leave your device. Search also finds voice messages by their transcripts: it reads those from their encrypted storage while you search and doesn't copy them into the index.
- **Siri, Spotlight & Widgets (opt-in):** Off by default. If you enable **Chats in Siri and Spotlight**, up to 100 chat names and room IDs (no message text or avatars) are indexed locally for Siri, Spotlight, and the Unread Chats widget. Turning the setting off or signing out deletes them immediately.

## 4. Contact
For privacy questions or requests, contact: `[privacy@YOUR_DOMAIN]`.
