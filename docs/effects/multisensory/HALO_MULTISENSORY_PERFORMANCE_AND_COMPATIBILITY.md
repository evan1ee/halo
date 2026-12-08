# Halo Effects: Multisensory Performance & Compatibility

Tags: [V] verified from code, [R] recommendation, [U] unverified (needs device measurement).

> **Status (2026-12-09):** the engine described here is now built as the [Unified Experience Engine](../experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md) (index: [experience/README](../experience/README.md)). Where this page differs from the code, the experience docs describe what is implemented. Items marked [R] below are proposals: treat them as unbuilt unless the experience docs say otherwise.

This is the policy layer of the [Multisensory Experience Engine](HALO_MULTISENSORY_COMPOSITION_SPEC.md): what each sense costs, and when it plays.

## 1. Cost today [V]

| Item | Cost | Source |
|---|---|---|
| Audio buffer | (duration + 0.45 s) × 44.1 kHz × 2 ch × Float32. A 5 s show is **≈ 1.9 MB**, freed after the show | `EffectAudioEngine` |
| Audio render | Offline, `@concurrent`, off main. Runs once per show before start | `EffectAudioEngine` |
| Audio playback | One `AVAudioPlayerNode`, one buffer. Near-zero CPU while playing | `EffectAudioEngine` |
| Haptic pattern | ≤ 28 events, one `CHHapticPattern` | `EffectHapticsEngine.limit` |
| Concurrency | One full-screen show at a time; queue limit 3 | `EffectPlaybackCoordinator` |
| Render-loop coupling | **None**: neither engine is touched per frame | `EffectPlayer` |

**Targets** [R]:
- **Audio render** < 40 ms for a 5 s show on iPhone 12 [U]. It delays the start, so it is measured with the script build.
- **Asset cache** ≤ 8 MB LRU, decoded once.
- **Peak extra memory per show** ≤ 4 MB (buffer + decoded assets in use).

## 2. Startup latency [R]

Start = script build + audio render + pattern build + engine start (+ `lead`, see the [Multimodal Timeline Design](../experience/HALO_MULTIMODAL_TIMELINE_DESIGN.md)).
- Build audio and haptics **in parallel** with the script; all three are pure. Today audio and haptics are built after the script [V: sequential `await`].
- Keep the audio engine *prepared* while the timeline screen is visible, and stop it on leave. A cold `AVAudioEngine.start()` costs tens of ms [U].
- If audio render exceeds its budget (old device, long show), **start the picture without sound** rather than delay the picture.

## 3. Audio-session compatibility [V → R]

| Situation | Today [V] | Target [R] |
|---|---|---|
| Category | `.ambient` + `.mixWithOthers`: respects the silent switch, never interrupts music | Keep |
| Other audio playing | Show is silent | Keep (never duck the user's music for an effect) |
| Phone call / Siri / alarm interruption | Not observed | Observe `interruptionNotification`; stop audio, no resume |
| Route change (AirPods out) | Not observed | Stop audio on `oldDeviceUnavailable` |
| Engine config change | Not observed | Stop. The next show rebuilds |
| App backgrounded | View gone, so the show stops | Also stop the engine explicitly; no background audio mode |
| Bluetooth output latency | Not compensated | Subtract `outputLatency` in `play(at:)` |

## 4. Haptics compatibility [V → R]

| Situation | Today [V] | Target [R] |
|---|---|---|
| No haptic hardware (iPad, Mac) | Skipped via `capabilitiesForHardware` | Keep. No `UIFeedbackGenerator` fallback (different timing model) |
| Engine reset / stopped | No handlers | `resetHandler` / `stoppedHandler` → drop the pattern, no resume |
| Audio + haptics | `playsHapticsOnly` | Keep; haptics never drive the audio session |
| Comfort | Spacing 0.08 / 0.045 s, limit 28 | Plus a continuous-energy cap of 1.2 and a repeat taper |
| User preference | On / off | Off / Light (×0.5) / Normal |

## 5. Device state policy [R]

One function decides it: `EffectSenses.plan(settings, device, state) → (picture tier, audio on, haptic scale)`. It sits beside `EffectQuality.tier`, which this branch adds.

| State | Picture | Audio | Haptics |
|---|---|---|---|
| Normal | Tier by GPU family | On if allowed | ×1 |
| Low Power | Mobile tier | On | ×0.7, optional events dropped |
| Thermal fair | One tier lower | On | ×1 |
| Thermal serious | Mobile tier | On | Off (the Taptic Engine adds heat and draws power) |
| Thermal critical | No show | — | — |
| VoiceOver running | Unchanged | On | On; the show's announcement is unaffected |
| Reduce Motion | Existing reduced path | On | ×0.5. Motion-sensitive users often dislike strong buzz too [R: needs a design decision] |

## 6. Assets [R]

- Format: CAF (LPCM) for clips under 1 s, AAC for loops. Mono unless the asset is a true stereo image.
- Bundled in `HaloDesignSystem` resources. No downloads. Total ≤ 3 MB compressed for the first wave.
- Each asset lists licence and source in a register (as for the OSS licence doc). Each has a procedural fallback voice, so a missing asset never silences a beat.
- **No new dependencies.** AVFoundation and Core Haptics are already used [V].

## 7. Testing [R]

| Test | Kind |
|---|---|
| Audio buffer length and onset times match the timeline | Unit (offline render is deterministic) |
| Haptic pattern event times and the comfort cap | Unit |
| Audio and haptic blocks don't change visual golden hashes | Golden |
| Interruption and reset handlers stop without crash | Unit with injected notifications |
| A/V and haptic skew | Device: high-speed video + contact mic [U] |
| Thermal and Low Power behaviour | Device |

## 8. Web (deferred)

Web Audio and the Vibration API can follow the same recipe once the iOS-first effect count reaches 500. The recipe schema has no iOS types, so nothing here blocks that.
