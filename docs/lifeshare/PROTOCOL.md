# LifeShare — Event Protocol (v1)

> Status: accepted with [ADR-0029](../adr/0029-lifeshare.md) (D160, 2026-12-03) · Code: `HaloDomain/LifeShare/LifeShareCodec.swift`
> · Spec: [../features/LIFESHARE.md](../features/LIFESHARE.md)

## 1. Rules
1. Every LifeShare message is an ordinary `m.room.message`: Matrix fields keep their meaning; who shared it is the event's
   `sender`, never a field inside the snapshot.
2. Everything Halo defines sits under one namespaced key, `one.mbm.halo.life` (D63).
3. Every message reads well without Halo: `body` is a complete English line (text sent to others stays English, as in IMP).
4. Snapshots are immutable (§6). LifeShare never edits or redacts a message. An edit (`m.replace`) of a LifeShare message is
   never read as a snapshot: Halo reads an edited message's original payload only, so its sender (or a modified client) can't
   change the numbers after sharing; other clients show the edited text.
5. Raw health samples never leave the device: only the summaries below, after the person's preview.
6. LifeShare is independent of Interactive Messages (ADR-0028): no shared keys, types or state.

## 2. Message types

| Signal | `msgtype` | Payload key |
|---|---|---|
| Sleep (one night) | `one.mbm.halo.life.sleep` | `sleep` |
| Activity (one day so far) | `one.mbm.halo.life.activity` | `activity` |
| Workout (one finished workout) | `one.mbm.halo.life.workout` | `workout` |
| Daily recap | `one.mbm.halo.life.recap` | `recap` |
| Location | **`m.location`** (Halo's existing location message, unchanged) | — |

An unknown `one.mbm.halo.life.*` msgtype, or a known one that fails §5, renders as its `body`.

## 3. Example
```json
{
  "msgtype": "one.mbm.halo.life.sleep",
  "body": "😴 Slept 7h 30m · 23:15–07:05 (deep 1h 35m, REM 1h 48m, core 4h 7m)",
  "m.mentions": {},
  "one.mbm.halo.life": {
    "v": 1,
    "snapshot_id": "sleep:2026-12-03",
    "revision": 1,
    "created_at": "2026-12-03T00:00:00Z",
    "timezone": "Asia/Singapore",
    "day": "2026-12-03",
    "sleep": {
      "start": "2026-12-02T15:15:00Z", "end": "2026-12-02T23:05:00Z",
      "asleep_min": 450, "awake_min": 20, "deep_min": 95, "rem_min": 108, "core_min": 247,
      "stages": [{"stage": "core", "offset_min": 0, "duration_min": 75}, {"stage": "deep", "offset_min": 75, "duration_min": 95}]
    }
  }
}
```

## 4. Fields
**Envelope** (`one.mbm.halo.life`), all required:

| Field | Type | Meaning |
|---|---|---|
| `v` | integer | Schema major version (1). |
| `snapshot_id` | string | `<signal>:<what>` — `sleep:<wake day>`, `activity:<day>`, `recap:<day>`, `workout:<start, ISO 8601 UTC>`. The same data always gets the same ID; no HealthKit identifier is sent. Prefix must match the msgtype. ≤ 80 ASCII characters. |
| `revision` | integer 1…1000 | §6. |
| `created_at` | string | When the snapshot was made, ISO 8601 UTC (`Z`, whole seconds). |
| `timezone` | string | The sender's IANA time zone; cards show times and days in it. |
| `day` | string | `yyyy-MM-dd` in that time zone: the day the snapshot is about (for sleep: the morning of waking). |
| `<signal>` | object | The payload below. |

**Payloads.** Units are in the key names: `_min` minutes, `_s` seconds, `_m` metres, `_kcal` kilocalories, `_h` hours,
`_bpm` beats per minute; all integers. **A figure that wasn't recorded is absent — never 0 or an estimate.**

| Payload | Required | Optional |
|---|---|---|
| `sleep` | `start`, `end` (≤ 24 h apart), `asleep_min` | `in_bed_min`, `awake_min`, `deep_min`, `rem_min`, `core_min`, `unspecified_min`; `stages`: ≤ 240 `{stage, offset_min, duration_min}` in time order, non-overlapping, `stage` ∈ `in_bed`, `awake`, `asleep`, `core`, `deep`, `rem`; `score` (D164, below) |
| `activity` | `start`, `end`, at least one figure | `steps`, `distance_m`, `active_kcal`, `exercise_min`, `stand_h`; `goals`: `{active_kcal, exercise_min, stand_h}` (each optional) |
| `workout` | `type`, `start`, `end` (≤ 48 h), `duration_s` (pauses excluded, ≤ the span) | `distance_m`, `active_kcal`, `avg_hr_bpm` (20…250) |
| `recap` | at least one of `sleep` / `activity` / `workouts` | `sleep` (no `stages`), `activity`, `workouts` (≤ 8), `place` (≤ 60 characters, typed by the person) |

**Sleep score** (`sleep.score`, optional, added in v1 without changing `v`; D164): `{value, source, duration_pts,
bedtime_pts, interruptions_pts}`. `value` 0…100. `source` is `halo` — Halo's calculation, all three parts required
(`duration_pts` 0…50, `bedtime_pts` 0…30, `interruptions_pts` 0…20) and adding up to `value` — or `apple_health` — the number
the person typed from the Health app, no parts. Readers reject any other `source` or a score that breaks these rules (the
message then shows its body). HealthKit has no API for Apple's Sleep Score, so Halo never claims a calculated score is Apple's.

Halo's calculation (`SleepScoreCalculator`) uses the weighting Apple publishes for its Sleep Score over figures Health recorded:
**duration** 50 at ≥ 7 h asleep, proportionally less below; **bedtime** 30 within 30 min of the usual bedtime (circular mean of
the previous 14 nights' bedtimes, at least 3 needed), falling linearly to 0 at 2.5 h off; **interruptions** 20, less 2 per
wake-up (awake run ≥ 2 min between first and last sleep) beyond the second and 1 per 5 awake minutes beyond the first 10. No
score without recorded awake periods or without 3 earlier nights — never an estimate.

Workout `type` values: `running`, `walking`, `hiking`, `cycling`, `swimming`, `rowing`, `elliptical`, `stairs`, `strength`,
`hiit`, `yoga`, `pilates`, `dance`, `cooldown`, `mindfulness`, `soccer`, `basketball`, `tennis`, `badminton`, `golf`, `skiing`,
`snowboarding`, `climbing`, `boxing`, `martial_arts`, `other`. Readers treat an unknown value as `other`.

## 5. Validation and compatibility
- Content ≤ 16 KiB. Writers refuse to send what their own reader rejects.
- Readers reject: wrong types, out-of-range numbers (steps ≤ 300 000, distance ≤ 500 km for a day, energy ≤ 20 000 kcal,
  minutes ≤ 1 440), stage minutes adding up to more than `asleep_min` (+4 for rounding), `asleep_min` longer than the night,
  stages out of order or past the night, a `snapshot_id` of another signal. A rejected message shows its `body`.
- **Forward compatibility:** unknown fields are ignored. Fields that old readers can ignore are added without changing `v`.
  A breaking change raises `v`; a reader seeing a higher `v` shows the body and "Update Halo to see this card".

## 6. Revisions and deduplication
- The sender's ledger (local, `life_share_record`) remembers per chat, `snapshot_id` and revision the fingerprint of what was
  sent. Sharing the same data again into the same chat is refused ("already shared"). Changed data shared by hand is sent as a
  **new message** with `revision` + 1; the earlier message stays. Automatic sharing never sends a revision.
- Readers group LifeShare messages by (`sender`, `snapshot_id`); every one below the highest loaded `revision` shows an
  "Updated" badge. Nothing is hidden.
- A reservation is written before the send and removed if the send fails, so a double tap, or a tap racing automatic sharing,
  sends once; a crash between the two leaves the reservation, which counts as sent (no duplicate).

## 7. Body
`😴 Slept 7h 30m · 23:15–07:05 (deep …)`, `🏃 Activity on Thu 3 Dec · 8,432 steps · 6.2 km · 420 kcal`,
`💪 Run · 42m · 7.1 km · 512 kcal · avg 152 bpm`, `📅 Daily recap for Thu 3 Dec · slept 7h 30m · 8,432 steps · 1 workout`.
A sleep score adds ` · sleep score 82 (Halo)` or ` · sleep score 84 (Apple Health)` before the stages.
Fixed formatting (no locale), times in the sender's zone, so every device writes the same body for the same snapshot.

## 8. Transport
- Sent with the SDK's queued raw send (`Timeline.sendRawQueued(eventType: "m.room.message", …)`, ADR-0027): encrypted in
  encrypted rooms, persisted, retried, shown as a local echo.
- Received through the live timeline's custom-msgtype filter; the adapter reads the decrypted raw JSON once per event
  (cached) and maps it to `LifeTimelineContent` (`snapshot` / `newerVersion`); anything else falls back to the body.
- Unread counts, room previews, push, replies, reactions and read receipts treat the message like text (it is an
  `m.room.message`).
