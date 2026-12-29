# Halo — Architecture Rationale (Non-Obvious Decisions)

Preserves only the *why* and rejected alternatives that cannot be inferred from code, tests, or CI.

## ADR-0024 — Halo-Owned FTS5 Search Index (`search-index.sqlite`)
1. **Decision:** Maintain a derived GRDB/SQLite FTS5 index (`SearchIndexStore`) populated by a dedicated history client; disable and delete the SDK's Tantivy index.
2. **Reason:** On 1,000 rooms, the SDK's Tantivy index slowed first sync ~3.5× (`42.1 s` vs `11.8 s`), catch-up 13–20×, burned 25 s CPU/idle minute, and lacked CJK substring search and filters; `runSearchBackfill` cannot be tuned independently.
3. **Rejected:** Tuning the SDK Tantivy index (benchmarks unchanged), server-side search (cannot read E2EE rooms), SQLCipher (extra SQLite/licence).
4. **Consequence of changing:** Re-enabling the SDK index reintroduces the 3.5× sync/CPU regression; reading history inside the app's main client leaks ~20–25 KB per timeline into uncollected SDK caches.

## ADR-0025 — Composer Stays Inside `FeatureTimeline`
1. **Decision:** Keep the composer in `FeatureTimeline` and retire `FeatureComposer`.
2. **Reason:** Drafts, mentions, replies, edits, and keyboard/panel inset transitions are tightly coupled to `TimelineCoordinator` and timeline scroll state.
3. **Rejected:** Extracting a separate `FeatureComposer` module (feature modules cannot import each other, forcing boilerplate indirection through `HaloApplication`).
4. **Consequence of changing:** Re-extracting `FeatureComposer` adds cross-module glue without user benefit and splits tightly coupled state; split `TimelineViewModel` into child models inside `FeatureTimeline` instead.

## ADR-0027 — Bindings-Only Patched Matrix Rust SDK (`ios/SDKVERSION.md`)
1. **Decision:** Patch `bindings/matrix-sdk-ffi` only (`TimelineFilter::IncludeCustom` and `Timeline::send_raw_queued`) while keeping all upstream Rust SDK crates unmodified.
2. **Reason:** `matrix-sdk` and `matrix-sdk-ui` already support custom timeline filters and queued raw sends, but upstream FFI drops custom types and bypasses the send queue.
3. **Rejected:** Waiting for upstream PRs (no ETA), writing a Halo-owned FFI crate (months of maintenance), sending IMP updates as `m.notice` (pollutes unreads, room previews, and other clients).
4. **Consequence of changing:** Dropping the patch without upstream equivalents breaks silent IMP updates, custom LifeShare/Coin timelines, and queued custom sends; modifying crates below `matrix-sdk-ffi` forks audited crypto/sync code.

## ADR-0028 — Interactive Message Protocol (IMP v1)
1. **Decision:** Use standard `m.room.message`/`m.text` roots carrying `one.mbm.halo.interactive` plus silent `one.mbm.halo.interactive.update` events linked by `m.reference`, reduced deterministically by `(origin_server_ts, event_id)` and `op_id`.
2. **Reason:** `m.text` roots degrade cleanly in every Matrix client; custom update types stay silent (no unread/preview/push noise); `m.reference` stays cleartext in E2EE rooms so server relations work.
3. **Rejected:** Custom msgtypes for roots (dropped by Element X), `m.replace` edits (sender-only, loses concurrent updates), room state (needs elevated power levels), CRDT/backend service.
4. **Consequence of changing:** Switching roots away from `m.text` makes them invisible in Element X; switching updates to `m.notice` causes every interaction to trigger unreads and previews.
5. **Event origin (2026-12-25):** Cards, lists, ledgers and wheels count an event only from a sender the device can tell. Every event has one of three origins, judged when it is read: *proven* (encrypted on a device its sender's identity has signed, and that identity has no change this person hasn't accepted), *clear* (sent in a room that isn't encrypted, where the homeserver's word is all there is), or *unproven* (everything else, also cleartext from before a room was encrypted). Unproven steps are dropped before `op_id` de-duplication, so a copy can't take the place of the real one; an unproven root shows its text and a line that says it can't be verified, and stays out of collections. In an encrypted room an unverified device doesn't send these kinds. Dice, effects, polls and Coin notices show no more than a message could say and are drawn as before. The optional `origin` in `docs/conformance/interactive_v1.json` and `badge_v1.json` pins the rules for both clients (absent = proven). **Rejected:** hiding unproven messages (the text may be all somebody has), storing the judgement (a device can be signed, and an identity accepted, later). **Consequence of changing:** see ADR-0032, item 6.

## ADR-0029 — LifeShare Custom `m.room.message` Msgtypes
1. **Decision:** Send immutable snapshots as `m.room.message` with `msgtype: one.mbm.halo.life.*` via `sendRawQueued` (keeping Location on `m.location`), decoupled from IMP.
2. **Reason:** Keeps standard message semantics (E2EE, previews, replies, reactions, receipts) with explicit per-signal types and revision-based immutability without coupling to IMP's reducer.
3. **Rejected:** IMP roots (couples immutable snapshots to mutable reducer), custom event types (invisible everywhere, no preview/unread), editing old messages.
4. **Consequence of changing:** Element X's default filter drops unknown msgtypes (accepted trade-off; Element Web shows `body`). If Element X visibility becomes mandatory, migrate to `m.text` + namespaced object.
5. **Event origin (2026-12-25):** A snapshot is drawn as a card, and makes older revisions "Updated", only when its origin counts (ADR-0028, item 5). Both clients read it from the original message, never from an edit.

## ADR-0030 — Halo Cards on IMP `give.card` + Derived Search Table
1. **Decision:** Implement Cards as IMP kind `give.card` where every lifecycle step is a notify-update (`m.text` + `m.reference` + `m.mentions`), indexed cross-room in `search-index.sqlite` (`card_event`).
2. **Reason:** Reuses IMP's reducer and search's existing live/history lanes; notify-updates alert the counterparty, render as readable sentences in Element, and avoid scanning every room timeline on open.
3. **Rejected:** Parallel `one.mbm.halo.card` protocol, silent updates (no notification, invisible in Element), mutable account data/room state (second source of truth).
4. **Consequence of changing:** Making steps silent breaks counterparty notifications and cross-client readability; moving the collection into account data breaks single-source-of-truth invariants.
5. **Event origin (2026-12-25):** `card_event` keeps each event's origin as it was read; whether its sender's identity changed since is asked at every read (`ProvenCardIndex`). An unproven row is read again later, because its device may be signed by then, and never replaces one that counts. Halo Web applies the same rules (ADR-0028, item 5) to its `cardIndex`.

## ADR-0031 — Multi-Account Isolation (`AccountScope`, `append: true`)
1. **Decision:** One `AccountScope`, SDK store, Keychain item, `halo.sqlite`, and pusher (`append: true`, `halo_account` tag) per account; only the active account sync-loops, with up to 3 warm clients.
2. **Reason:** Reuses SDK per-store crypto isolation, enables instant account switching without cold restores, and keeps background pushes active for inactive accounts.
3. **Rejected:** Single process-wide client swapped on switch (breaks inactive pushes and instant switching), all accounts looping concurrently (battery/memory growth).
4. **Consequence of changing:** Setting pusher `append: false` deletes other accounts' pushers on the same homeserver; sharing stores or erasers risks cross-account leaks or wiping sibling accounts on sign-out.

## ADR-0032 — Halo Coin Encrypted Timeline Chain
1. **Decision:** Represent Coin ledgers (`one.mbm.halo.coin.{config,intent,settlement,checkpoint}`) exclusively as encrypted timeline events in encrypted rooms, with authority and ordering pinned in the chain to one coordinator device (fork ⇒ frozen). Only events that were encrypted on the wire count; a Coin-typed event in cleartext is ignored, neither an entry nor a gap.
2. **Reason:** Matrix room state events are unencrypted without MSC4362 and lack state-at-event queries; encrypted timeline events protect balances/config from homeservers and carry authenticated sender-device identity.
3. **Rejected:** Room state for config (cleartext, last-writer-wins), IMP kind (LWW is too weak for ledger invariants), centralized settlement backend.
4. **Consequence of changing:** Counting cleartext events lets a homeserver write entries in anyone's name, and `takeover` is valid from any device of the issuer; moving config to Matrix room state leaks ledger parameters in cleartext to homeserver operators and breaks history-consistent authority verification; enabling MSC4268 in production strips `sender_device` on bundle-decrypted events and breaks unverified-device E2EE sends.
5. **Outbox (amended 2026-12-24):** the coordinator's sent-but-unseen entry is kept in `halo.sqlite` (`CoinOutboxStore`), not in the rebuildable search index: clearing or rebuilding the index made the device forget it, and a second entry at the same position freezes the ledger. Unable to tell whether there is an entry, the store throws and nothing is sent.
6. **Proven sender (amended 2026-12-24):** An event counts only if a device signed by its sender's cryptographic identity sent it, and that identity has no change this person hasn't accepted. Otherwise it is *unproven*: it moves nothing, starts no ledger, and an entry that would come next leaves the ledger `incomplete`, never frozen or degraded. The coordinator can write past it by hand. An event whose key belongs to somebody else than its sender is ignored like cleartext. An unverified device sends no Coin event. **Reason:** Encryption alone says that somebody had the room key, not who. **Rejected:** asking members to verify each other in person (nobody would), trusting a changed identity on first sight, forgetting a change when the old identity returns (a server can swap both ways). **Consequence of changing:** whoever can add a device or an identity to an account decides who coordinates its ledgers.

## ADR-0033 — Halo Badge: Encrypted Records + Power-Level Anchors
1. **Decision:** Badge definitions, awards and revocations are `one.mbm.halo.badge.*` timeline events (encrypted in E2EE rooms), each paired with a write-once cleartext `one.mbm.halo.badge.anchor` state event (`{v, event_id, salted hash}`); recipient responses need no anchor. Swift prefix `HaloBadge` (bare `Badge*` is the app-icon count). Full design: [docs/badge/DESIGN.md](badge/DESIGN.md).
2. **Reason:** Custom timeline types carry no authorization and the SDK has no state-at-event; homeservers enforce power levels on state sends, so an anchor proves admin authority at send time without leaking names, recipients or messages, and survives later demotion.
3. **Rejected:** IMP kind (no authority, makes Badge a Card variant), Coin coordinator chain (authority must follow room admins), full room state (cleartext in E2EE rooms), checking current power levels (demotion erases history), `/context` per event (one HTTP per event, same trust).
4. **Consequence of changing:** Dropping anchors lets any member forge awards; moving content into state leaks recognition messages to homeservers; any member's client can still decrypt messages (UI-only privacy, accepted for v1).
5. **Event origin (2026-12-25):** An anchor proves that its sender had the power level, not that the record it names came from them: in an encrypted room definitions, awards, revocations and responses also need an origin that counts (ADR-0028, item 5). An unproven record is listed as a problem and changes nothing; an unproven response leaves the award pending, and the first response that counts wins.

## ADR-0034 — Halo Effects Cross-Platform Convergence (Shared Schema 5 + Native Renderers)
1. **Decision:** Converge iOS (`evan1ee/halo-emoji`) and Web (`web/`) strictly on Schema 5 recipes and the 34 official v1.0 effects (no legacy Schema v4 or archive retention during pre-release development), sharing the canonical capability registry (`platforms/web.json`) and portable deterministic core/conformance vectors while keeping separate native rendering backends (Metal/AVFoundation/CoreHaptics on iOS; Canvas 2D/Web Audio/Vibration on Web) behind a fail-closed capability gate. Full ADR: [docs/effects/ADR-0034-effects-convergence.md](effects/ADR-0034-effects-convergence.md).
2. **Reason:** Independent engines already drifted by 32 of 34 v1.0 effects and diverged on ADR-0031 `variation` and ADR-0013 `recipe`, while a shared WASM/WebGPU runtime would compromise iOS Metal/CoreHaptics fidelity and bloat Web's bundle atop its 7.8 MB Matrix crypto WASM; because Halo is pre-release, carrying legacy v4/archive compatibility adds dead weight with no production users to preserve.
3. **Rejected:** Shared cross-platform graphics runtime (WASM/unified GPU), independent iOS and Web engines, retaining legacy Schema v4 / `HaloFXArchive` / 119-effect imperative Web archive.
4. **Consequence of changing:** Dropping the fail-closed capability gate causes Metal-only or newer recipes to silently half-play; reintroducing legacy archive compatibility bloats both `EffectCatalog` (215 → 34) and Web's migration path.

## ADR-0035 — Encrypted Attachments on Halo Web
1. **Decision:** In encrypted rooms, Halo Web encrypts files on the device with `Attachment` from `@matrix-org/matrix-sdk-crypto-wasm`, pinned to the version matrix-js-sdk resolves, and uploads only ciphertext without the name or type. When encryption can't be confirmed, nothing is uploaded. Received files are verified and decrypted in memory; only known image, audio and video types are shown, everything else is a download. Full design: [docs/security/WEB_ENCRYPTED_ATTACHMENTS.md](security/WEB_ENCRYPTED_ATTACHMENTS.md).
2. **Reason:** matrix-js-sdk encrypts events, not files, so the homeserver held readable copies. Blob URLs share the origin that holds the access token, and the sender chooses the type.
3. **Rejected:** Our own WebCrypto version (key handling the audited engine already does), `matrix-encrypt-attachment` (another dependency for something in the bundle), falling back to an unencrypted upload.
4. **Consequence of changing:** A second copy of the engine is a separate, uninitialised module; falling back to `url` when `file` is malformed shows unverified files; showing HTML or SVG lets a sender run script in Halo's origin.

## ADR-0036 — Recovery Key on Halo Web
1. **Decision:** The recovery key, or the passphrase it was made from, unlocks the account's secret storage. From there Halo Web verifies the browser and restores the message backup. Recovery only reads secret storage; the key is held in memory for one attempt. Full design: [docs/security/WEB_RECOVERY_KEY.md](security/WEB_RECOVERY_KEY.md).
2. **Reason:** The key opens secret storage, not the backup, so passing it to the backup could never work. Halo iOS verifies the device with the same key.
3. **Rejected:** Decoding the key and using it on the backup (tested, doesn't match), restoring without verifying, a fallback for accounts without secret storage.
4. **Consequence of changing:** Calling `bootstrapCrossSigning` without checking that every signing secret is stored under this key makes the SDK create a new identity and overwrite secret storage.

## ADR-0037 — Points Ledgers on Halo Web
1. **Decision:** Halo Web reads a ledger's events from the server by relation, judges them with the iOS rules, and shows balances or writes entries only when the result allows it. Both reducers are checked against `docs/coin/conformance/coin_reducer_v1.json`, which iOS writes. Full design: [docs/coin/WEB_LEDGER.md](coin/WEB_LEDGER.md).
2. **Reason:** The web judged only the loaded messages and ignored entries it couldn't read, so an old balance looked confirmed and a second ledger could be created or the first one forked.
3. **Rejected:** Patching the old reducer alone (it never received the missing entries), paging through the room's whole history, a WebAssembly build of the Swift reducer.
4. **Consequence of changing:** Counting cleartext events, unproven ones (ADR-0032) or the unauthenticated `device_id` lets the homeserver write entries; changing rules on one platform makes two people see different balances.

## ADR-0038 — Read Receipts on Halo Web Are an Outbox
1. **Decision:** Halo Web stores a read position first, sends it as an unthreaded receipt until the server takes it, also after a reload, and calls it confirmed only after the next sync response. Rules: [docs/matrix/UNREAD_STATE.md](matrix/UNREAD_STATE.md), section 6.
2. **Reason:** A failed receipt was ignored and still marked confirmed, so the room stayed unread on the person's other devices and nothing sent it again. The receipt was also limited to the main timeline, so thread messages stayed counted.
3. **Rejected:** Undoing the local position when sending fails (the person did read it), confirming on the server's answer alone (the counts are still old, so the room flashes unread), a service worker for background sending (iOS doesn't promise that either).
4. **Consequence of changing:** Confirming early turns the policy's `INTENT_STALE` rule into false unread rooms; threaded receipts bring back unread counts that opening the room can't clear.

## ADR-0039 — Identity Setup on Halo Web
1. **Decision:** Halo Web creates an account's identity, message backup and recovery key only when the server says the account has none of the three, or completes an identity this browser already holds. The key is shown and saved before anything changes. Full design: [docs/security/WEB_IDENTITY_SETUP.md](security/WEB_IDENTITY_SETUP.md).
2. **Reason:** An account used only on the web never had a verified device, so features that need a proven sender, such as Coin, were closed to it.
3. **Rejected:** Creating first and showing the key afterwards as iOS does (closing the tab loses the key), resetting an identity on the web (left for a separate change), trusting the SDK's own view of the account.
4. **Consequence of changing:** The SDK's local state also contains identities that were never published. Deciding from it either shows a false "Verified" or skips publishing; treating a failed request as "none" replaces a real identity.

## ADR-0040 — Reminders Are Local, and Scheduled in One Place
1. **Decision:** "Remind me" about a message is an intent of this device, kept in `halo.sqlite` with the sender and text encrypted. Reminders of due to-dos and expiring cards are derived from the search index and never stored. One `ReminderScheduler` for the process schedules all of them, the soonest 60 first. The Today page stores nothing.
2. **Reason:** iOS keeps 64 pending notifications per app and silently drops the rest, so features and accounts that schedule on their own push each other out. A to-do's truth is its list in the chat.
3. **Rejected:** Syncing reminders through account data (the homeserver would learn which messages matter to the person, and every device would ring), a stricter `due` rule (older clients would read the same list differently: a day that doesn't exist, such as 2027-02-31, stays valid on the wire and is ignored when shown or scheduled).
4. **Consequence of changing:** A reminder identifier's prefix or account part is how a later version finds what an earlier one scheduled; changing it leaves notifications nobody can take back. A to-do finished elsewhere while Halo is closed can still ring.

## ADR-0041 — A Chat's Dashboard Is Derived, and Polls Are Read From the Timeline
1. **Decision:** The Dashboard tab and the pill over a chat read one `RoomDashboardModel`: lists, expenses and cards from the search index, badges from their service, media from the gallery, polls from a second SDK timeline that shows only poll questions. It stores nothing, sends nothing and adds no event.
2. **Reason:** Every one of these already has its truth in the chat's events. The SDK counts votes and ends on their poll whatever the timeline's filter leaves out, so a poll's state needs no rules of Halo's own.
3. **Rejected:** Indexing polls (a second place that decides when a poll has ended, and a re-index of every chat), a dashboard event or account data (a copy that goes stale), reading further back when a chat opens (the pages land in the open chat's timeline too).
4. **Consequence of changing:** A poll older than the loaded history is missing from the pill until the tab has looked further back; the tab says so and offers to look on.

## ADR-0042 — Scheduled Messages Wait on the Homeserver
1. **Decision:** Halo hands a scheduled message to the homeserver as a delayed event (MSC4140), encrypted at that moment, and keeps an encrypted row in `halo.sqlite` until the message is found in its chat. Where the server doesn't offer delayed events the feature isn't shown. Signing out cancels what waits. Full design: [docs/matrix/SCHEDULED_SEND.md](matrix/SCHEDULED_SEND.md).
2. **Reason:** iOS doesn't run an app at a chosen time, so only the server can send while the phone is off. The server answers 404 for a delayed event it sent, dropped or cancelled, so only the message in the chat proves that it was sent.
3. **Rejected:** A queue on the phone or background refresh (late or never), a Halo service that wakes the phone (it would learn everybody's plans), scheduling again after an unclear answer (sends twice), an exception for scheduled messages in `ReadStatePolicy` (other clients would still show the chat as read).
4. **Consequence of changing:** Taking a missing entry for sent hides messages that were dropped. Without marking the chat unread, rule E1b turns messages that came before the scheduled one into read ones.

## ADR-0043 — Voice Transcripts Are Made on Each Device and Never Sent
1. **Decision:** Every device transcribes the voice messages it shows, sent and received, with Apple's on-device `SpeechTranscriber`. The words are kept encrypted in `halo.sqlite` (`voice_transcript`), go when the message is deleted, the chat is left, the setting is turned off or the account signs out, and are made again after 30 days. The bubble labels them as a transcript.
2. **Reason:** A transcript can be wrong, so it must not travel in the sender's name, and the audio must not leave the device. A model doesn't say which language it heard: up to three of the person's languages are tried, installed ones first, and words below 0.6 confidence are not shown (measured: 0.98 for the right language, at most 0.49 for a wrong one).
3. **Rejected:** Sending the transcript with the message (a new field, and mistakes go out before anybody checks them), `SFSpeechRecognizer` (may use Apple's servers and asks for permission), asking the server whether each transcribed message still exists (tells it which ones matter, a request each).
4. **Consequence of changing:** Lowering the confidence floor shows invented words for languages the person hasn't set. A message deleted in a part of a chat this device never syncs keeps its transcript until the 30 days are over, so a longer retention keeps it longer. The simulator has no speech models: `-halo.debug.transcript` scripts one in Debug builds.

## ADR-0044 — Translations Are Made on the Device, on Request, and Not Kept
1. **Decision:** "Translate" in a message's menu shows a translation under the original words, for text and for voice transcripts, into the person's first iOS language. Apple's on-device Translation framework makes it. It is kept in memory with the chat's screen and is never sent or stored.
2. **Reason:** The text of an encrypted chat must not go to a translation service. A translation can be wrong, so the original always stays visible and the translation is labelled. Not storing it means there is nothing more to delete when a message is.
3. **Rejected:** A server or cloud translator (reads the messages); translating everything automatically (work and download prompts nobody asked for); Apple's translation sheet (`translationPresentation`), which covers the chat.
4. **Consequence of changing:** Storing translations needs what transcripts have (ADR-0043): encryption, and removal with the message. Only a view can ask for a language download, hence `TranslationDownloadModifier`. The simulator can't translate: `-halo.debug.translation` scripts one in Debug builds.

## ADR-0045 — The Today Widget Reads a Copy in Two Parts
1. **Decision:** The app writes what is due for the active account to two files in the App Group. The *record* holds only days, times and the `AccountHash`, readable after the first unlock. The *titles* hold the words of the first eight to-dos, only with "To-dos in widgets" on (default off) and App Lock off, with `complete` file protection. A random revision ties them together; titles of another revision aren't shown. Of a message reminder only its time is stored.
2. **Reason:** A widget runs without the app and can't authenticate. To-do words come from encrypted chats and are kept in an index that can't be read while the phone is locked; their copy must not be easier to read than the original. Counts are what the icon badge tells anyway.
3. **Rejected:** Opening the search index from the widget (its writer and its schema would have to fit a second process), one file for both (the counts would be missing on the Lock Screen, or the words readable there), a digest instead of a random revision (short to-dos can be guessed from it), ticking a to-do in the widget (it would send a Matrix event without being able to show honestly whether it was sent), every account's to-dos (a tap opens the active account's Today page).
4. **Consequence of changing:** Publishing while the to-dos or reminders aren't read yet turns "unknown" into "nothing due". iOS keeps its own pictures of a widget, prepared up to a week ahead: `privacySensitive` lets the person hide them on a locked phone, but Halo can't encrypt them, so the widget must be reloaded whenever titles are deleted.

## ADR-0046 — Search Reads Transcripts from Their Encrypted Store, Not from the Index
1. **Decision:** Message search finds a voice message by the words of its transcript (ADR-0043). `SpokenWords` decrypts the transcripts when somebody searches, matches them in memory with the index's tokeniser and gives the index the messages that match; the index applies the filters, the order and the paging. Words that aren't said may be answered by the message itself ("bob pizza": Bob sent it, "pizza" is said). `search-index.sqlite` never holds what was said.
2. **Reason:** The index protects its text only with iOS file protection, and transcripts are promised to be encrypted. With one copy, everything that removes a transcript (deletion, leaving, the setting, 30 days, sign-out) also removes it from search, and rebuilding the index or an edit can't lose or overwrite the words.
3. **Rejected:** Transcript words in the index row (a second, weaker copy, a schema change and a removal path for each case above); transcribing the whole history so that everything can be found (downloads and battery for messages nobody opened).
4. **Consequence of changing:** Only voice messages this device has transcribed, at most 30 days ago, and that the index knows are found. Keeping transcripts much longer makes the first search read more rows (1,000 transcripts of 60 words: 0.2 s in a Debug build in the simulator); measure before raising the retention.

## ADR-0047 — A Signed-in Device Adds Another With a QR Code
1. **Decision:** A new device signs in by QR code (MSC4108): either device shows the code and the other scans it, the person carries two digits between them, and approves on the server's own page. The session is stored only once the encryption keys have arrived; anything less signs the device out and erases its store. The approval page must be HTTPS on an origin the server's OAuth metadata names. Full design: [docs/security/QR_SIGN_IN.md](security/QR_SIGN_IN.md).
2. **Reason:** The password and the recovery key are what people lose or type wrong when adding a device, and a verified device already holds everything the new one needs. The page's address comes from the new device, so it can't be trusted.
3. **Rejected:** Opening codes from a link or the system camera (anybody could send one), keeping a sign-in without its keys (a device that looks finished but reads nothing), offering it where the server lacks it.
4. **Consequence of changing:** Skipping the digits lets whoever photographs the code take the new device's place. The feature shows only on servers that sign in through MAS with `msc4108_enabled`; the successor MSC4388 needs an SDK upgrade.

## ADR-0048 — Message Notifications Show Their Sender, Without Telling Siri
1. **Decision:** The notification extension turns a message into an Apple communication notification (`INSendMessageIntent`, `updating(from:)`) with the sender's name and photo. The intent is never donated, and its identifiers are digests, not Matrix IDs. The app copies small photos (96 px, 32 KB, 100 per account) to the App Group; the extension only reads them. Sign-out and App Lock delete them. Invites, App Lock and any failure use the plain notification.
2. **Reason:** People recognise a face and a name faster than a line of text. The extension has little memory and time, so it must not download or decode large pictures. A donation would give iOS a lasting record of who writes to whom and what they wrote.
3. **Rejected:** Donating, even with "Chats in Siri and Spotlight" on (the setting promises names only); downloading photos in the extension; styling invites (a stranger picks their own name); the account's name as subtitle (iOS drops it in this style, so it joins the group's name).
4. **Consequence of changing:** Donating needs a new consent text and deletion of donations on sign-out and App Lock. iOS shows the second line only if the intent has a recipient, so removing the nameless one hides the group's and the account's name. Changing the content after `updating(from:)` drops the style.

## ADR-0049 — An Unreadable Message Says Why, and Offers Only What Can Help
1. **Decision:** One pure policy, `UnreadableMessagePolicy`, turns the SDK's cause and this device's encryption status into what the row says and at most one action: verify this device, or enter the recovery key. Trust failures (the sender's identity changed, the sending device can't be confirmed) are named as such and never have an action. Only the newest row of a run has the button. Rows change when the status does; the app opens its existing verification screen.
2. **Reason:** Four causes were shown as "waiting for the key", trust failures as keys not shared, and an account without a backup was told to enter a recovery key that could not help. Halo asks for no retry: against a real server, open timelines decrypt by themselves after the recovery key or an emoji comparison (`infra/test/run.sh redecryption`).
3. **Rejected:** Calling the SDK's `retryDecryption` (not needed, see above), a way to show a message refused for trust (it would weaken the trust requirement), a button on every row, deciding in the view or the adapter (the cause and the status arrive separately, and each combination has to be tested).
4. **Consequence of changing:** A cause is given when the SDK tries to decrypt and can be older than the status, so the policy must not ask a verified device to verify. If the backup was lost rather than turned off, the SDK makes a new, empty one and reports no cause: Halo can only say that the recovery key *may* help. Verifying may not bring back a message whose key was withheld; it helps with later ones.
