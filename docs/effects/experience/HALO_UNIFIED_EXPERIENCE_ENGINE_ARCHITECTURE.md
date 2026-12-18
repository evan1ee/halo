# Halo Effects: Unified Experience Engine Architecture

Tags: [V] verified from code, [P] planned, not built. Index of the experience docs: [README](README.md).

Code root: `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`. Device validation of the engine has not been done; see the [Validation Report](HALO_EXPERIENCE_VALIDATION_REPORT.md).

## 1. What it is [V]

`ExperienceSession` (`Experience/ExperienceSession.swift`, `@MainActor @Observable`) plays one experience: picture, sound, touch and gesture responses, on one clock. It holds no domain logic. Each part stays in its own engine:

| Part | Owner | Notes |
|---|---|---|
| Picture | `EffectScript` + `EffectRenderer` | CPU SwiftUI `Canvas`, drawn as `f(script, t)`. The Metal renderer is not built |
| Sound | `EffectAudioEngine` | [Audio Engine](HALO_AUDIO_ENGINE_ARCHITECTURE.md) |
| Touch | `EffectHapticsEngine` | [Haptics Engine](HALO_HAPTICS_ENGINE_ARCHITECTURE.md) |
| Interaction | `EffectInteraction` (`Experience/`) | Tap, long press, drag. Adds a small response at the finger |
| Timeline | `EffectTimeline` (`Modules/EffectChoreography.swift`) | Named acts and beats, optional time remap |
| Preferences | `ExperiencePreferenceResolver` | [Preferences Specification](HALO_EXPERIENCE_PREFERENCES_SPECIFICATION.md) |
| Variation | `EffectVariation` | [Variation Specification](HALO_PROCEDURAL_VARIATION_SPECIFICATION.md) |

`EffectPlayer` (the SwiftUI view) owns a session, reports the system state, and forwards scene-phase, preference and Reduce Motion changes.

## 2. Lifecycle [V]

```
idle → preparing → playing ⇄ paused → finished
                         └──────────→ cancelled
```

`run(...)` does, in order:
1. Resolve modalities (first pass, to pick the visual tier and density). A nil visual ends the run as `finished` (critical heat).
2. Create the instance variation from the seed (or reuse a stored one with the same seed and version).
3. Build the `EffectScript` off the main actor (`@concurrent`).
4. Resolve again with the recipe's own mix (`script.defaults`; it can only lower).
5. Build audio and haptics, only for modalities that resolved non-nil.
6. Set the clock origin to `now + lead` (0.05 s), publish `phase = .playing`, start audio and haptics against that host time, call `onStart`.
7. Wait on show time (not wall time) until `script.duration`, so a pause postpones the end by its own length.
8. Release: haptics stop; audio stops at once if cancelled, after a 600 ms tail otherwise.

Cancellation returns `false`; the caller decides the meaning (a layout change restarts the task, a dismissal finishes).

## 3. Clock and sync [V]

One `ExperienceClock` (`Experience/ExperienceClock.swift`): monotonic host time (`CACurrentMediaTime`), pausable, origin shifted on resume. The picture reads `clock.showTime()` each frame; audio and haptics are scheduled ahead against `origin`; gestures are stamped from it. Details: [Multimodal Timeline Design](HALO_MULTIMODAL_TIMELINE_DESIGN.md).

## 4. Modality contract [V]

- Each modality is independent: a disabled or unsupported one resolves to nil and is **never prepared** (no audio render, no haptic engine). The picture plays without sound or touch.
- No modality reads another's state. They share the script, the timeline and the clock.
- Sound and touch are never required: `requires` accepts `optional` or `preferred` only.
- Each engine reports loss through `onStopped`; the session drops that modality and the others continue.

## 5. Failure handling [V]

| Situation | Picture | Sound | Touch |
|---|---|---|---|
| Audio interruption, media-services reset, engine configuration change, old route device removed | Continues | Stops, no resume | Continues |
| Haptic server stop or reset | Continues | Continues | Stops, no resume |
| App inactive (Control Center, alert) | Pauses | Pauses | Pauses |
| App active again | Resumes | Resumes | Resumes |
| Other audio playing, no haptic hardware, thermal 2+ (touch), thermal 3 (all) | Per resolver | Not prepared | Not prepared |
| Reduce Motion (system or Halo setting) | Still poster, dissolves in and out | Plays | Plays |
| Preferences change while playing | See [Preferences](HALO_EXPERIENCE_PREFERENCES_SPECIFICATION.md) | | |
| Cancelled | Cleared | Stops at once | Stops |

Audio is set up only when no other audio plays and the session category allows `.ambient`; otherwise `EffectAudioEngine.init` returns nil (silent).

## 6. Interaction [V]

`interact(_:at:strength:)` works only while playing, with a full (not Reduce Motion) picture, and up to the gesture's `limit` (default 12, clamped 1 to 48). A response is a short script composed from the interaction stream (`EffectStage.Stream.interaction`, seeded by the show seed and the response index), a live sound on its own player node and one transient tap. Strength (hold time, drag speed) scales count and loudness.

Where touches are taken (decided 2026-12-09): the effect picker preview and full-screen shows in the timeline (`EffectsOverlay`, `EffectShow(interactive: true)`). Inline shows over a message's emblem never take touches, so the emblem's tap still stops or replays the effect. Either way, touches are taken only while an effect that declares `interaction` is playing; any other effect lets touches through to the chat. No shipped catalogue recipe declares `interaction` yet.

## 7. Not built [P]

- Metal renderer: soft fills (sparks, comets, flashes, glows) draw through `GPU/EffectMetalRenderer.swift`, on screen only with the `-HaloEffectsMetal` launch argument until device timing passes. SwiftUI pass shaders (`EffectPasses.metal`) are compiled and live. See the [GPU plan](../gpu/HALO_GPU_IMPLEMENTATION_PLAN.md).
- Web/WebGPU implementation: see the [Cross-Platform Core](HALO_CROSS_PLATFORM_EXPERIENCE_CORE.md).
- Bundled audio assets and spatial audio.

## 8. File map

| File | Role |
|---|---|
| `Experience/ExperienceSession.swift` | Orchestrator, lifecycle, pause, live updates, Reduce Motion still |
| `Experience/ExperienceClock.swift` | The clock |
| `Experience/ExperiencePreferences.swift` | Preferences, system state, resolver |
| `Experience/EffectVariation.swift` | Variation, streams, profiles, distributions |
| `Experience/EffectInteraction.swift` | Gestures to responses |
| `Experience/ExperienceProbes.swift` | Cheap reads: other audio playing, haptics supported |
| `Engine/EffectRecipe+Experience.swift` | Schema 3 types, validation, composition of sound and touch |
| `Engine/EffectAudioEngine.swift`, `Engine/EffectHapticsEngine.swift` | Native backends (iOS) |
| `Engine/EffectPlayer.swift` | SwiftUI host view |
| `GPU/EffectGPU.swift`, `GPU/EffectFrameStats.swift` | Shared Metal context, pools, frame statistics |
| `Shaders/EffectPasses.metal` | Compiled into `default.metallib`; passes live |
