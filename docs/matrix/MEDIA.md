# Media Handling

## 1. Download and display
- Sources come from timeline items as upstream `MediaSource` (encrypted or plain) — mapped to an opaque `MediaRef` in the domain.
- Thumbnails: `Client.get_media_thumbnail(source, width, height)`; full content: `get_media_content(source)`; large files: `get_media_file(...)` → temporary file **[VERIFIED F-FFI-4 method names; exact parameters at M1]**.
- The SDK's media store caches downloaded media **[ASSUMPTION V-MEDIA-1: cache policy configurable via `set_media_retention_policy` (method exists, F-FFI-4)]**.
- Decoding: ImageIO (`CGImageSource`) off the main thread, downsampled to the display size; animated WebP/GIF/APNG via `CGAnimateImageAtURLWithBlock` / frame extraction **[ASSUMPTION V-APPLE-1: ImageIO decodes animated GIF, APNG and WebP on iOS 26]**.
- Memory: see §In-memory caches below.
- **Status (2026-11-27, M19-1 & M19-5):** built. `ImagePipeline` decodes and downsamples off the main thread via ImageIO (from `Data` or directly from file URLs) into a 64 MB cost-capped `NSCache` evicted on memory warnings; full-size viewer photos, file/video opens, drag-out and gallery exports stream via `MediaPort.file` (`get_media_file`, `useCache: true`), and own photos upload a 600 px thumbnail served from the SDK's encrypted media store across restarts without a network request. Open: 100 MB video memory measurement on a physical iPhone 📱.

## 1a. In-memory caches (D136)
Three layers, each holding what the one below can rebuild. Nothing in them is a source of truth (AGENTS §4.1).

| Layer | Holds | Limit | Cleared by |
|---|---|---|---|
| SDK media store (disk, encrypted) | downloaded media, per the retention policy | retention policy | Settings → Storage → Clear cache (`StorageCoordinator`), the retention policy |
| `MediaLoader` (per app run, one for the signed-in account) | encoded bytes (JPEG/PNG/…), key = reference + size; the only encoded-bytes cache | 48 MB LRU | memory warning, sign-out and account reset (`resetAccountState`), the chat list going idle, Clear cache |
| `ImagePipeline` (`NSCache`) | decoded `UIImage`s at the size a view asked for | 64 MB cost | the system under memory pressure, Clear cache |

Ceiling in memory: 48 + 64 = 112 MB. Views read the middle layer without waiting (`MediaLoader.cachedThumbnail` / `cachedContentData`) so a picture paints on its first frame: the chat list's row avatars at 96 px, the timeline's photos at the size and in the order `TimelineMediaModel.thumbnail(for:)` loads them. A reference with no entry at that size loads the usual way. `MediaLoader.alias(_:as:)` copies the entries of a sent photo's local-echo reference to the server's reference. A download that started before a clear is neither stored nor shared after it (an epoch moved on by each clear), so another account's picture can't paint after sign-out. The search results keep a small dictionary of their own thumbnails (256 entries, cleared when the search closes); it is not folded in because it loads at sizes no other screen uses.

## 2. Upload
- Images: `Timeline.send_image(...)` with progress (`MediaUploadProgress`) **[VERIFIED F-FFI-8, F-FFI-22]**; strip location EXIF by default; convert HEIC → JPEG for compatibility **[DECISION D56]**; max dimension 4096 px, quality 0.85.
- Sticker pack images: `Client.upload_media(mime, data)` → `mxc://` (F-FFI-4), then written into the pack state event.

## 3. Privacy
- E2EE rooms: media is encrypted by the SDK (attachment keys in the event).
- **Image-pack media is not encrypted** **[VERIFIED F-SPEC-3]** → the warning in [../features/STICKERS.md](../features/STICKERS.md).
- URL previews: the homeserver fetches the page and answers with OpenGraph JSON; Halo asks only after the person turns on Settings → Link previews, and for an encrypted chat only after a second switch, both off by default **[DECISION D57, D148]** (built, M20-17). `MatrixLinkPreviewPort` calls `Client.getUrlPreview(url:, ts: nil)`, which sends the authenticated `GET /_matrix/client/v1/media/preview_url` **[VERIFIED: the dev Synapse's log shows `GET /_matrix/client/v1/media/preview_url` with user agent matrix-rust-sdk, `LinkPreviewContractTests`]**; the SDK retries a 502 (a page that answers 404) with a back-off of a minute or more, so a failing preview can take minutes to give up. The preview's picture is the homeserver's own `mxc://` copy, loaded like any thumbnail (`MediaLoader.thumbnail`, 192 px); an `og:image` that isn't `mxc://` is ignored, so the device never contacts the page's site. The homeserver sees the link (and in an encrypted chat that is the one thing it learns about the message), which the Settings footer says. Answers are cached per address in memory only (`LinkPreviewCoordinator`: 200 entries, an answer with nothing to show is kept, a failure waits 60 s) and dropped on sign-out, Clear cache and memory warnings; nothing is written to disk.

## 4. Storage limits
Settings → Storage shows the SDK store sizes (`get_store_sizes` F-FFI-14) with "Clear cache" (*today file sizes and Halo's own caches only*, ROADMAP M20-13).
