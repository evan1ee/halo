# Encrypted attachments on Halo Web

**Status: approved and implemented.** Level 3 in [FEATURE_WORKFLOW.md](../development/FEATURE_WORKFLOW.md). The decision is
recorded as ADR-0035 in [ARCHITECTURE_RATIONALE.md](../ARCHITECTURE_RATIONALE.md).

## Problem

Before this change, `sendMediaFile` uploads the file as it is, with its name and type, even in encrypted rooms. The message event is encrypted, but
the homeserver holds the readable file. In the other direction, attachments sent by iOS or any other client in an encrypted room
use `content.file`, which the web never reads, so they appear as a line of text.

iOS is not affected: the Rust SDK encrypts attachments itself.

## Goals

1. In an encrypted room, the server never receives a readable file, its name or its type.
2. When Halo can't be sure, it doesn't send. There is no fallback to an unencrypted upload.
3. Attachments open in both directions between web, iOS and other Matrix clients.
4. A file from another person can't run code in Halo's origin.

**Not included:** sending thumbnails or dimensions, removing location data from photos, upload progress, streaming, encrypting
Halo's own IndexedDB data. See "Follow-ups".

## Decision

### Encryption engine
Use `Attachment` and `EncryptedAttachment` from `@matrix-org/matrix-sdk-crypto-wasm`, the engine matrix-js-sdk already loads.

Tested with the installed version 18.9.2 in Node:

| Check | Result |
|---|---|
| Output | Matrix `v2`: AES-256-CTR, SHA-256 of the ciphertext |
| Decrypted independently with WebCrypto | Same bytes |
| One changed byte, missing hash, or `v1` | Rejected |
| 50 MB | about 1.2 s to encrypt, 1.1 s to decrypt; process memory about 460 MB |

It must be a direct dependency, pinned to the exact version matrix-js-sdk resolves. A second copy would be a second,
uninitialised WASM module; a test checks that only one version is installed.

### Sending
`web/src/matrix/attachments.ts` holds the logic; `web/src/stores/outgoingAttachments.ts` queues files and keeps failed ones for Retry.

1. Check the size: 50 MB at most, as on iOS, or the server's own limit if lower.
2. Decide whether the room is encrypted: yes if the room has an encryption state event **or** the crypto engine says so (the same
   rule matrix-js-sdk uses for events). An unknown room or a failed check is an error, not "no".
3. **Encrypted room:** if crypto isn't ready, stop with an error before any upload. Otherwise encrypt, then upload the ciphertext as
   `application/octet-stream` with `includeFilename: false` and no name. Send `file: { ...encryptionInfo, url }` with `info`, `body`
   and `filename`, and no top-level `url`.
4. **Unencrypted room:** upload as today, but check the room again before sending the event. If encryption was turned on
   meanwhile, stop. The upload can't be recalled, but its address isn't shared.

5. **Retry** continues where it stopped. An uploaded file isn't uploaded again, and an unsent message keeps its transaction ID, so the
   server can't record it twice.

The key exists only in memory and inside the encrypted event. It is never logged, stored by Halo or put in a URL.

### Receiving
`attachments.ts` parses and decrypts; `web/src/matrix/mediaCache.ts` downloads, picks the type and caches.

1. The timeline item gets one `media` value in place of `mediaUrl`:
   `{ kind: 'plain', url } | { kind: 'encrypted', file } | { kind: 'invalid' }`.
2. A strict parser accepts `content.file` only with an `mxc://` URL, `v2`, `A256CTR`, a key, an IV and a SHA-256 hash. If `file` is present but
   malformed, the result is `invalid`; it never falls back to `url`.
3. Halo downloads the ciphertext, checks the hash and decrypts. On any failure it shows nothing of the file.
4. Files over 50 MB, encrypted or not, are not loaded automatically; the person presses a button first. The sender's stated size is only a hint,
   so the received length is checked too.

### Showing files safely
Blob URLs share Halo's origin, which holds the access token, and the file type is chosen by the sender. This applies to
unencrypted media today as well, so both paths use the same rule:

- The blob gets the stated type only if it is on a short list of image, audio and video types. Everything else, including HTML and SVG,
  becomes `application/octet-stream` and is offered as a download.
- Until a file is ready, there is no link (today it is `href="#"`).

### Cache
Decrypted files are cached in memory as blob URLs. The cache key covers the URL, key, IV and hash, so an event that reuses another
file's address never gets its decrypted copy. The cache is bounded by total bytes, never revokes a URL on screen, and is
cleared on sign-out. A download that finishes after sign-out is discarded.

## What people see

| State | Shown |
|---|---|
| Encrypting or uploading | "Sending…" with the file name, visibly unconfirmed; it stays tied to the room it was sent from |
| Encryption not ready | "Encryption isn't ready, so this file wasn't sent." with Retry |
| Too large | The limit, before anything is uploaded |
| Upload or send failed | An error with Retry (today failures are silent) |
| Can't download | "This file couldn't be loaded." with Retry |
| Over 50 MB | "Large file" with its stated size and "Load file" |
| Can't verify or decrypt | "This file couldn't be decrypted." and no preview or download |

## Risks

- **The server still learns** the ciphertext's size, the upload time and who uploaded it. This is inherent to Matrix.
- **Memory:** a 50 MB file is held several times over while it is processed. Files are handled one at a time. A low-memory phone browser may
  still fail; that shows as an error, not an unencrypted send.
- **The interface may freeze** for about a second at 50 MB, as the engine runs on the main thread. A worker is a follow-up.
- **Files already sent** stay readable on the homeserver. Code can't fix this: see the open question below.

## Rejected

- **Our own WebCrypto version:** little code, but we would own key handling and validation the audited engine already does.
- **`matrix-encrypt-attachment`:** another dependency for something already in the bundle.
- **Disabling attachments in encrypted rooms:** safe, but it doesn't fix receiving. It is the right stopgap if this work is delayed.

## Tests

- **Unit, with the real engine:** round trip; a fixed vector produced by another implementation; rejection of a changed byte, a missing hash
  and `v1`; malformed `file` next to a valid `url`; the safe type list, including HTML and SVG.
- **Unit, with a fake client:** in an encrypted room the upload body differs from the file, and the name and type are absent; crypto not ready,
  unknown room and failed check all upload nothing; encryption turned on mid-upload sends no event.
- **Cache:** same address with a different key misses; sign-out clears; a late download is discarded.
- **Live, against local Synapse:** web to web, plus iOS to web and web to iOS by hand. Download the raw upload and confirm it isn't readable.

## Stages

1. **Done:** sending, with its errors and Retry.
2. **Done:** receiving: decryption, the parser, the type list, the `media` value and the cache.
3. **Done:** checks with Halo iOS (iOS 27 simulator, local Synapse, 2026-12-24). A picture, a video and a text file opened in both
   directions. The text files and the video from iOS arrived byte for byte; iOS re-encodes photos before sending.

## Follow-ups

- Remove location data from photos on web. iOS does this by re-encoding; the web sends the original.
- Thumbnails and dimensions when sending; `thumbnail_file` when receiving; a worker for encryption.

## Open question

Has Halo Web been used in encrypted rooms with real files? If so, those files should be removed on the homeserver by an
administrator; deleting the message may not delete the file.
