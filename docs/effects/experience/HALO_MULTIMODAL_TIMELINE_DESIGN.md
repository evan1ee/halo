# Halo Effects: Multimodal Timeline Design

Tags: [V] verified from code, [P] planned, [U] unmeasured (needs a physical device).

How picture, sound and touch stay on one timeline. Part of the [Unified Experience Engine](HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md). Code: `Experience/ExperienceClock.swift`, `Experience/ExperienceSession.swift`, `Modules/EffectChoreography.swift`.

## 1. One timeline, authored once [V]

`EffectTimeline` holds named acts (`start`, `end`) and beats (`t`), and an optional piecewise-linear `remap` (show time to script time). Visual blocks, audio events and haptic events all take an `EffectTimeRef`: seconds, `{"at": beat, "offset"}` or `{"act": id, "u"}`. Moving an act moves its sounds and buzzes with it. Labels resolve at build time; there are no runtime callbacks between modalities. Unknown labels fail validation.

## 2. One clock [V]

`ExperienceClock`:

| Property | Value |
|---|---|
| Timebase | `CACurrentMediaTime()` (host time, monotonic; same timebase as `AVAudioTime` host time) |
| `showTime(at:)` | `(pausedAt ?? host) - origin`; negative before the start (nothing is drawn or heard) |
| `pause()` / `resume()` | Pause freezes show time; resume shifts `origin` by the paused span |
| `hostTime(forShowTime:)` | `origin + t`, for scheduling ahead |

It never uses the wall clock, so a clock change cannot jump a show.

## 3. Start and scheduling [V]

The session sets `origin = now + lead`, with `lead = 0.05 s`.

| Modality | How it starts at `origin` |
|---|---|
| Picture | Frames read `clock.showTime()`; frames before `origin` have negative time and draw nothing |
| Audio | The whole show is one pre-rendered buffer. `play(atHost:)` schedules `player.play(at: AVAudioTime(hostTime:))` at `origin - AVAudioSession.outputLatency`. If that instant is less than 2 ms ahead, it plays immediately |
| Haptics | `play(atHost:)` calls `player.start(atTime: engine.currentTime + (origin - now))`, or immediately if the delay is 2 ms or less |

The 0.05 s lead is a chosen constant. Whether it covers the real audio output latency and haptic start latency on devices is [U], and so is the resulting skew. No tolerance is claimed as met.

## 4. Pause and resume [V]

Scene phase other than active pauses: the clock freezes, `AVAudioPlayerNode.pause()` and `CHHapticAdvancedPatternPlayer.pause` hold their positions, and the picture's `TimelineView` stops. Active again resumes all three. The end-of-show wait runs on show time, so a pause postpones the end by its length. Exact re-alignment of audio and haptics after a long pause is [U].

## 5. Time remap [V, limited]

The picture runs in script time: `timeline.scriptTime(at: showTime)`. Audio and haptic events are placed at the resolved label time directly in show time; the inverse remap (script time back to show time) is **not implemented**. With a recipe that has no `remap` (all eight representative experiences) the two are identical. Validation therefore refuses a recipe that has both a `remap` and audio or haptic tracks ("audio and haptic tracks cannot be combined with a time remap", covered by `ExperienceEngineTests.refused`), so they can never drift apart. Building the inverse remap would lift that restriction [P].

## 6. Events during playback [V]

- Everything scheduled is known at build time. Audio overlaps are mixed in the offline buffer; haptics merge into one pattern under the comfort limits.
- Gestures are the one runtime input. A response is stamped with `clock.showTime()` when it occurs, drawn at `showTime - response.start`, and plays a live sound (own player node) and a live tap immediately. They are not pre-aligned to a beat.

## 7. Lifecycle summary [V]

| Situation | Picture | Audio | Haptics |
|---|---|---|---|
| Natural end | Cleared | 600 ms tail, then stop | Stops |
| Cancelled | Stops | Stops at once | Stops |
| Layout change | Task restarts the show | Stops and rebuilds | Same |
| Audio interruption, route loss, media reset | Continues | Stops, no resume | Continues |
| Haptic server stop or reset | Continues | Continues | Stops, no resume |
| App inactive then active | Pause, resume | Pause, resume | Pause, resume |

## 8. Independence [V]

1. The picture plays with sound and haptics off; a disabled modality is not built.
2. Audio synthesis runs off the main actor (`@concurrent`). Script build is off main too. Haptic pattern building is on the main actor today (a few events; not moved) [P].
3. Audio and haptics never read renderer state.
4. Test coverage: `onTheBeat` (cue and thud land on the beat within the timing ceiling), `streamsIndependent`, `sessionLifecycle` (one clock, pause and resume freeze all, Reduce Motion switch mid-show). There is no test measuring real audio or haptic skew; that needs a device.
