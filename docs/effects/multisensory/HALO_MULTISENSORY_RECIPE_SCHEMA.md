# Halo Effects: Multisensory Recipe Schema

Tags: **[V]** verified from code, **[R]** recommendation.

This extends the recipe format (`Engine/EffectRecipe.swift`) and the cinematic keys of schema 2 ([Cinematic Recipe Specification](../cinematic/HALO_CINEMATIC_RECIPE_SPECIFICATION.md)). Recipes never name AVAudioEngine or Core Haptics types. Platform adapters (`EffectAudioEngine`, `EffectHapticsEngine`) translate.

## 1. What exists [V]

| Key | Fields |
|---|---|
| `space` | `intimate`, `studio`, `outdoor`, `cathedral` |
| `cues[]` | `t`, `kind` (one of 52 procedural voices), `intensity`, `x` (pan), `pitch` |
| `motifs[]` | `kind`, `x`, `notes: [[t, pitch, intensity]]` |
| `haptics[]` | `t`, `kind` (`tap`, `thud`, `swell`, `flutter`, `pulse`), `intensity`, `sharpness`, `duration` |

These stay valid and unchanged. Schema 3 adds the blocks below. A recipe without them plays exactly as before.

## 2. Audio tracks (schema 3) [R]

```json
"audio": {
  "optional": true,
  "tracks": [
    {"id": "charge", "role": "buildup",
     "events": [{"t": {"act": "open", "u": 0}, "sound": "energy.charge", "gain": 0.7, "gainJitter": 0.1,
                 "pitch": [0.95, 1.05], "envelope": {"attack": 0.4, "release": 0.2}, "x": 0.5}]},
    {"id": "bed", "role": "ambient",
     "events": [{"t": {"act": "hold", "u": 0}, "sound": "ambient.portal", "gain": 0.35,
                 "loop": {"until": {"act": "close", "u": 0.5}, "crossfade": 0.02}, "envelope": {"attack": 0.3, "release": 0.5}}]},
    {"id": "hit", "events": [{"t": {"at": "flare"}, "sound": {"variants": [{"voice": "bang", "weight": 2},
                                                                           {"asset": "impact_energy_01", "weight": 1}]},
                              "gain": 0.9, "timingJitter": 0.01}]}
  ]
}
```

| Field | Meaning |
|---|---|
| `t` | A time: seconds or a timeline reference |
| `sound` | A profile name, a `{"voice": …}` (procedural), an `{"asset": …}` (bundled), or `{"variants": [{…, "weight": w}]}` |
| `gain`, `gainJitter` | Linear gain 0–1; ± seeded variation |
| `pitch` | A number or `[low, high]`, drawn per event |
| `rate` | Playback rate for assets (default 1). Pitch and rate are separate only for procedural voices |
| `envelope` | `attack`, `hold`, `release` in seconds, or `curve` (a parameter curve, as for passes) |
| `loop` | `until` (time) or `count`, plus `crossfade` |
| `x` | Pan as a screen fraction, or `{"follow": "shapes.0"}` to sit where a block is at `t` |
| `timingJitter` | ± seconds, seeded, clamped to keep event order |
| `role` | `impact`, `buildup`, `ambient`, `detail`: a mixing hint (ambient ducks under impacts) |

## 3. Haptic tracks (schema 3) [R]

```json
"haptic": {
  "optional": true,
  "tracks": [
    {"events": [{"t": {"act": "open", "u": 0}, "kind": "ramp", "from": 0.1, "to": 0.6, "duration": 0.55, "sharpness": 0.2},
                {"t": {"at": "flare"}, "kind": "impact", "style": "heavy", "intensity": [0.8, 0.95]},
                {"t": {"act": "hold", "u": 0.5}, "kind": "pulse", "intensity": 0.25, "duration": 0.2, "optional": true}]}
  ],
  "fromCues": true
}
```

| Field | Meaning |
|---|---|
| `kind` | Existing five kinds, plus `impact`, `rumble`, `ramp`, `pattern` |
| `intensity`, `sharpness` | A number or `[low, high]` (seeded) |
| `style` | `impact` presets: `light`, `medium`, `heavy`, `rigid`, `soft` |
| `every`, `count` | `pattern` repetition (tapered by the comfort policy) |
| `optional` (per event) | Dropped first when the comfort budget is exceeded |
| `fromCues` | Keep deriving beats from audio cues (default true, matching today [V]) |

## 4. Capability and optionality [R]

```json
"requires": {"audio": "optional", "haptics": "optional", "hapticsContinuous": "preferred"}
```

- `optional` / `preferred`: the effect plays fully without the capability. Every shipped effect must be `optional` for both.
- There is **no `required` value**. Sound and vibration are never mandatory (the user's settings always win).
- `preferred` only orders what degrades last.

## 5. Randomization and determinism [R]

- Audio and haptic draws come from **derived streams**: `EffectNoise.derive(seed, salt)`, with salt `"audio"` or `"haptic"` plus the track index. They never consume the visual random stream, so adding a sound never moves a particle. This follows the rule already used for passes in schema 2.
- Existing `cues` keep drawing one `variation` number each from the main stream [V], unchanged.
- **Variation preserves identity:** jitter ranges are bounded by the validator (pitch within ±12%, timing within ±30 ms, gain within ±25%). An impact cannot drift off its beat.

## 6. Validation (book refuses on failure) [R]

- Unknown profile, voice, asset or haptic kind.
- Unknown timeline label.
- Jitter outside the bounds.
- A haptic track over the comfort budget *after* dropping optional events.
- An asset with no procedural fallback in its profile.
