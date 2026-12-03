# ADR-0029: LifeShare — a life-sharing system of its own, on custom `m.room.message` msgtypes

- **Status:** Accepted (founder brief, 2026-12-03) · **Date:** 2026-12-03
- **Decision IDs:** D160
- **Validation:** V-LIFE-1 (interop round trip, `LifeShareContractTests`), V-LIFE-2 (HealthKit on a device, 📱)

## Context
The founder asked for **LifeShare**: people share sleep, activity, workouts, a daily recap and their location as native cards
in a chat ("Share your life, not just your messages"). The brief fixes four things: LifeShare is **independent of Interactive
Messages** (ADR-0028); messages are standard `m.room.message` events with **custom msgtypes** under Halo's namespace
(`one.mbm.halo.life.<signal>`); Location keeps Halo's existing `m.location` sharing (founder, 2026-12-03: "keep current
Location sharing implementation, just refine it if needed"); and the Matrix SDK is not modified unless a capability is
missing.

What the pinned SDK (`26.11.17-halo.2`, D152) already gives **[VERIFIED in the adapter]**:
- The live timeline admits every custom msgtype (`TimelineFilter.includeCustom(…, allCustomMsgtypes: true)`,
  `MatrixTimelinePort.filter()`); the SDK surfaces them as `MessageType.other(msgtype:body:)` without their other fields.
- `lazyProvider.latestJson()` gives the decrypted raw event of a remote item (SDK_CAPABILITY_AUDIT row 4/5).
- `Timeline.sendRawQueued(eventType:contentJson:)` (ADR-0027) queues any content with local echo, retry and encryption.
- The typed message API can't carry a custom msgtype's extra fields (it keeps only `msgtype` and `body`).

## Problem
How do LifeShare messages travel, render and stay private without coupling to Interactive Messages or changing the SDK?

## Considered alternatives
1. **Custom msgtypes `one.mbm.halo.life.*` with a namespaced snapshot object, sent whole through the queued raw send; cards
   rendered Halo-only from the raw JSON.** (chosen)
2. Interactive Messages roots (`m.text` + `one.mbm.halo.interactive`): rejected by the brief (no coupling); also mixes
   immutable snapshots with a state-reducing protocol.
3. `m.text`/`m.notice` with a LifeShare object (as IMP roots do, so Element X shows the body): contradicts the brief's
   msgtype scheme; kept as the fallback should custom msgtypes prove a problem (V-LIFE-3).
4. A custom event type: invisible in every other client and in Halo's room preview/unread counts; no readable fallback.
5. A generic renderer extension point in `matrix-rust-components-swift`: not needed — rendering is Halo's own SwiftUI.

## Decision
Option 1 ([../lifeshare/PROTOCOL.md](../lifeshare/PROTOCOL.md)):
- Messages: `m.room.message`, `msgtype` `one.mbm.halo.life.{sleep,activity,workout,recap}`, an English one-line `body`,
  `m.mentions: {}`, and the snapshot under `one.mbm.halo.life` (schema `v` 1, `snapshot_id`, `revision`, ISO 8601 UTC times,
  IANA `timezone`, `day`, units in the key names). Location stays `m.location`.
- Snapshots are immutable. A changed snapshot shared again is a **new message** with the same `snapshot_id` and a higher
  `revision`; readers mark older revisions "Updated". Nothing is edited or redacted by LifeShare.
- Modules: domain + codec + policies in `HaloDomain/LifeShare`, `LifeShareCoordinator` in `HaloApplication`,
  `HealthKitDataSource` in `HaloPlatform`, `LifeShareStore` (policy + send ledger, migration `v10-life-share`) in
  `HaloPersistence`, `MatrixLifeSharePort` + `LifeEventExtractor` in `HaloMatrixAdapter`, cards in a new shared UI module
  `HaloLifeRendering` (Domain + DesignSystem, like `HaloBotRendering`), screens in `FeatureLifeShare`. `FeatureTimeline`
  depends on `HaloLifeRendering`, never on Interactive Message code for LifeShare.
- Privacy: reading Health ≠ sharing it. Manual sharing with a preview is the default; automatic sharing needs a master switch
  plus a per-chat, per-signal opt-in, and never shares anything older than the moment it was turned on.

## Rationale
Everything needed exists below Halo's adapter: no SDK change, no Rust. Custom msgtypes keep LifeShare messages ordinary
messages (unread counts, room previews, push, replies, reactions, receipts and E2EE behave as for text) while giving each
signal an explicit type. The namespaced object follows D63; immutable snapshots with revisions avoid editing history.

## Trade-offs
- **Element X** runs the same SDK with the default filter and drops unknown msgtypes, so its users don't see LifeShare
  messages; Element Web and other clients show the `body`. Accepted by the founder (D161, 2026-12-03); alternative 3 stays the
  fallback should V-LIFE-3 or feedback show real harm.
- The raw send bypasses the SDK's typed content builder, so Halo validates the content itself (`LifeShareCodec` refuses to
  send what it couldn't read back).
- A local echo has no raw JSON: the adapter remembers what it queued (msgtype + body) so the own card shows from the first
  frame.

## Consequences
- New modules `HaloLifeRendering`, `FeatureLifeShare`; `check_boundaries.py` knows `HaloLifeRendering`.
- The app gains the HealthKit capability (`com.apple.developer.healthkit`) and `NSHealthShareUsageDescription`; the App ID needs
  HealthKit enabled in the developer portal (done 2026-12-03, D161; no clinical records, no background delivery).
- App Store privacy declares Health and Fitness, linked to the user, App Functionality, no tracking (D161); the app's
  `PrivacyInfo.xcprivacy` declares both.
- Spec: [../features/LIFESHARE.md](../features/LIFESHARE.md).
