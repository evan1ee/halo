# Halo Effects: Haptics Engine Architecture

Tags: [V] verified from code, [P] planned, not implemented, [U] unmeasured (needs a physical device).

Part of the [Unified Experience Engine](HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md). Code: `Engine/EffectHapticsEngine.swift` (iOS, Core Haptics) and the composition in `Engine/EffectRecipe+Experience.swift`, under `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`.

## 1. Model [V]

One `CHHapticEngine` and one `CHHapticPattern` per show, played by one advanced pattern player, so the device schedules timing inside the pattern. The pattern merges:
1. **Explicit events** (`script.haptics`): `tap`, `thud`, `swell`, `pulse`, `flutter`.
2. **Cue-derived beats** (`script.cues`): booms, bangs, heartbeat, thunder and others map to a transient plus an optional rumble (`cueShape`). Cues such as chime or rain give no beat. They are always added; there is no per-recipe switch.

`init?` returns nil without haptic hardware (simulator, iPad) or when the pattern is empty. `isAutoShutdownEnabled = true`, `playsHapticsOnly = true`.

## 2. Schema 3 events [V]

Composed at build time into the explicit events above ([Recipe Specification](HALO_EXPERIENCE_RECIPE_SPECIFICATION.md)):

| Recipe kind | Becomes |
|---|---|
| `impact` + `style` | `light` tap 0.45, `medium` tap 0.7, `rigid` tap 0.8 sharp, `heavy` thud 0.95, `soft` thud 0.55 |
| `rumble` | Continuous pulse, low sharpness (0.1) |
| `ramp` | Swell |
| `pattern` | `count` taps (1 to 8), `every` seconds apart, each at 0.85 of the last |
| Existing five | Unchanged |

Intensity can be a range drawn from the `haptic` stream, with seeded `timingJitter`. The instance variation scales intensity by `hapticLevel(e) = e^1.2`.

## 3. Comfort policy [V]

| Rule | Where |
|---|---|
| At most 28 events (`limit`) | Engine |
| Transients at least 0.08 s apart (0.045 s for strong ones); explicit events win over cue beats | Engine |
| Continuous energy (intensity × seconds) at most **1.2** per recipe; optional events are dropped first, then the recipe fails validation | Recipe composition and `experienceProblems` |
| Reader's strength (0.2 to 1 in Settings) and the recipe's `haptic.gain` scale every intensity | Resolver, `scale` |
| Low Power Mode: scale ceiling 0.7. Thermal 2 or above: no haptics. No hardware: none | Resolver |

## 4. Start, pause, live taps [V]

- `play(atHost:)`: `player.start(atTime: engine.currentTime + (origin - now))`, immediately if 2 ms or less ahead. Start accuracy is [U].
- `pause()`, `resume()` follow scene phase.
- `playLive(intensity:sharpness:)`: one transient on its own player, at the resolved scale, for gesture responses.

## 5. Failure [V]

`stoppedHandler` and `resetHandler` fire `onStopped` once. The rest of the show's touch is dropped, with no restart: a late buzz is worse than none. Picture and sound continue. Lowering the reader's strength by more than 0.25, or turning haptics off, mid-show stops the engine; raising it applies from the next show.

## 6. Not implemented [P]

| Item | Status |
|---|---|
| Named haptic profiles, sound-to-haptic profile links | Not built |
| `UIFeedbackGenerator` fallback | Deliberately none: it produces nothing where Core Haptics is unsupported |
| Pattern building off the main actor | Built on the main actor today (at most 28 events) |
| How the patterns feel, thermal cost, A/V/haptic alignment | Not evaluated on a device [U] |
