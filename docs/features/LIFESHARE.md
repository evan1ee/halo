# Feature: LifeShare

> Priority: MVP+ · Milestone: M24 · Owner modules: HaloDomain/LifeShare, HaloApplication/LifeShare, HaloPlatform/LifeShare,
> HaloPersistence (`LifeShareStore`), HaloMatrixAdapter/LifeShare, HaloLifeRendering, FeatureLifeShare, FeatureTimeline (cards) ·
> Decisions: D160, [ADR-0029](../adr/0029-lifeshare.md) · Protocol: [../lifeshare/PROTOCOL.md](../lifeshare/PROTOCOL.md)

*Share your life, not just your messages.*

## 1. Purpose
People share meaningful parts of their day — last night's sleep, today's activity, a workout, a daily recap, where they are —
as native cards in a chat, with full control over what goes where. LifeShare is its own system: it shares the Matrix SDK,
E2EE, the send queue, the timeline and the design system with the rest of Halo, and nothing with Interactive Messages.

## 2. User stories
- As a person, I open LifeShare from the chat list (the LifeShare row above the chats, like Media Gallery) and see today's signals as the cards others would see.
- In a chat, I tap the attachment button → **Share** and share my location, sleep, activity, a workout or a recap to that
  chat (D163).
- I connect Apple Health once; Halo explains it only reads, and that reading isn't sharing.
- I preview a card, leave out the sleep timeline or heart rate, pick a chat, and send.
- People in the chat see a native card; other Matrix apps show one readable line.
- I stop sharing a signal in one chat, or everywhere; I know messages already sent stay.
- I opt one chat into automatic sharing of my sleep or workouts and see when the last automatic run worked or failed.

## 3. Functional requirements
### 3.1 Sleep (FR-S1…S5)
- **FR-S1** Last night = the longest sleep session (gaps ≤ 2 h) ending between 18:00 the evening before and 18:00 today, local
  time; shown once it ended (the overview hides a night still in progress).
- **FR-S2** One source per night (the one with stages, then the most sleep) — sources are never added up; within it, overlapping
  samples resolve by precedence awake > deep > REM > core > asleep > in bed (`SleepNormalizer`).
- **FR-S3** Totals: asleep; in bed, awake, deep, REM, core, unspecified only when recorded. Never estimated.
- **FR-S4** Card: total, bedtime–wake in the sender's zone, stage timeline (≤ 240 segments, optional per share), breakdown,
  "Stages not recorded" when absent.
- **FR-S5** Sleep score (D164): Halo calculates one from recorded duration, bedtime regularity (14 earlier nights) and
  interruptions with Apple's published weighting (50/30/20), labelled **Calculated by Halo** with its parts in the details. Apps
  can't read Apple's own Sleep Score, so the preview offers **Score from Apple Health** to type it instead (labelled **From
  Apple Health**) and **Include sleep score** to leave it out. No score when Health lacks awake periods or earlier nights
  (PROTOCOL §4).
### 3.2 Activity and workouts (FR-A…)
- **FR-AC1** Steps, walking/running distance, active energy, exercise minutes from HealthKit statistics with `.cumulativeSum`
  (merged across iPhone and Watch by HealthKit, so nothing is double-counted); stand hours and the three ring goals from the
  day's activity summary. Out-of-range figures are dropped.
- **FR-W1** Finished workouts of today: type (26 kinds, unknown → "Workout"), duration without pauses, start/end, distance
  for distance sports, active energy, average heart rate when readable (optional per share).
### 3.3 Daily recap (FR-R1)
Last night's sleep (no timeline), today's activity and up to 8 workouts in one card, plus an optional place the person types.
Missing parts read "No sleep recorded" etc.; with nothing at all, no recap is offered.
### 3.4 Location (FR-L1)
Halo's existing location sharing is kept unchanged (founder, 2026-12-03): the attachment panel's Location tab and the `m.location`
card. LifeShare adds an entry that asks for one location fix when tapped, previews it on a map and sends the same `m.location`
message through `LifeShareSendPort.sendLocation`. No live location, no background location.
### 3.5 HealthKit (FR-H1…H4)
- **FR-H1** Read-only; requests exactly: sleep analysis, step count, walking/running distance, active energy, exercise time,
  heart rate, cycling, swimming and snow-sports distance (for workouts), workouts, activity summaries. No share types.
- **FR-H2** Unavailable store (iPad without Health) → "Apple Health isn't available"; location still works.
- **FR-H3** HealthKit hides read denial: an empty result is shown as "nothing recorded", with a hint where to check access —
  never as "denied".
- **FR-H4** Raw samples stay on the device; queries run off the main actor; the overview is cached 5 minutes.
### 3.6 Sharing policy (FR-P1…P6)
- **FR-P1** Per-signal switches (all on by default) gate every share.
- **FR-P2** Per-chat rules: stop a signal (or all) in a chat; opt a signal into automatic sharing in a chat.
- **FR-P3** Manual sharing always previews the exact card, the chat, and whether the chat is end-to-end encrypted ("its server
  can read it" otherwise).
- **FR-P4** Include switches (sleep timeline, workout heart rate) as defaults and per share.
- **FR-P5** Dedupe and revisions per PROTOCOL §6.
- **FR-P6** Health permission ≠ sharing permission: nothing is shared without a Send tap or an explicit automatic opt-in.
  Stopping sharing never claims to delete what others received.
### 3.7 Automatic sharing (FR-A1…A6)
- **FR-A1** Off by default; needs the master switch and a chat × signal opt-in.
- **FR-A2** Only data after the moment the switch was turned on (`automaticSince`) is shared.
- **FR-A3** Due: sleep 30 min after waking; a workout 10 min after it ended; activity and recap from 21:00 until 12:00 the next
  day (yesterday's then).
- **FR-A4** Each snapshot once per chat (ledger); a changed snapshot is not re-sent automatically.
- **FR-A5** Runs on foreground and in background app refresh (iOS decides when; no delivery time is promised).
- **FR-A6** A failed send is reported in Settings ("Halo will try again") and retried on the next run; queued sends are retried
  by the SDK's queue while offline.
### 3.8 Timeline cards (FR-T1…T4)
- **FR-T1** `one.mbm.halo.life.*` messages render `SleepCardView`, `ActivityCardView`, `WorkoutCardView`, `DailyRecapCardView`
  (HaloLifeRendering) in place of the text; alignment, grouping, reactions, replies, receipts, scrolling unchanged.
- **FR-T2** Own messages show their card from the local echo on (no text-to-card flash).
- **FR-T3** Older revisions show "Updated"; a newer schema shows the body and "Update Halo to see this card"; malformed → body.
- **FR-T4** Tap expands details; each card is one accessibility element with a spoken summary.

## 4. Non-functional requirements
- **NFR-1** No main-thread HealthKit or database work; the coordinator is an actor; cancellation follows Swift concurrency.
- **NFR-2** One health read per signal per 5 minutes unless refreshed; concurrent loads share one task.
- **NFR-3** Timeline: one raw-JSON read per LifeShare event, cached (≤ 2 000 entries); rooms without LifeShare pay one pass.
- **NFR-4** No skeletons or flashes: the dashboard shows a spinner only on the very first load.
- **NFR-5** Light/dark, Dynamic Type (tiles stack at accessibility sizes), VoiceOver summaries, Reduce Motion.
- **NFR-6** No health values, room IDs or bodies in logs.

## 5. User flows
1. Chat list → **LifeShare** row (ROOM_LIST FR-9) → dashboard (`LifeShareDashboardView`), to share to any chat. From a chat: attachment
   button → **Share** tab (D163) → chips **Location · Sleep · Activity · Workout · Recap**. Location is Halo's location view,
   unchanged; each signal shows inline for this chat (`LifeShareSignalPanel`, `LifeShareViewModel.targetRoom`): its card and
   Preview & Share → the preview sheet with a plain "To" row for this chat; the panel closes after a share. A signal turned
   off, or stopped in this chat, says so; with nothing from Health, an empty state with **Check again**.
2. Not connected → **Connect Apple Health** → system sheet → signals load.
3. A card → **Preview & Share** → `LifeShareComposeSheet`: card, include switches, chat list with search and encryption marks,
   privacy note → **Send** → banner "Sleep shared to Family." / "Family already has this Sleep." / offline reason (sheet stays).
4. Recap: optional place → Preview & Share.
5. Location: **Use my current location** → map → Preview & Share → `m.location`.
6. Toolbar → **LifeShare Settings**: signals, include defaults, automatic sharing (+ last run), chats (per-signal Allow /
   Automatic, Stop sharing to this chat, Reset), where to change Health access.

## 6. State transitions
Health access: `notRequested → requested` (sheet answered) · `unavailable` terminal. Ledger row: `reserved → queued`, or
`reserved → (deleted)` when the send throws. Policy: `automaticSharing` off → on sets `automaticSince = now`; on → off clears it.

## 7. Data models
Domain: `LifeSignal`, `LocalDay`, `LifeSnapshotID`, `SleepSample`/`SleepSegment`/`SleepSummary`, `ActivitySummary`/`ActivityGoals`,
`WorkoutKind`/`WorkoutSummary`, `DailyRecap`, `LifePayload`, `LifeSnapshot`, `LifeTimelineContent`, `LifeSharePolicy`/`RoomLifeRule`,
`LifeShareRecord`, `LifeShareLedger`, `LifeRevisionIndex`. Tables `life_share_policy`, `life_share_record`
([../data/DATA_MODELS.md](../data/DATA_MODELS.md)). Wire format: PROTOCOL §4.

## 8. API boundaries
| Port (HaloDomain) | Implementation | Fake (HaloTestSupport) |
|---|---|---|
| `HealthDataPort` | `HealthKitDataSource` (HaloPlatform) | `FakeHealthDataPort` |
| `LifeShareSendPort` | `MatrixLifeSharePort` (HaloMatrixAdapter) | `FakeLifeShareSendPort` |
| `LifeShareStorePort` | `LifeShareStore` (HaloPersistence) | `FakeLifeShareStore` |

Use cases: `LifeShareCoordinator` (HaloApplication). UI: `LifeShareViewModel` + views (FeatureLifeShare); cards (HaloLifeRendering);
timeline mapping `TimelineEvent.life` (adapter: `LifeEventExtractor`) → `TimelineRow.life` (FeatureTimeline). Composition:
`ios/App/Composition/LifeShareAssembly.swift` (coordinator per signed-in account; automatic runs on foreground and background refresh).

## 9. Error scenarios
Health query fails → that signal says "Couldn't read Apple Health. Pull to try again." (others still show). Send throws →
reservation removed, sheet stays with the reason (offline, no permission, chat gone, signed out). Store fails → setting reverts
with "couldn't be saved". No database → "LifeShare isn't available".

## 10. Edge cases
Daylight-saving nights (windows are wall-clock 18:00–18:00); travel (times in the sender's zone, "Their time" hint);
two Watch + phone sources; naps; a night still in progress; workouts across midnight (belong to the day they ended); goals of 0
(no progress ring); a recap with only workouts; the same snapshot from two senders (revisions per sender); an own message
confirmed before its synced copy (pending card kept); edits (original snapshot shown, even when the edit carries another snapshot: D177).

## 11. Acceptance criteria
- **AC-LIFE-1** A shared sleep snapshot arrives at another account in an encrypted room and renders the same snapshot
  (`LifeShareContractTests`); the room preview shows the body.
- **AC-LIFE-2** No source double counting and no invented figure (`LifeShareTests`).
- **AC-LIFE-3** Policy and ledger: blocked chat / signal off send nothing; repeats refused; changed data → revision 2;
  concurrent shares send once (`LifeShareCoordinatorTests`).
- **AC-LIFE-4** Automatic sharing: nothing without opt-in, nothing retroactive, each once, retried after failure.
- **AC-LIFE-5** Cards replace text, keep reactions and grouping, mark older revisions (`LifeShareTimelineTests`).

## 12. Test requirements
Unit: `HaloDomainTests/LifeShareTests` (codec, validation, unknown types, normalisers, time zones/DST, policy, ledger,
revisions); `HaloApplicationTests/LifeShareCoordinatorTests` (overview cache, failures, sharing, dedupe, offline retry,
concurrency, automation); `HaloPersistenceTests/LifeShareStoreTests`; `HaloPlatformTests/HealthKitDataSourceTests` (mappings,
read set); `HaloLifeRenderingTests/LifeCardFormatTests`; `FeatureLifeShareTests/LifeShareViewModelTests`;
`FeatureTimelineTests/LifeShareTimelineTests`. Integration: `HaloMatrixAdapterTests/InteropTests` (`lifeShareRoundTrip*`, run with
`infra/test/run.sh interop`). Device (📱, V-LIFE-2): real HealthKit data on an iPhone with a Watch.

## 13. Open questions
Q-LIFE-LIVE (live location). Decided (D161): Q-LIFE-ELEMENTX — keep custom msgtypes; Q-LIFE-PRIVACY — declare Health and
Fitness, linked, App Functionality, all chats allowed with the unencrypted warning —
[../OPEN_QUESTIONS.md](../OPEN_QUESTIONS.md).
