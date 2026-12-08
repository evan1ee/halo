# Halo Effects: Audio Engine Architecture

Tags: **[V]** verified from code, **[R]** recommendation, **[U]** unverified (needs a device measurement).
Part of the **Multisensory Experience Engine**: picture, sound and touch authored once on one timeline. See the [Composition Spec](HALO_MULTISENSORY_COMPOSITION_SPEC.md).


Effect code lives in `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/` unless another root is named.

This extends the existing audio engine; it does not replace it. Halo already has an independent, working audio subsystem. The task is to widen what it can say (assets, variation, envelopes, beds) and harden its lifecycle, without moving it into a new framework.

## 1. What exists [V]

`Engine/EffectAudioEngine.swift` (754 lines):

| Aspect | Today | Evidence |
|---|---|---|
| Model | **Offline render.** The show's cues are synthesised into one stereo `[Float]` buffer, off the main thread, before the show starts | `renderOffMain`, `render(_:duration:space:)` |
| Playback | One `AVAudioEngine` + one `AVAudioPlayerNode`; the buffer is scheduled whole, then `play()` | `init?(script:)`, `start(_:)`, `play()` |
| Sounds | 52 procedural cue kinds (boom, bang, pop, crackle, launch, chime, harp, thunder, rain…); **no bundled assets** | `voice(_:noise:)`, `EffectScript.Cue.Kind` |
| Variation | Per-cue `variation` seed (SplitMix), `pitch` 0.25–4, `intensity`, `pan` | `EffectStage.cue(_:at:intensity:x:pitch:)` |
| Space | Four acoustic spaces (intimate, studio, outdoor, cathedral) as damped stereo echoes; a `tanh` soft limiter on the mix | `render`, `echo` |
| Session | `.ambient` with `.mixWithOthers`: follows the Ring/Silent switch and never interrupts other audio. Returns `nil` (no sound) if other audio is playing or Halo's own voice/video session is active | `init?(script:)` |
| Preference | Global on/off, "Effect sounds" | `FeatureSettings/SettingsSubpages.swift:300`, `FeatureTimeline/EffectViews.swift:503` (paths under `Sources/`) |
| Ending | 600 ms tail after the picture, then `stop()`; cancelled shows stop at once | `EffectPlayer.run` |

**Strengths to keep:**
- **Deterministic.** Same seed, same samples; testable (`EffectScriptTests` checks sound is audible, never clips, and is silent before the first cue).
- **Sample-accurate within the show.** All cues sit in one buffer, so there is no runtime scheduling jitter between sounds.
- **No frame-loop coupling.** Audio is never touched by the renderer.

**Gaps:**
- No bundled assets, so realism is capped by synthesis (explosions, water, crowds).
- No per-event gain envelope beyond each voice's built-in shape.
- No looping beds.
- No weighted variant selection.
- No volume preference.
- No interruption or route-change handling while a show plays [V: no observers].
- `play()` starts "now", not at a shared host time [V].

## 2. Target architecture [R]

**Keep offline render as the core.** Shows are at most 5 s (`EffectPlayer.maximumDuration` [V]). Rendering the whole show to one buffer is cheap: about 1.9 MB of stereo float32 for 5.45 s. It is also deterministic and testable, and it needs no voice management. Streaming and per-event nodes add latency and failure modes with no audible gain at this length.

```mermaid
flowchart LR
  R[Recipe audio tracks] --> C[Compose: EffectStage]
  S[Swift choreography cues] --> C
  C --> SC[script.cues + script.audioEvents]
  SC --> M[Offline mixer, off main]
  A[(Asset cache: decoded PCM)] --> M
  V[Procedural voices: existing 52] --> M
  M --> B[One stereo buffer]
  B --> P[AVAudioPlayerNode.play at shared host time]
  P --> O[Output]
```

### 2.1 Sound sources

| Source | Use | Notes |
|---|---|---|
| **Procedural voice** (exists) | Booms, chimes, plucks, wind, whooshes: anything synthesis does convincingly | The 52 kinds stay; new kinds stay in Swift, never in JSON |
| **Bundled asset** (new) | Textures synthesis does badly: water splash, glass, crowd, realistic explosion debris | CAF/AAC in `Resources/EffectSounds/`, decoded once into a small LRU cache (cap 8 MB). `AVAudioFile` read into PCM at 44.1 kHz. **No new dependency** (AVFoundation is a system framework). Each asset must be licensed and recorded in the existing OSS/asset licence register |

Rule [R]: an asset is added only when a reviewer confirms that procedural synthesis falls short for that sound. Effects must keep a procedural fallback (§4).

### 2.2 Per-event controls, applied in the offline mix

These are added to the event model (the [Recipe Schema](HALO_MULTISENSORY_RECIPE_SCHEMA.md) gives the JSON):

| Control | Implementation |
|---|---|
| Gain, gain variation | Multiply; seeded draw |
| Pitch / playback rate | Resampling (linear interpolation) for assets; existing `pitch` for voices |
| Fade in / out, envelope | Attack/hold/release multiplier over the event's samples |
| Looping | Repeat the source over `[start, end)` with crossfades of 10–20 ms; ends with the show or an explicit `until` time |
| Pan / spatial position | Existing equal-power pan; position can follow a particle's x at the event time |
| Timing variation | Seeded offset within ± `jitter` seconds, clamped so ordered events stay ordered |
| Weighted variants | Seeded weighted pick among sources |

### 2.3 Spatial audio

**Keep stereo pan [R].** Effects are short overlays heard mostly on the phone speaker, where binaural rendering (`AVAudioEnvironmentNode` HRTF) brings little, and it adds per-source nodes that break the single-buffer model. Revisit only for headphone-specific effects, as a Tier-3 native extension.

### 2.4 Lifecycle and session [R]

1. **Build:** render off main, as now.
2. **Arm:** set `.ambient` + `.mixWithOthers` (unchanged), attach the node, schedule the buffer, start the engine.
3. **Play:** `player.play(at: AVAudioTime(hostTime: t0))`, where `t0` is the shared start instant chosen by the player ([Synchronization](HALO_MULTISENSORY_SYNCHRONIZATION_STRATEGY.md)).
4. **Interrupt:** observe `AVAudioSession.interruptionNotification`, `routeChangeNotification` (old device unavailable) and `AVAudioEngineConfigurationChange`.
   - On any of them, stop the show's audio and do not resume. A 5 s show resumed after an interruption is worse than silence.
   - The picture continues.
5. **Background:** stop on scene-phase change to background. `.ambient` is silenced there anyway.
6. **End:** keep the 600 ms tail, then `stop()` and release the engine. One engine per show, as today. Measure creation cost before considering a shared engine [U].

### 2.5 Concurrency

Shows are serialised by `EffectPlaybackCoordinator`:
- full-screen effects play one at a time;
- at most 3 are queued [V: `FeatureTimeline/EffectPlaybackCoordinator.swift:11,23`].

So at most one effect audio engine runs, plus the 600 ms tail of the previous one. No voice-stealing policy is needed. Within a show, event count is bounded by the mix, not by voices.

## 3. User controls [R]

| Control | Exists? | Plan |
|---|---|---|
| Sound on/off | Yes [V] | Unchanged |
| Effect volume (0–100%) | No | Scalar on the mix before the limiter; stored next to `effectSound` |
| Ring/Silent switch | Yes, via `.ambient` [V] | Unchanged; never use `.playback` for effects |
| Other audio playing | Yes, skips sound [V] | Unchanged |
| Per-effect audio | No | Recipe `audio.optional` (default true); an effect may not demand sound |

## 4. Reusable sound profiles [R]

A **sound profile** is a named, reusable set of variants plus controls ("impact.heavy", "energy.charge", "ambient.portal"). It lives in a profile file next to the recipes, so many effects share one tuned sound. Every profile has a procedural default. Assets are optional upgrades to a profile, so removing an asset never silences an effect.
