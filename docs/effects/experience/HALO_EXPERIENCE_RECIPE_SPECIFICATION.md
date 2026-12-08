# Halo Effects: Experience Recipe Specification (schema 3)

Tags: [V] verified from code, [P] planned, not implemented.

Schema 3 adds the experience layer to the recipe format (`Engine/EffectRecipe.swift`, `Engine/EffectRecipe+Experience.swift`; `supportedSchema = 3`). Schema 2 (cinematic) keys: [Cinematic Recipe Specification](../cinematic/HALO_CINEMATIC_RECIPE_SPECIFICATION.md). Recipes name sounds and feelings, never AVAudioEngine or Core Haptics types. Every schema 3 key is optional; a recipe without them plays as before. Experience keys in a recipe with `schema` below 3 fail validation.

## 1. Keys [V]

| Key | Content |
|---|---|
| Identity | `name`, `version`, `category`, `summary`, `loop` (only `once` is valid) |
| `audio` | `gain` (recipe mix, 0 to 1) and `tracks[]` of `events[]` |
| `haptic` | `gain` and `tracks[]` of `events[]` |
| `interaction[]` | Gesture responses |
| `variation` | Jitter bounds and the instance profile |
| `quality` | `poster`: the Reduce Motion still, as a time reference |
| `requires` | `audio`, `haptics`: `optional` or `preferred`. There is no `required` |

Times (`t`, `loop.until`, `poster`) are a number of seconds, `{"at": beat, "offset": s}` or `{"act": id, "u": 0..1}`, resolved against the recipe's `timeline` (`EffectTimeRef`).

## 2. Audio events [V]

| Field | Meaning |
|---|---|
| `t` | Time reference |
| `sound` | One of the 52 procedural voices (`EffectScript.Cue.Kind` names) |
| `variants[]` | `{sound, weight}`; one is picked by weight from the audio stream |
| `gain`, `gainJitter` | Level (default 0.8), times intensity loudness; jitter is a ± fraction |
| `pitch` | A number or `[low, high]`, drawn per event |
| `timingJitter` | ± seconds |
| `x` | Pan as a screen fraction (default 0.5) |
| `envelope` | `attack`, `release` seconds |
| `loop` | `until` (time reference) and `crossfade` (default 0.02 s) |
| track `role` | Mixing hint string: `impact`, `buildup`, `ambient`, `detail`. Not used by the mixer yet [P] |

## 3. Haptic events [V]

| Field | Meaning |
|---|---|
| `kind` | `tap`, `thud`, `swell`, `flutter`, `pulse` (existing) and `impact`, `rumble`, `ramp`, `pattern` |
| `style` | `impact` presets: `light`, `medium`, `heavy` (a thud), `rigid`, `soft` (a thud) |
| `intensity` | A number or `[low, high]`, drawn from the haptic stream |
| `sharpness`, `duration` | Per kind defaults |
| `every`, `count` | `pattern`: a tap every `every` s (at least 0.045), `count` times (1 to 8), each at 0.85 of the last |
| `timingJitter`, `optional` | Optional events are dropped first once the comfort budget is spent |

Mapping: `rumble` becomes a low-sharpness continuous pulse, `ramp` a swell. Cue-derived beats (boom, bang, heartbeat, …) are always added by the engine; there is no `fromCues` switch.

## 4. Interaction, variation, requirements [V]

- `interaction[]`: `on` (`tap`, `longPress`, `drag`), optional `layer` (particles at the finger), `sound`, `soundIntensity`, `haptic`, `sharpness`, `limit` (default 12).
- `variation`: `pitch`, `timing`, `gain` bounds for this recipe's events, and the instance profile: `profile` (a family name), `energy`, `eventJitter`, `hue`, `warmth`, `wind`, `flicker`, `flickerRate`, `invariant`. See [Procedural Variation](HALO_PROCEDURAL_VARIATION_SPECIFICATION.md).

## 5. Validation: `experienceProblems` [V]

The book refuses a recipe that has any of:
- experience keys with schema below 3, or an unknown `loop`;
- an unknown timeline label, sound, haptic kind, impact style, gesture or interaction layer kind;
- an audio event with no sound;
- jitter above the ceilings: pitch range wider than ± 0.12 (also capped by `variation.pitch`), `timingJitter` above 0.03 s, `gainJitter` above 0.25;
- continuous haptic energy (intensity × seconds, over `swell`, `pulse`, `rumble`, `ramp`) above **1.2** after setting aside optional events;
- an interaction with no layer, sound or haptic;
- an unknown variation profile or invariant, or an energy range that is not two ascending numbers;
- a `requires` value other than `optional` or `preferred`.

## 6. Determinism [V]

Sound and touch draw from `EffectStage.stream(.audio)` and `stream(.haptic)`, derived from the seed, so adding a sound or a buzz never moves a particle. Every audio event draws the same five numbers whatever it uses, so editing one never shifts the next. Interaction responses use `stream(.interaction, index)`.

## 7. Full example: Portal [V]

From `ExperienceBook.swift` (test target; one of 8 representative experiences, validated and composed at all three tiers by `ExperienceEngineTests`):

```json
{"id": "xp_portal", "schema": 3, "name": "Portal", "version": 1, "category": "dimensional", "loop": "once",
 "space": "cathedral", "text": "fireworks", "layers": [], "cues": [], "haptics": [],
 "timeline": {"acts": [{"id": "open", "start": 0, "end": 0.8}, {"id": "hold", "start": 0.8, "end": 2.4},
                       {"id": "close", "start": 2.4, "end": 3.2}], "beats": [{"id": "flare", "t": 1.6}]},
 "shapes": [{"shape": "ring", "at": [0.5, 0.45], "width": 8, "colors": [[0.5, 0.3, 1], [0.2, 0.9, 1]], "name": "portal",
             "identity": true,
             "size": {"curve": [[{"act": "open"}, 0], [{"act": "open", "u": 1}, 120, "outBack"], [{"act": "close"}, 120],
                                [{"act": "close", "u": 1}, 0, "easeIn"]]}}],
 "fields": [{"layer": {"kind": "spark", "layer": "light", "count": 36, "colors": [[0.6, 0.5, 1]], "x": [0.3, 0.7],
                       "y": [0.3, 0.6], "delay": [0.1, 0.9], "life": [1.2, 2], "size": [1.5, 3]},
             "vortices": [{"at": [0.5, 0.45], "strength": 120, "radius": 160}]}],
 "passes": [{"pass": "swirl", "at": [0.5, 0.45], "radius": {"ref": "portal", "scale": 1.4},
             "strength": {"curve": [[0, 0], [{"at": "flare"}, 2.5, "easeIn"], [{"act": "close", "u": 1}, 0]]},
             "end": {"act": "close", "u": 1}}],
 "audio": {"tracks": [
   {"role": "buildup", "events": [{"t": {"act": "open"}, "sound": "padSwell", "gain": 0.6, "envelope": {"attack": 0.4}}]},
   {"role": "impact", "events": [{"t": {"at": "flare"}, "variants": [{"sound": "chime", "weight": 2}, {"sound": "crystalChoir"}],
                                  "gain": 0.8, "pitch": [0.95, 1.05]}]},
   {"role": "detail", "events": [{"t": {"act": "close"}, "sound": "swoosh", "gain": 0.5}]}]},
 "haptic": {"tracks": [{"events": [
   {"t": {"act": "open"}, "kind": "ramp", "intensity": 0.5, "duration": 0.7},
   {"t": {"at": "flare"}, "kind": "impact", "style": "medium"},
   {"t": {"act": "close"}, "kind": "ramp", "intensity": 0.3, "duration": 0.5, "optional": true}]}]},
 "interaction": [{"on": "tap", "layer": {"kind": "spark", "layer": "light", "count": 14, "colors": [[0.4, 0.9, 1]],
                                         "speed": [60, 160], "delay": 0, "life": [0.5, 0.9], "size": [1.5, 2.5]},
                  "sound": "sparklePing", "haptic": 0.4, "limit": 10}],
 "quality": {"poster": {"at": "flare"}}}
```

The test copy defines the `spark` layer once and reuses it; it is inlined here. Ramp energy: 0.5 × 0.7 + 0.3 × 0.5 = 0.50, under 1.2. This recipe has no `variation` or `requires` block, so it uses the cosmic family (`portal` in the id) and default requirements.

## 8. Not implemented [P]

- Bundled audio `asset` sources, `rate`, pan that follows a shape, and sound or haptic profiles.
- `audio.optional`, `fromCues` and `hapticsContinuous` (earlier proposals); the schema above is what the code accepts.
- Mixer behaviour for `role` (ducking ambient under impacts).
