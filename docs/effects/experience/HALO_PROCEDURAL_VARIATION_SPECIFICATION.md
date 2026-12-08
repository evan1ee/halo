# Halo Effects: Procedural Variation Specification

Tags: [V] verified from code. Code: `Experience/EffectVariation.swift`, `Engine/EffectStage.swift` (streams), `Engine/EffectRenderer.swift` (`organic`).

**Randomize at creation, deterministic at playback.** An instance seed is drawn at send time and carried in the event. The same seed gives the same experience on every replay (and, once a second core exists, every platform). Everything that varies derives from that seed.

## 1. Five levels [V]

The code does not name these; this is how the document organises what exists.

| Level | What varies | Drawn from | Where |
|---|---|---|---|
| 1. Instance | Energy, hue, warmth, wind (x, y), flicker amount and rate | `playback` stream, six draws in a fixed order | `EffectVariation.make` |
| 2. Event | Each moment's energy around the instance's | `event` stream keyed by the moment's 30 ms time slot | `eventEnergy(at:)` |
| 3. Temporal | Soft kinds (flame, smoke, glow, bokeh, orb) breathe in size | Seeded value noise of show time, 2 octaves | `temporal(at:index:)`, `organic()` in the renderer |
| 4. Spatial | Non-grid placement of points | Caller's unit draws (golden-angle spiral plus jitter) | `EffectDistribution.disc`, used by `ShapeGrowthModule` |
| 5. Modality | Sound variants, pitch, gain and timing; haptic intensity and timing; gesture responses | `audio`, `haptic`, `interaction` streams | `performExperience`, `EffectInteraction` |

## 2. Streams and salts [V]

Streams are `EffectNoise.derive(seed, salt)` fed to `SplitMix`. A stream's draws never depend on another's.

| Stream | Salt | Used for |
|---|---|---|
| visual | (the stage's own `random`) | Every particle draw of the composition |
| playback | `0x9A7B` | Instance variation |
| event | `0xE7E7` (then derived again with the slot) | Per-moment energy |
| temporal | `0x7E39` | The noise seed (`temporalSeed`) |
| audio | `0xA0D1` | `EffectStage.Stream.audio` |
| haptic | `0x4A71` | `EffectStage.Stream.haptic` |
| interaction | `0x1A7E + index` | One stream per gesture response |

`EffectVariation.make` always makes six draws, whatever the profile, so changing a profile moves only what it changes.

## 3. Profiles, bounds and ceilings [V]

`EffectVariationProfile` families, picked by what the effect depicts (`family(of:)`, by id words), then overridden by the recipe's `variation` block and clamped:

| Family | Energy | Event jitter | Hue (deg) | Warmth | Wind | Flicker |
|---|---|---|---|---|---|---|
| neutral | 1 to 1 | 0 | 0 | 0 | 0 | 0 |
| standard | 0.9 to 1.1 | 0.08 | 6 | 0.06 | 0 | 0 |
| fire | 0.88 to 1.12 | 0.10 | 4 | 0.10 | 14 | 0.14 at 2.4 Hz |
| smoke | 0.9 to 1.1 | 0.06 | 3 | 0.04 | 22 | 0.10 at 0.7 |
| cosmic | 0.88 to 1.12 | 0.08 | 10 | 0.05 | 0 | 0.06 at 0.5 |
| weather | 0.85 to 1.15 | 0.10 | 3 | 0.03 | 30 | 0.04 at 0.8 |
| celebration | 0.9 to 1.12 | 0.12 | 8 | 0.05 | 8 | 0.03 at 1.2 |
| symbolic | 0.92 to 1.08 | 0.06 | 0 | 0 | 6 | 0 (colour and flicker invariant) |

**Hard ceilings** (a recipe cannot exceed them): energy 0.75 to 1.25, event jitter 0.2, hue 15 degrees, warmth 0.15, wind 60, flicker 0.3, flicker rate 4. A profile can list `invariant` members (`color`, `energy`, `wind`, `flicker`) that never vary. Recipe event jitter has its own ceilings: pitch 0.12, timing 0.03 s, gain 0.25 ([Recipe Specification](HALO_EXPERIENCE_RECIPE_SPECIFICATION.md)).

## 4. Event energy and response curves [V]

Each moment's energy `e` is read by everything that happens then, so a burst, its boom, its impact and its flash agree. Slot: `round(time / 0.03)`, so the value never depends on how many events came before. Each modality reads `e` through its own curve:

| Modality | Curve |
|---|---|
| Visual speed | `sqrt(e)` |
| Flash strength | `e` |
| Audio level | `e^0.8` |
| Audio pitch | `e^-0.15` |
| Haptic level | `e^1.2` |
| Shakes and pass strength | `e` |

## 5. Invariants [V]

Timing, counts, shapes and the message never vary. `catalogueIdentity` checks every registry effect with its own profile against the unvaried script: particle count, duration, particle delays, cue and haptic times and the cost budget are equal, and a text message keeps its targets. `EffectScript` defaults to the neutral variation (`isNeutral`), which skips application entirely, so existing goldens and tests built without a variation are unchanged. Playback through `ExperienceSession` always applies the seeded variation of the effect's profile.

## 6. Serialization [V]

`EffectVariation` is `Codable` and versioned (`currentVersion = 1`). A stored variation with another version, or another seed, is re-derived, never mixed. A JSON round trip is exact.

## 7. Twelve properties and their tests [V]

All in `EffectVariationTests.swift` unless noted.

| # | Property | Test |
|---|---|---|
| 1 | Different instances differ | `creation` |
| 2 | The same seed reproduces its configuration | `creation` |
| 3 | Temporal value depends on seed and show time only | `frameRateIndependent` |
| 4 | A profile change moves only what it changes | `independentStreams` |
| 5 | Adding a sound never moves a particle | `independentStreams`; `streamsIndependent` (`ExperienceEngineTests`) |
| 6 | An event's energy depends only on seed and slot | `eventVariation` |
| 7 | Continuity: no frame-to-frame jumps | `continuity` |
| 8 | Spatial placement is even without being a grid | `spatial` |
| 9 | One moment's energy moves picture, sound and touch together | `crossModal` |
| 10 | Artistic boundaries and hard ceilings | `boundaries` |
| 11 | Frame-rate independence | `frameRateIndependent` |
| 12 | Serialization round trip | `serialization` |

Related: `catalogueIdentity` (every effect, every family), `profiles` (family selection and recipe override), `replay` (a fixed seed replays exactly), and `conformance` ([cross-platform vectors](HALO_CROSS_PLATFORM_EXPERIENCE_CORE.md)). The file holds 13 `@Test` functions.
