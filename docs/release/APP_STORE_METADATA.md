# Halo — App Store Metadata & Release Checklist

Draft metadata for App Store Connect (`Q-APPSTORE`, D115). Replace bracketed `[...]` placeholders with your published domain and contact details before submission.

## 1. App Information
- **Name:** Halo
- **Subtitle (≤ 30 chars):** Fast, reliable Matrix chat
- **Primary Category:** Social Networking
- **Secondary Category:** Utilities *(optional)*
- **Bundle ID:** `one.mbm.halo` (D63)
- **Primary Language (Beta 1):** English (`en`, D111)
- **Support URL:** `[https://YOUR_DOMAIN/support]` (source: [SUPPORT.md](SUPPORT.md))
- **Privacy Policy URL:** `[https://YOUR_DOMAIN/privacy]` (source: [PRIVACY_POLICY.md](PRIVACY_POLICY.md))

## 2. Store Copy
Check every store claim against the release candidate before submission (in-app voice playback, poll voting, and content reporting are implemented in code; confirm on-device behavior before 1.0).
- **Promotional Text (≤ 170 chars):**
  > End-to-end encrypted Matrix messaging for iPhone and iPad — built natively for iOS 26 with rock-solid unread counts, custom sticker packs, and zero tracking.
- **Description:**
  > Halo is an independent, native iOS client for the open Matrix protocol, built from the ground up with SwiftUI and the official Matrix Rust SDK.
  >
  > **Highlights**
  > - **Honest unread counts & notifications:** Unread indicators, read receipts, and the app icon badge are computed locally from synchronized Matrix state — never overwritten by stale server badge counts.
  > - **End-to-end encryption:** Cross-signing verification (SAS emoji/decimal) and Recovery Key backup/restore out of the box.
  > - **Rich messaging:** Replies, threads, edits, reactions, mentions, pinned messages, voice messages, polls, location cards, Markdown articles, and full-screen photo viewer with Live Text.
  > - **Custom sticker packs:** Browse, search, favorite, and manage MSC2545 image packs — or save any photo directly into your own sticker pack.
  > - **Apple-native experience:** Liquid Glass navigation, Dynamic Type & VoiceOver support, iPad split view with hardware keyboard shortcuts and drag-and-drop, Home Screen & Lock Screen widgets, Focus filters, and optional Siri & Spotlight integration.
  > - **Private by design:** Zero third-party analytics, ads, or crash-reporting SDKs. Your messages go only to your chosen Matrix homeserver.
- **Keywords (≤ 100 chars):**
  > matrix,chat,messaging,encrypted,e2ee,stickers,privacy,messenger,synapse,federated

## 3. Age Rating & Export Compliance
- **Age Rating:** Complete Apple's User-Generated Content questionnaire (Matrix is a federated messaging protocol; users choose their own homeserver and rooms; Halo includes user-ignore, room-leave, and content-reporting controls). **Review access:** server, account and sample rooms per `infra/review/README.md`.
- **Export Compliance (`V-LEGAL`):** Uses standard HTTPS/TLS and Matrix E2EE (`matrix-rust-sdk` Olm/Megolm) + iOS `CryptoKit` AES-256-GCM for local field encryption. Complete Apple's encryption compliance questionnaire and legal review (D38) before external TestFlight.

## 4. Privacy Data Flows & Nutrition Labels

### 4.1 Data Flow Inventory

**Stored locally on device only (never transmitted unless the user explicitly exports or opts in):**
- Message search index (`search-index.sqlite`, iOS `complete` file protection, excluded from backups; encrypted holding file while locked). Searching sends no query over the network; displaying a hit may verify the event ID against the user's homeserver to detect redactions.
- Local read intents, message reminders (sender and text encrypted), scheduled messages (text encrypted), voice message transcripts (made on the device, text encrypted, at most 30 days), notification delivery records, read-state auditor findings (`halo.sqlite`), and redacted MetricKit payloads (leave the device only inside a user-initiated diagnostics export).
- Siri & Spotlight chat index (off by default): when enabled, writes names and room IDs of up to 100 joined chats to the App Group and Spotlight (no message text, previews, or avatars); cleared when disabled or on sign-out, and hidden when App Lock is enabled.
- Today widget: a copy in the App Group of how many to-dos and reminders are due and when (no text); with "To-dos in widgets" on (off by default) also the text of up to eight to-dos, unreadable while the device is locked; the text is deleted when the setting is turned off, App Lock is turned on or the person signs out
- Notification photos: small copies (at most 96 pixels, 32 KB each, 100 per account) of the profile photos of people in direct chats and of people seen in open chats, in the App Group, so a notification can show who wrote. File names are digests, without Matrix IDs; readable after the first unlock, excluded from backups. The notification extension only reads them and downloads nothing. Deleted on sign-out and when App Lock is turned on; with App Lock on none are written and notifications show no name or photo. The sender's name, photo and message are handed to iOS only to draw that notification, not donated to Siri.

**Transmitted through Matrix infrastructure (user's chosen homeserver, push gateway, APNs):**
- **End-to-end encrypted rooms:** messages, media, optional `m.location` / `m.audio` (temporary voice recording deleted after send), LifeShare cards, Halo Cards, and Halo Coin events are encrypted for room members' devices.
- **Unencrypted Matrix surfaces (visible to the homeserver operator):** messages/media in unencrypted rooms, MSC2545 image packs and sticker media, room state events, `one.mbm.halo.*` account data (e.g., sticker preferences), read receipts (public to room members or private to own devices), and typing notices (toggleable in Settings).
- **Scheduled messages (only when the user schedules one, and only on homeservers that offer it):** the message goes to the homeserver at once, encrypted in encrypted rooms; the operator learns the room and the planned time.
- **Link previews (off by default; separate opt-in for encrypted chats):** when enabled, requests `GET /_matrix/client/v1/media/preview_url` from the user's homeserver. The homeserver operator learns the previewed URL (including in encrypted chats if opted in); the target website sees only the homeserver, never the user's device IP.
- **Push notifications:** Synapse → Sygnal push gateway → Apple APNs carries routing metadata only (`room_id`, `event_id`, and server counts stripped by Halo's pushkin); no message plaintext.

**Transmitted to third parties:**
- **KLIPY (`api.klipy.com`, `static*.klipy.com`) — only when GIF/sticker search is used (or when a recipient with media previews enabled loads a KLIPY link):** receives search text (`q`), region (`locale`), a random per-install UUID (`customer_id`, `halo.klipy.customerID` — never a Matrix user ID or access token, enforced at `KlipyClient`), share events (`registerShare`), and the device's IP address on direct API/CDN requests. The sent chat message containing the KLIPY URL remains E2EE inside encrypted rooms.
- **Dormant Sentry crates (zero transmission):** Halo ships a custom build of `matrix-rust-sdk` (`ios/SDKVERSION.md`) compiled with upstream's `sentry` feature, so dormant `sentry` crates are linked into `MatrixSDKFFI.xcframework`. Halo passes `sentry_config = nil` at startup and never initializes Sentry or transmits crash/telemetry data.
- **No analytics, advertising, or third-party crash SDKs.** Halo never transmits data to bots or AI services automatically.

### 4.2 App Store Nutrition Label Declarations
- **Tracking:** None (`NSPrivacyTracking = false`, `NSPrivacyTrackingDomains = []` in all four `PrivacyInfo.xcprivacy` manifests).
- **Analytics / Advertising:** Data Not Collected.
- **Data Linked to You (Matrix):** Only content the user voluntarily transmits to their chosen Matrix homeserver (User ID, messages, media, optional location/voice messages when sent). Final questionnaire review tracked under `V-LEGAL` in [SHIP_CHECKLIST.md](SHIP_CHECKLIST.md).
- **Health & Fitness (LifeShare, `NSPrivacyCollectedDataTypeHealth` + `NSPrivacyCollectedDataTypeFitness`):** declared in `ios/App/Resources/PrivacyInfo.xcprivacy` as *Data Linked to You*, purpose **App Functionality**, not used for tracking. Reading HealthKit never auto-shares; only summaries the user explicitly shares (or explicitly opts in per chat/signal for future summaries) leave the device as chat messages to their homeserver (readable by the server operator in unencrypted chats). Clinical health records are not requested.
- **KLIPY search (open declaration decision — `GA-26` / `M22-3`):** not yet declared in `PrivacyInfo.xcprivacy`; before submission, confirm with legal review whether KLIPY search queries, region, per-install `customer_id`, and device IP require a *Search History* / *Identifiers* App Store label (tracked in [SHIP_CHECKLIST.md](SHIP_CHECKLIST.md)).
- **App Review Note (dormant Sentry crates):**
  > Halo links `MatrixSDKFFI.xcframework` (built from `matrix-rust-sdk` with upstream's `sentry` feature; see `ios/SDKVERSION.md`), which includes dormant `sentry` crates. Halo passes `sentry_config = nil` at startup and never initializes Sentry or transmits any data to Sentry.

## 5. Screenshot Matrix (ROADMAP M22-8)
Generate in Light & Dark modes on **6.9"** and **6.3"** iPhone displays (and 13" iPad if publishing iPad screenshots):
1. Chats list with unread badges and clean Liquid Glass header
2. Conversation timeline with photos, reactions, and pinned message pill
3. Custom sticker library & expression panel
4. Full-screen photo viewer / Global Media Gallery
5. Settings & E2EE verification status
