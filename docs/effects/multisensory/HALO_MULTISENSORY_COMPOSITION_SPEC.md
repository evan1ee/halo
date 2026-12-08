# Halo Effects: Multisensory Experience Engine — Composition Spec

Tags: [V] verified from code, [R] recommendation.

> **Status (2026-12-09):** the engine described here is now built as the [Unified Experience Engine](../experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md) (index: [experience/README](../experience/README.md)). Where this page differs from the code, the experience docs describe what is implemented. Items marked [R] below are proposals: treat them as unbuilt unless the experience docs say otherwise.

## 1. What the Multisensory Experience Engine is

It is **one experience, authored once, felt three ways**: picture, sound and touch. It is not a new runtime. It is the coordinating layer over three engines that already exist:

| Sense | Engine | Status |
|---|---|---|
| Picture | `EffectScript` + `EffectRenderer` (+ Light & Surface passes) | Exists [V], extended in this branch |
| Sound | `EffectAudioEngine` (offline render, one player node) | Exists [V]. Target: [Audio Engine Architecture](../experience/HALO_AUDIO_ENGINE_ARCHITECTURE.md) |
| Touch | `EffectHapticsEngine` (one Core Haptics pattern) | Exists [V]. Target: [Haptics Engine Architecture](../experience/HALO_HAPTICS_ENGINE_ARCHITECTURE.md) |

The coordinating layer is `EffectPlayer.run` [V]. It already builds all three from one script and starts them together. The engine adds three things:
1. **One timeline**: `EffectTimeline` acts and beats, read by every sense ([Multimodal Timeline Design](../experience/HALO_MULTIMODAL_TIMELINE_DESIGN.md)).
2. **One recipe**: `audio` and `haptic` blocks beside the visual blocks ([Experience Recipe Specification](../experience/HALO_EXPERIENCE_RECIPE_SPECIFICATION.md)).
3. **One policy**: which senses play, at what strength, given the user's settings, the device and its state ([Performance & Compatibility](HALO_MULTISENSORY_PERFORMANCE_AND_COMPATIBILITY.md)).

```
Recipe (platform-independent)
   │  compose (build time, off main)
   ▼
EffectScript ── timeline (acts, beats, remap) ──┬── visual particles + passes ─▶ Canvas / shaders
                                                ├── audio events ─▶ EffectAudioEngine (offline buffer)
                                                └── haptic events ─▶ EffectHapticsEngine (one pattern)
   │  policy: settings × device × state → which senses, what strength
   ▼
EffectPlayer: one start instant t0 → each sense runs on its own clock
```

## 2. Composition rules [R]

1. **Picture is the anchor.** Every effect must read fully with sound and touch off. That is the default when the phone is silent or haptics are disabled [V: the `effectSound` / `effectHaptics` settings].
2. **Each sense says something different.** Sound gives space and material (whoosh, crackle, ring). Touch gives mass and the moment (impact, rumble). Don't duplicate a sound as a buzz on every event: touch marks the 1–3 moments that matter.
3. **Senses share beats, not samples.** Align onsets to timeline beats. Never derive one sense's waveform from another's frames.
4. **Strength follows the act.** Buildup, then impact, then release. Sound and touch intensities follow the act curve, and the impact carries the peak in all three.
5. **Silence is designed.** A beat of silence and stillness before the impact makes the impact land harder. Author it on the timeline.
6. **Any subset is valid.** Every combination is a correct experience: picture only, picture + sound, picture + touch, or all three.

## 3. Reference compositions [R]

### Portal (≈ 3.2 s)

| Act | Picture | Sound | Touch |
|---|---|---|---|
| `open` 0–0.8 s | Swirl pass ramps, ring grows | Rising charge (`buildup`), pan follows the ring | Ramp 0.1→0.5, soft |
| `hold` 0.8–2.4 s | Ring holds; sparks orbit (Field & Flow vortex) | Ambient loop 0.35 gain, crossfaded | One light pulse at mid-hold (optional) |
| beat `flare` 1.6 s | Lens pass peak, sparks burst | Bright `chime` + low `boom` | Impact, medium |
| `close` 2.4–3.2 s | Ring collapses; dissolve | Reversed swell, tail into silence | Fading ramp 0.4→0 |

### Explosion (≈ 2.5 s)

| Act | Picture | Sound | Touch |
|---|---|---|---|
| `fuse` 0–0.4 s | Ember flicker | Crackle, quiet | — (silence before impact) |
| beat `blast` 0.4 s | Shockwave pass, fragments (Shape & Growth), flash | `bang` with variants, gain 0.95 | Impact, heavy |
| `burn` 0.4–1.8 s | Combustion fire, smoke | Rumble bed, debris ticks with jitter | Rumble decaying over 0.6 s |
| `settle` 1.8–2.5 s | Smoke drifts; Environment accumulate | Tail, outdoor space echo | — |

### Black hole (≈ 4 s)
- **Picture:** the lens pass grows; particles spiral on a vortex track.
- **Sound:** a low drone that drops in pitch through the act, with no impact. Absence is the point.
- **Touch:** one long rumble ramp, then a single soft impact at collapse.

### Disintegration (≈ 3 s)
- **Picture:** the dissolve pass sweeps; fragments are released in sweep order.
- **Sound:** granular `sand` ticks timed to the fragment release, panned by x.
- **Touch:** a tapered `pattern` of light taps, about 6, thinned by the comfort policy.

## 4. Degradation matrix [R]

| Condition | Picture | Sound | Touch |
|---|---|---|---|
| Settings: sound off | Full | None | Unchanged |
| Settings: haptics off | Full | Unchanged | None |
| Other audio playing | Full | None [V: `.ambient` skip] | Unchanged |
| No haptic hardware (iPad) | Full | Unchanged | None [V: capability check] |
| Low Power | Tier mobile | Full | ×0.7, optional events dropped |
| Thermal serious | Tier mobile | Full | None |
| Thermal critical | No show [built in this branch] | None | None |
| Audio interruption mid-show | Continues | Stops | Continues |
| Haptic server reset mid-show | Continues | Continues | Stops |

## 5. Acceptance for a multisensory effect [R]

- Plays correctly in all four combinations: picture only, +sound, +touch, all.
- Audio and haptic onsets land on their timeline beats (test, within one audio sample).
- The haptic track stays within the comfort budget after dropping optional events.
- Adding or changing an audio or haptic block changes no visual hash (golden test).
- A device listening pass happens before shipping [U: needs a person].
