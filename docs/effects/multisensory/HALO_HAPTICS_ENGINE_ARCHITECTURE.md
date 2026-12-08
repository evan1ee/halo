# Halo Effects: Haptics Engine Architecture

Tags: **[V]** verified from code, **[R]** recommendation, **[U]** unverified.
Part of the **Multisensory Experience Engine**: picture, sound and touch authored once on one timeline. See the [Composition Spec](HALO_MULTISENSORY_COMPOSITION_SPEC.md).


## 1. What exists [V]

`Engine/EffectHapticsEngine.swift` (196 lines; effect code under `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`):

| Aspect | Today | Evidence |
|---|---|---|
| API | Core Haptics: one `CHHapticEngine`, one `CHHapticPattern` per show, one player started immediately | `init?(script:)`, `play()` |
| Inputs | Explicit `script.haptics` (tap, thud, swell, flutter, pulse) **plus** beats derived from audio cues (boom, bang, pop, heartbeat…) | `patternComponents(for:)`, `cueShape(_:)` |
| Shapes | Transients; continuous events with attack/decay; intensity curves (`CHHapticParameterCurve`) for swells | `.swell`, `.pulse` cases |
| Comfort | At most 28 events per show (`limit`); transients at least 80 ms apart (45 ms for strong ones); explicit events win over cue-derived ones within the gap | `spacing`, `fastSpacing`, `limit`, `hasNearbyTransient` |
| Capability | `CHHapticEngine.capabilitiesForHardware().supportsHaptics`, otherwise no haptics (simulator, iPad) | `init?` |
| Power | `isAutoShutdownEnabled = true`, `playsHapticsOnly = true` | `init?` |
| Preference | Global on/off, "Effect haptics" | `FeatureSettings/SettingsSubpages.swift:303` |

**Strengths:**
- One pre-built pattern means the device schedules the timing, not our code.
- The comfort limits already exist.
- Deriving haptics from audio cues keeps sound and touch coherent with no extra authoring.

**Gaps:**
- No intensity preference.
- No reset or stopped handlers: if the haptic server resets mid-show, the pattern is silently lost [V: none set].
- Start is "immediate", not a shared instant.
- No pattern variation beyond what the cues imply.
- No reusable haptic profiles.

## 2. Target architecture [R]

**Keep one pattern per show.** Core Haptics schedules events inside the pattern with system timing. Building the whole show's pattern up front is the haptic equivalent of the audio engine's offline render.

### 2.1 Event vocabulary

| Kind | Exists | Core Haptics form |
|---|---|---|
| tap, thud, swell, pulse, flutter | Yes [V] | Unchanged |
| `impact` (alias of tap with a sharpness preset: light / medium / heavy / rigid / soft) | New | Transient; presets mirror `UIImpactFeedbackGenerator` styles so authors think in familiar terms |
| `rumble` | New | Continuous, low sharpness, intensity curve; for explosions and buildups |
| `ramp` (buildup) | New | Continuous with an intensity curve from `from` to `to` over `duration`; the portal's charge |
| `pattern` (repeating) | New | Expands to N copies at `every` seconds, tapered, all subject to the comfort limits |

### 2.2 Comfort policy [R]

This keeps the existing policy and extends it:

- At most 28 events per show (unchanged).
- Transient spacing (unchanged).
- **Continuous intensity:** a continuous event's integral (intensity × seconds) is capped at 1.2 per show. No buzzing through an entire 5 s show.
- **Repeats:** a repeating pattern of more than 4 copies tapers to ≤ 50% intensity by the last.
- **The user's preference scales every intensity:** Off / Light (0.5) / Normal (1.0).
- **Recipes can't force haptics:** a recipe can mark haptics `optional: false` only to say the effect *loses meaning* without them (a heartbeat). Even then the user's Off wins.

### 2.3 Capability and fallback

| Device state | Behaviour |
|---|---|
| Core Haptics supported (every iPhone Halo's iOS 26 target runs on [U: confirm floor]) | Full pattern |
| Not supported (iPad, simulator, Mac) | No haptics. **No `UIFeedbackGenerator` fallback:** on these devices it produces nothing either, and on iPhone it offers only a subset of Core Haptics. It stays the right tool for *UI* feedback elsewhere in the app, not for effects |
| Haptic server reset mid-show (`resetHandler`) | Drop the rest of the show's haptics; do not restart. A late, out-of-sync buzz is worse than none |
| Engine stopped by the system (`stoppedHandler`: audio session interruption, app background, idle) | Same: end haptics for this show |
| Thermal `.serious` or above | No haptics (consistent with the visual tier: Rendering Strategy §3.1) |
| Low Power Mode | Haptics on, intensity scaled ×0.7 [R] |

### 2.4 Lifecycle [R]

1. **Build:** the pattern, from script haptics and cues, off main.
2. **Arm:** engine start.
3. **Play:** `player.start(atTime: engine.currentTime + (t0 − now))` at the shared instant.
4. **End:** stop at the show's end or on cancel. Auto-shutdown releases the hardware.

## 3. Reusable haptic profiles [R]

Named profiles ("impact.heavy", "charge.portal", "heartbeat") sit next to sound profiles.
- A profile is a short list of events with variation ranges.
- Recipes reference profiles or inline events.
- A sound profile may name its default haptic profile, so an "impact.heavy" sound brings its matching thud unless the recipe overrides it. This is the cue-derived haptics of today [V], made explicit and reusable.
