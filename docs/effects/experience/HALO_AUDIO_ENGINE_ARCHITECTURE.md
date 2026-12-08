# Halo Effects: Audio Engine Architecture

Tags: [V] verified from code, [P] planned, not implemented, [U] unmeasured (needs a physical device).

Part of the [Unified Experience Engine](HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md). Code: `Engine/EffectAudioEngine.swift` (iOS only), under `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`.

## 1. Model [V]

**Offline render, one buffer.** The show's cues are synthesised into one stereo `Float` buffer (44.1 kHz) off the main thread (`renderOffMain`, `@concurrent`), then played by one `AVAudioEngine` and one `AVAudioPlayerNode`. Buffer length is `duration + 0.45 s`, about 1.9 MB for a 5 s show. Rendering is deterministic: the same script gives the same samples.

```
recipe audio tracks ─┐
Swift choreography ──┴▶ EffectScript.cues ─▶ render (off main) ─▶ one buffer ─▶ AVAudioPlayerNode.play(at: host time)
```

| Aspect | Implemented |
|---|---|
| Sources | 52 procedural voices (`EffectScript.Cue.Kind`). No bundled assets |
| Per-cue controls | `intensity`, `pan` (equal power), `pitch` (0.25 to 4), per-cue `variation` seed |
| Schema 3 controls | Weighted `variants` (of voices), gain and timing jitter, pitch range, `envelope` (attack, release), `loop` with crossfade |
| Space | Four acoustic spaces (intimate, studio, outdoor, cathedral) as damped stereo echoes; `tanh` soft limiter |
| Volume | `gain` (resolved from the reader's volume, experience and recipe) sets `mainMixerNode.outputVolume`; `setGain` changes it live |
| Session | `.ambient` with `.mixWithOthers`: follows the Ring/Silent switch, never interrupts other audio |
| Gate | `init?` returns nil (silent) if other audio is playing or the session category is not ambient |

## 2. Start and sync [V]

`play(atHost:)` takes the session's clock origin, subtracts `AVAudioSession.outputLatency`, and schedules `player.play(at: AVAudioTime(hostTime:))`. If that time is less than 2 ms ahead it plays at once. Real latency compensation accuracy is [U]. See [Multimodal Timeline Design](HALO_MULTIMODAL_TIMELINE_DESIGN.md).

## 3. Variation [V]

The instance variation scales each cue at creation: intensity by `audioLevel(e) = e^0.8`, pitch by `audioPitch(e) = e^-0.15` (bigger moments sound a touch deeper), where `e` is that moment's event energy. Recipe jitter draws come from the `audio` stream. See [Procedural Variation](HALO_PROCEDURAL_VARIATION_SPECIFICATION.md).

## 4. Lifecycle and failure [V]

| Event | Behaviour |
|---|---|
| Scene inactive, active | `pause()`, `resume()` of the show node and the live node |
| Interruption, media-services reset, `AVAudioEngineConfigurationChange`, route change with `oldDeviceUnavailable` | `stop()`, `onStopped` fires once; **no resume**. Picture and touch continue |
| Reader turns sound off, or volume to zero, mid-show | Session stops the engine at once; volume changes call `setGain` |
| Reader turns sound on mid-show | Applies from the next show |
| Natural end | 600 ms tail, then `stop()` |
| Cancelled | `stop()` at once |

One engine per show. Shows are serialised by `EffectPlaybackCoordinator` (queue limit 3, in FeatureTimeline), so one engine plus a previous tail at most.

## 5. Interaction sounds [V]

`playLive(_:)` renders one cue (0.6 s window) off the main thread and plays it on a second node, attached on first use, so it never queues behind the show buffer.

## 6. Not implemented [P]

| Item | Status |
|---|---|
| Bundled assets (CAF/AAC), decode cache, `asset` and `rate` recipe fields | Not built. Realism is limited to synthesis |
| Sound profiles (named reusable sets) | Not built |
| Spatial or binaural audio | Not built; stereo pan only (kept on purpose: short overlays on a phone speaker) |
| Role-based mixing (ducking ambient under impacts) | `role` is parsed, not used |
| Building audio in parallel with the script | Sequential today (script, then audio) |
| Render budget (< 40 ms for 5 s, an earlier target) | Not measured [U] |
| Shared or pre-warmed engine | Not built; engine creation cost not measured [U] |
