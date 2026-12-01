# ADR-0027: Build the SDK's FFI from source with a small Halo patch

- **Status:** Accepted (founder direction, 2026-12-01; hosting decided: a private copy of `matrix-rust-components-swift`, Q-SDK-HOST) · **Date:** 2026-12-01
- **Decision IDs:** D152 (supersedes D113; amends D44)
- **Validation:** V-SDKPATCH-1, V-SDKPATCH-2, V-SDKPATCH-3

## Context
Interactive Messages ([../interactive-message/ARCHITECTURE.md](../interactive-message/ARCHITECTURE.md)) need two things the
pinned prebuilt `MatrixRustSDK` (`26.11.17`, SDK `b93751e`) can't give Swift callers:
1. **Custom event types (and custom msgtypes) in the Timeline.** `matrix-sdk-ui` handles them (a custom msgtype becomes a
   message item, a custom event type a `MsgLikeKind::Other` item) and `TimelineBuilder::event_filter` is public, but the FFI
   (`bindings/matrix-sdk-ffi/src/room/mod.rs`) always keeps `default_event_filter`, which drops them **[VERIFIED at
   `b93751e`; live check for msgtypes in ROADMAP_NOTES M20-19]**.
2. **Queued sending of a custom event type.** `matrix-sdk`'s `RoomSendQueue::send_raw(content, event_type)` exists (local
   echo, retry, encryption, survives app kill), but the FFI only offers `Room.sendRaw`, which bypasses the queue
   **[VERIFIED at `b93751e`: `crates/matrix-sdk/src/send_queue/mod.rs`, `bindings/matrix-sdk-ffi/src/room/mod.rs`]**.

Upstream draft matrix-org/matrix-rust-sdk#7512 covers part of (1) and is unmerged; nothing covers (2). The founder decided
not to wait (2026-12-01).

## Problem
How does Halo get these two capabilities now without forking the SDK's crates or giving up the pinned, audited build?

## Considered alternatives
1. **Build the FFI from source at the pinned commit with a small patch to `bindings/matrix-sdk-ffi` only.**
2. Wait for upstream (#7512 plus a new change for queued raw sends): no date.
3. Halo-owned FFI crate over `matrix-sdk-ui` (ADR-0003 path): replaces the whole binding surface the adapter uses; months of work.
4. Stay on the prebuilt binary and send updates as `m.room.message` notices: works, but every update marks chats unread,
   becomes the room preview and shows in other clients ([../interactive-message/SDK_CAPABILITY_AUDIT.md](../interactive-message/SDK_CAPABILITY_AUDIT.md) §3.4).

## Decision
Option 1. The patch adds, in `bindings/matrix-sdk-ffi` only:
- `TimelineFilter::IncludeCustom { msgtypes: Vec<String>, event_types: Vec<String>, all_unknown_msgtypes: bool }` →
  `builder.event_filter(|e, r| default_event_filter(e, r) || listed_custom(e))`. The default filter stays in force for
  everything else (edits, redactions, reactions remain hidden).
- A queued raw send: `Timeline::send_raw_queued(event_type: String, content_json: String) -> SendHandle` over
  `RoomSendQueue::send_raw`.
- Rust unit tests for both, in the bindings crate.

No change to `matrix-sdk`, `matrix-sdk-ui`, `matrix-sdk-base`, `matrix-sdk-crypto` or any other crate. The patch lives in the
Halo repository as a reviewed `.patch` file, is re-applied at every SDK bump, and is offered upstream so the carry ends when
upstream ships an equivalent.

## Rationale
The block is a few lines in the binding layer; everything below it already works. A bindings-only patch keeps the audited
SDK crates byte-for-byte upstream, keeps the adapter's API almost identical (two new calls), and is small enough to
re-apply on each monthly bump. It also unblocks GA-31/M20-19 (unknown msgtypes) and R-21 (queued stickers) as side effects.

## Trade-offs
- Halo now builds the SDK binary itself: a Rust toolchain on the build machine, a 30–60 minute build, ~30–40 GB of build
  output, and the build's reproducibility becomes Halo's job (it was Element's).
- The XCFramework can't be committed (AGENTS §16): it is a GitHub release asset of the private repo
  `evan1ee/matrix-rust-components-swift` (Q-SDK-HOST), which every machine and CI run fetches with a token and an exact checksum.
- Each SDK bump adds steps: re-apply, rebuild, publish, re-pin ([../development/BUILD_AND_RELEASE.md](../development/BUILD_AND_RELEASE.md) §3).
- Halo carries code that upstream may shape differently; the adapter isolates that (only `HaloMatrixAdapter` sees it).

## Consequences
- D113 ("stay on the prebuilt binary for Beta 1 and external TestFlight") is superseded by D152; Q-SDK-BUILD is decided
  again. D44's "unmodified upstream `matrix-sdk-ffi`" becomes "upstream `matrix-sdk-ffi` plus this ADR's bindings patch".
- `ios/SDKVERSION.md` will record the patch's SHA-256 and the build's features/profile when the first patched build is
  pinned (it describes the prebuilt package until then).
- The Rust licence inventory is regenerated from the same commit; the patch adds no dependency.
- AGENTS.md §7 Rust conventions apply to the patch.
- If upstream merges an equivalent, Halo returns to the prebuilt package and this ADR is superseded.

## Verified facts and assumptions
- [VERIFIED at SDK `b93751e`] `TimelineBuilder::event_filter` replaces the default filter; FFI `TimelineFilter::All` keeps it
  and `EventFilter` is AND-ed with it; `default_event_filter` drops custom msgtypes and custom message-like types;
  `RoomSendQueue::send_raw` is public; FFI `Room::send_raw` doesn't use the queue.
- [ASSUMPTION V-SDKPATCH-1] With the filter, custom-type events appear as timeline items with `latestJson()`, and nothing else
  changes in what the timeline shows.
- [ASSUMPTION V-SDKPATCH-2] A queued raw custom event gets a local echo item (or at least a `SendHandle` and send-state
  updates), is encrypted in encrypted rooms, retries, and survives an app kill.
- [ASSUMPTION V-SDKPATCH-3] The patched build with the same features (`sentry`) and profile (`small-release-stripped`)
  behaves like the prebuilt package for everything Halo already uses (adapter contract tests, scenario suite, NSE memory).
