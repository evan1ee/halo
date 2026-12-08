# Halo Effects: Multisensory Synchronization Strategy

Tags: **[V]** verified from code, **[R]** recommendation, **[U]** unverified.

## 1. Today [V]

`EffectPlayer.run` (`Engine/EffectPlayer.swift`) runs these steps in order:
1. Build the script off main.
2. Build audio and haptics (each optional: `nil` when off, unsupported or not allowed).
3. On the main actor, in one synchronous block:
   - set `show = Show(start: .now)`, so the picture's clock starts;
   - `audio.play()`;
   - `buzz.play()`.

Each subsystem then runs on its own clock:

| Subsystem | Clock | Coupling to the frame loop |
|---|---|---|
| Picture | `TimelineView(.animation)`: `date − show.start` | — |
| Audio | Audio hardware: the buffer is scheduled whole | None |
| Haptics | Core Haptics engine: the pattern is scheduled whole | None |

**This already meets the brief's independence rules.** No subsystem waits on another, rendering never blocks audio, and a disabled subsystem is simply `nil`. The remaining error is start skew. Each `play()` starts "now" on its own path, so audio is late by the output latency and haptics by their own start latency [U: measure; typically tens of ms].

## 2. Shared timeline [R]

All three subsystems read the **same script timeline**: acts, beats and the time remap of `EffectTimeline` (`Modules/EffectChoreography.swift`, built in this branch).
- Audio and haptic events take times as numbers or labels (`{"at": "flare"}`), exactly like visual blocks.
- Moving an act moves its sounds and buzzes with it.
- **Remap rule:** sound and haptics run in **show time**; the picture runs in script time through the remap. A slow-motion act is authored with its own sound (a low "time-stretch" bed), never by stretching audio samples. Labels are resolved in script time and then mapped to show time through the inverse remap, so a beat's sound lands on the beat's frame.

## 3. Synchronized start [R]

Choose one future instant `t0 = now + lead`, with `lead` = 60 ms [U: calibrate to measured latencies], and start everything against it:

| Subsystem | How it starts at `t0` |
|---|---|
| Picture | `show.start = t0` as a `Date`. Frames before `t0` draw `t < 0`, which is empty |
| Audio | `player.play(at: AVAudioTime(hostTime: hostTime(t0) − outputLatency))`, so the first sample reaches the speaker at `t0` |
| Haptics | `player.start(atTime: engine.currentTime + (t0 − now))` |

**Tolerance targets** for the measurement plan, from human perception of audio-visual and touch-visual asynchrony [R]:
- audio within ±20 ms of picture;
- haptics within ±30 ms.

Sample-perfect lock across the three is neither possible nor needed.

## 4. Events and triggers [R]

- **Scheduled events:** everything in a show is known at build time, so every sound and buzz is pre-scheduled.
- **Event-driven triggers** (`on: "beat:flare"`, `on: "act:close.start"`) resolve at build time to times, because the timeline is data. There are no runtime callbacks between subsystems.
- **Interactive triggers** (a tap during a show): out of scope; shows are not interactive [V: `allowsHitTesting(false)`].
- **Overlapping events:** audio mixes them in the offline buffer. Haptics merge into one pattern under the comfort policy.

## 5. Lifecycle, cancellation and pause [R]

| Situation | Picture | Audio | Haptics |
|---|---|---|---|
| Show ends | Show cleared | 600 ms tail, then stop [V] | Pattern ends |
| Cancelled (dismissed, room left) | Stops [V] | Stops at once [V] | Stops [V] |
| Layout change mid-show | Restarts the task [V] | Stops [V]; restarts with the new show | Same |
| Audio interruption or route change | Continues | Stops, no resume | Continues |
| Haptic server reset | Continues | Continues | Stops, no resume |
| App backgrounded | Stops (view gone) | Stops | Stops |
| **Pause / resume** | **Not supported** | — | — |

**No pause and resume, by design.** Shows are ≤ 5 s, one-shot and non-interactive. Resuming three clocks in sync after a pause costs more than replaying, and nothing in the app pauses an effect today [V].

## 6. Independence guarantees (tested) [R]

1. The picture plays fully with `sound: false, haptics: false` (already how Settings toggles work [V]).
2. Audio rendering never runs on the main actor (`@concurrent` [V]). Haptic pattern building moves off main too.
3. Audio and haptics never read renderer state. They take only the script, the timeline and `t0`.
4. A test asserts that the event times of all three subsystems agree: every haptic event and audio onset falls on its resolved timeline time to within one audio sample.
