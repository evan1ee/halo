# Halo Effects — Multi-Engine Architecture

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08. Baseline commit: `41bf96de`.

> **Status (2026-12-09):** this is the Visual Multi-Engine architecture. Its capability modules and engines are built on branch `feat/effect-modules` (Field & Flow, Shape & Growth, Environment, Light & Surface, Choreography, quality tiers, cost budget). On top of it, the [Unified Experience Engine](../experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md) now coordinates picture, sound, touch, interaction and variation (index: [experience/README](../experience/README.md)). The GPU path is in [gpu/](../gpu/HALO_GPU_SHARED_METAL_RESOURCE_ARCHITECTURE.md): only the shared context exists; the Metal renderer is not built. Sections below are the original audit text.

Labels used in this document:

- [V] Verified**: read in the source at the baseline commit, or measured by the audit harness.
- [O] Observation**: a judgement drawn from verified facts.
- [R] Recommendation**: proposed change; nothing here is built.

Paths are relative to `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/` unless they start with `ios/`, `web/` or `docs/`.

## 1. What exists today: one engine

### 1.1 Pipeline [V]

```
EffectRegistry (id → compose closure)
   └─ Library/*.swift choreography  or  EffectRecipe (JSON)   ← authoring
        └─ EffectStage (seeded SplitMix, screen scale, intensity) ← composition API
             └─ EffectScript (pure, Sendable data)              ← the show, built once
                  ├─ EffectRenderer  → SwiftUI Canvas, per frame f(script, t)
                  ├─ EffectAudioEngine → synthesised offline, one AVAudioPlayerNode
                  └─ EffectHapticsEngine → Core Haptics pattern
```

| Module | File | Lines |
|---|---|---:|
| Script model, closed-form motion, RNG | `Engine/EffectScript.swift` | 595 |
| Composition API | `Engine/EffectStage.swift` | 134 |
| Renderer (all 28 kinds) | `Engine/EffectRenderer.swift` | 1,584 |
| Advanced materials (combustion, ember, billow, paper/foil, dust, defocus, glide) | `Engine/EffectAdvanced.swift` | 258 |
| Text formation (message drawn in particles) | `Engine/EffectTextFormation.swift` | 859 |
| Audio synthesis (52 cue kinds) | `Engine/EffectAudioEngine.swift` | 754 |
| Haptics | `Engine/EffectHapticsEngine.swift` | 196 |
| Recipe interpreter | `Engine/EffectRecipe.swift` | 391 |
| Hand-written choreographies (128 effects) | `Library/**` | ~7,000 |
| Recipes (47 effects) | `Resources/EffectRecipes.json` | 19,241 |

### 1.2 The single simulation model [V]

Every effect, without exception, is a list of independent particles with a **closed-form trajectory**: `position(at: age)` in `EffectScript.Particle` is a pure function of the particle's own fields and its age. There is no per-frame state, no integration step and no interaction between particles. This gives three properties the codebase relies on:

1. **Scrubbable frames.** Any frame can be drawn at any time; evidence renders and the census exploit this.
2. **Determinism.** Same `(effect, seed, size, intensity)` → identical show on every device (`SplitMix`, `EffectStage`).
3. **Cheap frames.** A few multiplications per particle; the cost is in Canvas fill calls, not simulation.

The vocabulary the model offers:

| Axis | Options [V] | Count |
|---|---|---:|
| Layers | `back` (normal blend), `light` (`.plusLighter`), `front` (normal blend) | 3 |
| Particle kinds | spark, comet, flash, confetti, glyph, balloon, flake, star, smoke, glow, heart, bubble, butterfly, drop, ring, burst, shard, flame, note, stroke, orb, bokeh, pixel, hex, bolt, ray, ribbon, beam, arc | 29 |
| Motions | ballistic(+drag), orbital (with infall spin-up), homing, bounce, spring, figureEight, bezier, wave, glide, gust | 10 |
| Additive modifiers | sway (dual-harmonic), bob, spin, flip, orientToPath, twinkle, beats | 7 |
| Materials | combustion, ember, billow, paper, foil, dust (lit by `LightCone`), defocus | 7 |
| Screen-space washes | backdrop veil (Light Mode: radial "night window"), flash, shake, vignette | 4 |
| Audio | 52 synthesised cue kinds, motifs, 4 acoustic spaces | — |
| Haptics | tap, thud, swell, flutter, pulse | 5 |
| Time | hard cap `EffectPlayer.maximumDuration = 5 s` | — |

### 1.3 Hidden sub-kinds [V]

Several kinds are overloaded through the numeric `trail` field, so the real shape vocabulary is larger than 29, but undiscoverable without reading the renderer:

| Kind | `trail` selects | Variants | Where |
|---|---|---:|---|
| `confetti` | rectangle, circle, streamer, petal, leaf (3 species by `phase`), clover, coin, banknote, candy, mini heart, diamond, sakura petal, popcorn, 5-point star, hibiscus petal | 15 | `EffectRenderer.swift:538` |
| `orb` | moon, boba pearl, black hole, eclipse disc, disco ball, sky lantern, sun core | 7 | `EffectRenderer.swift:1196` |
| `butterfly` | butterfly, bat, phoenix plume, dandelion seed | 4 | `EffectRenderer.swift:815` |
| `pixel` | cube, XP chevron | 2 | `EffectRenderer.swift:1323` |

[O] This is the single largest piece of architectural debt for scale: a hero shape (a coin, a popcorn kernel) is a magic number on an unrelated kind. Recipes cannot name these shapes, and a Web port must replicate the integer mapping by hand.

### 1.4 Capability map: what the current engine can and cannot express

Mapping the ten capability areas in the brief onto the code:

| Capability area | Present today [V] | Missing [V: absent from source] |
|---|---|---|
| **Particle** | Full: 29 kinds, 10 closed-form motions, Low Power thinning | Emitters attached to moving particles (trails are faked with per-particle `trail` seconds); sub-emission on death |
| **Fluid** | None. "Water" is drawn shapes: `ribbon` waves (`ocean_wave`), `drop`, `bubble`, `ring` ripples | Any velocity field, advection, surface, pouring, viscous drip, splash that responds to geometry |
| **Fire & smoke** | `combustion` flame, `ember` cooling, `billow` 5-lobe puff, plain smoke, flame tongue | Coherent plume (smoke that *rises as one column* and is sheared by wind), fire spread along a path, heat distortion |
| **Wave** | `wave` motion (sinusoid across path), ribbon/aurora curtain, ring expansion | Interference, standing waves, a height field, ripple propagation across a surface |
| **Field** | Light cones that light `dust` (`LightCone`, `beamIllumination`), one shared `gust` front | Force fields (attract/repel), vector fields (curl noise), flow fields; particles cannot react to *each other* |
| **Geometry & procedural** | Bezier strokes, catenary garlands (hand-computed in Swift), hex tiles, drawn heart paths | L-systems, recursive subdivision, fractals, Voronoi/shatter, tessellation, growth along a path |
| **Lighting & optical** | Additive layer, bokeh, beam cones, flashes, foil specular, lens defocus, theme-aware backdrop | Refraction/caustics as a *field*, bloom as a post pass, chromatic split, shadows cast by particles, colour grading per shot |
| **Organic motion** | glide (falling plate), gust, sway/bob harmonics, figure-eight, flutter shapes | Flocking/boids, articulated creatures (a wing that is a skeleton, not a glyph), growth/bloom over time, procedural walk cycles |
| **Environmental** | Backdrop veil colour/opacity, vignettes, light cones, snow defocus depth | Persistent state (accumulation, wetness, frost spreading on a surface), time-of-day sky, weather transitions as a state machine |
| **Composition & choreography** | Ad-hoc in Swift: acts are coded as `delay` values; cues/haptics share timestamps | A first-class timeline (acts, beats, labels), camera (zoom, pan, depth of field), reusable "beats" (anticipation → impact → afterglow) |

[O] The engine is an excellent **particle-and-shape compositor** and has nothing in the other nine columns that is a *simulation*. The missing columns are exactly where perceptual repetition comes from (see [Similarity Report §4](HALO_VISUAL_SIMILARITY_REPORT.md)): when the only way to say "water", "wind", "growth" or "crowd" is a particle on a closed-form path, effects converge on the same look.

## 2. Target architecture: one engine, several capability modules

The brief lists ten candidate engines. Building ten engines would be wrong for a 5-second, CPU-Canvas, deterministic, Web-portable show. The recommendation consolidates them into **one script model, one renderer contract and five capability modules**, each of which adds a *new kind of motion or appearance*, not a new framework.

### 2.1 Design constraints (all [V] from current code and docs)

1. **Determinism and scrubbability must survive.** Census, goldens, evidence renders and iOS/Web parity (≤ 4/255 mean difference) all depend on `frame = f(script, t)`.
2. **Web parity.** Every module needs a line-for-line TypeScript twin, as `EffectAdvanced.swift` already has in `web/src/features/effects/effectAdvanced.ts`.
3. **Budget.** Frame cost is Canvas fills. On an iPhone 16 (offscreen raster at 3×, all 175 effects) the median effect costs 4.7 ms p95 in Dark and the heaviest 11.6 ms (`genie_lamp`); cost tracks soft-fill area, not particle count (correlation 0.05) ([Scalability Plan §1.1](HALO_500_EFFECT_SCALABILITY_PLAN.md)). On-screen pacing is still unmeasured.
4. **Five seconds.** No module may assume longer runs.

### 2.2 How non-closed-form simulation fits a scrubbable engine [R]

Fluids, flocking, growth and fields are not closed-form. The rule that keeps determinism and scrubbing: **simulate at script-build time, play back at frame time.**

- A module runs a fixed-step simulation (e.g. 30 Hz × 5 s = 150 steps) off the main thread while the script is built, exactly where the audio is synthesised today.
- It writes the result as **keyframed tracks** (positions per particle per step, or a coarse grid per step) into the script.
- The renderer interpolates tracks at `t`. Frames remain a pure function of `(script, t)`.
- Web runs the identical fixed-step simulation (same float order, same RNG draws), or, if bit parity proves hard, the iOS build exports the baked tracks as a golden the Web test compares against.

This is the single most important architectural decision for diversity: it unlocks every missing column in §1.4 without giving up the properties in §2.1.

### 2.3 The modules

| Module | Absorbs (from the brief) | Adds | Mode | Est. complexity |
|---|---|---|---|---|
| **Core Particle** (exists) | Particle Engine | Unchanged; adds *named shapes* (§3.1), sub-emitters, track playback | closed-form + tracks | Refactor |
| **Field & Flow** | Field, Fluid (lite), Wave, Organic (flocking) | Curl-noise and vortex fields, attractors/repellers, boids, 1-D/2-D height field for ripples and interference, simple SPH-lite or grid advection for smoke/ink | baked tracks | New |
| **Shape & Growth** | Geometry & Procedural, Organic (growth) | L-system/space-colonisation growth, recursive subdivision, shatter (Voronoi), path-following growth, morph between two paths, tessellation | closed-form (morph) + baked (growth) | New |
| **Light & Surface** | Lighting & Optical, Fire & Smoke (shading) | Post passes on the composed frame: bloom, chromatic split, heat shimmer distortion, colour grade; caustic pattern as a field; particle-cast soft shadows | per-frame post (GPU on iOS, Canvas filter on Web) | New, perf-gated |
| **Environment** | Environmental Simulation | Stateful surfaces baked at build time: accumulation (snow settles on a line), frost/wet spreading, sky gradients and time-of-day ramps, weather state transitions | baked tracks + backdrop gradients | New |
| **Choreography** | Composition & Choreography | Timeline of acts and beats with labels; reusable beat templates (anticipation → impact → afterglow); camera (zoom, pan, shake already exists, focus pull); cue/haptic binding to beats rather than raw seconds | data only | Refactor |

**Fire & Smoke** is not a separate module: combustion, ember and billow already exist as materials; the missing piece (coherent plumes) comes from Field & Flow advecting smoke particles, and heat shimmer from Light & Surface.

### 2.4 Interfaces [R]

```swift
/// A capability module contributes to a script at build time. It never runs at frame time except through the
/// renderer's draw functions for the kinds/tracks it adds.
protocol EffectCapabilityModule {
    static var name: String { get }          // "field", "growth", …; recipe-addressable
    static var schemaVersion: Int { get }     // bumps when the module's recipe block changes meaning
    /// Deterministic: draws only from `stage.random`, in a documented order, and only fixed-step maths.
    static func compose(_ block: ModuleBlock, on stage: inout EffectStage) throws
    /// Upper bound on what the block adds, checked before composing (perf budget, §2.5).
    static func cost(_ block: ModuleBlock) -> EffectCost
}

struct EffectCost { var particles: Int; var softFillArea: Double; var trackSamples: Int; var postPasses: Int; var buildMillis: Double }

/// Baked motion the renderer interpolates. Stored compactly (Float16 or quantised Int16 per axis).
struct ParticleTrack: Sendable { var start: Double; var step: Double; var points: [SIMD2<Float>] }
```

- **Lifecycle:** `compose` (build thread) → script → `EffectPlayer` plays → released at `onFinished`. No module keeps state across shows. Same as today.
- **Extension points:** a module adds (a) recipe blocks, (b) particle kinds/shapes it draws, (c) optional post passes. Native-only extensions implement the same protocol in Swift and Metal, and declare `webFallback` (see [Recipe Recommendations §5](HALO_RECIPE_ARCHITECTURE_RECOMMENDATIONS.md)).

### 2.5 Performance budgets [R]

Numbers marked *target* are proposals; none is measured on device.

| Budget | Target | Enforcement |
|---|---|---|
| Frame p95, offscreen raster, iPhone 16 at 3× | ≤ 8 ms (today: 167 of 175 pass in Dark; failing: `genie_lamp`, `lighthouse`, `morning_fog`, `thunderstorm`, `volcano`, `ninja_vanish`, `aurora`, `coral_reef`) | Device benchmark ([evidence](evidence/EffectDevicePerfBenchmark.swift.txt)) before each wave; on-screen `XCTHitchMetric` for the heaviest |
| Script build | ≤ 80 ms off main thread, including baked simulation | measured in a unit test with an injected clock |
| Soft-fill area at any instant | Cap on Σ(drawn area) of `smoke`, `glow`, `beam`, `ribbon`, `bokeh`, defocus particles, calibrated on the device numbers (the 8 effects above 8 ms define the ceiling) | `EffectCost` check in the recipe validator |
| Live particles at any instant | ≤ 500 at normal intensity (highest today: `fireworks`, 469 live, at a median 4.7 ms: particles alone are cheap) | `EffectCost` check |
| Post passes | ≤ 1 full-screen pass per show; 0 under Low Power | validator |
| Track memory | ≤ 1.5 MB per script | validator |

### 2.6 Implementation status

| Piece | State | Where |
|---|---|---|
| Baked tracks (`Motion.track`, `ParticleTrack`, Catmull-Rom replay) | Built | `Components/Effects/Modules/EffectCapabilityModule.swift` |
| `EffectCapabilityModule` contract (renamed from `EffectModule`, which `HaloDomain` already uses) and `EffectStage.compose(_:_:budget:)` | Built | same |
| `EffectCost` / `EffectBudget` (peak particles, peak soft fill, track samples); refuses an over-budget block | Built; `standard` budget passes all 175 effects | `Modules/EffectBudget.swift` |
| **Field & Flow** module: curl noise, Rankine vortices with inflow, attractors, wind; spawns like any recipe layer; recipe key `fields` | Built, not yet used by a shipped effect | `Modules/FlowFieldModule.swift` |
| **Choreography**: `EffectTimeline` (acts, beats, time remap), `EffectTimeRef`, `EffectCurve` eases, `EffectParam` (number / curve / ref); recipe key `timeline` | Built | `Modules/EffectChoreography.swift` |
| Shared noise (`value`, `fbm`, `derive` for side streams that never shift visual draws) | Built | `Modules/EffectNoise.swift` |
| **Quality tiers** (mobile / high / experimental) from GPU family, heat and Low Power; tier-scaled budgets; no show at critical heat | Built | `Modules/EffectQuality.swift` |
| **Shape & Growth**: branch, fragments (sweep release + field bake), morph (stroke → target), helix, ring; recipe key `shapes` | Built, not yet used by a shipped effect | `Modules/ShapeGrowthModule.swift` |
| **Environment**: accumulate (settle on ground), frost (edge growth), sky; recipe key `environment` | Built, not yet used by a shipped effect | `Modules/EnvironmentModule.swift` |
| **Light & Surface**: 10 pass kinds as stitchable Metal shaders, fixed modifier slots, tier fitting with identity-first and ring substitutes; recipe key `passes` | Built; **inert until the Metal Toolchain is installed** (`.metal` excluded from the build, passes fall back to substitutes) | `Modules/LightSurfaceModule.swift`, `Engine/EffectPassLayer.swift`, `Shaders/EffectPasses.metal` |
| Host hook (`effectScreenPasses`, timeline-target passes) | API built, not wired: the timeline `List` is UIKit-backed; needs device verification | `Engine/EffectPassLayer.swift` |
| Reference compositions (portal, explosion, black hole, disintegration) | Test-only book, validated on every tier | `Tests/HaloDesignSystemTests/EffectCinematicTests.swift` |
| Web twin of tracks and Field & Flow | Deferred: iOS-first until 500 effects (the bake is pure maths, so the port is a transcription) | — |

Golden rule kept: the new `Motion.track` case and the recipe keys (`fields`, and under `schema: 2` `timeline`, `shapes`, `environment`, `passes`) are additive, so every existing script, recipe and golden is unchanged.

## 3. Refactors needed in the existing engine

### 3.1 Named shapes instead of `trail` overloading [R]

Introduce `Particle.Shape` (`.coin`, `.banknote`, `.popcorn`, `.moon`, `.blackHole`, …) and keep `trail` purely for trail length. Migrate by mapping old `(kind, trail)` pairs to shapes inside the script builder so goldens are unchanged. Recipes then address shapes by name, and a renderer `ShapeRegistry` makes adding one a single registration on each platform.

### 3.2 First-class timeline [R]

Today acts are encoded as literal `delay` numbers spread across 50–70 lines per choreography (e.g. `ufo_beam`'s "3-act" structure, `ExpandedB.swift:523`). A `Timeline { act("rub", 0…0.8); beat("pop", at: 0.8) … }` that layers, cues and haptics reference by label makes rhythm editable, inspectable and diffable, and is the prerequisite for the temporal-rhythm gate in the [guidelines](HALO_EFFECT_DIVERSITY_GUIDELINES.md).

### 3.3 Keep the Canvas renderer; add a GPU path only for post passes [R]

The Canvas renderer is portable (it maps one-to-one to Web Canvas 2D) and fast enough for closed-form particles. Only the Light & Surface post passes need a GPU path on iOS (Metal `layerEffect` / `colorEffect` shaders on the Canvas layer) with a Canvas-2D or WebGL equivalent on Web. Everything else stays CPU Canvas. No rewrite.

### 3.4 Split `EffectRenderer.swift` [R]

At 1,584 lines with 29 kinds and 30+ sub-shapes it is the merge-conflict hot spot. Split by layer and by shape family (`Renderer+Shapes.swift`, `Renderer+Light.swift`, …). Purely mechanical; goldens prove no change.

## 4. What not to build

- **No real-time physics engine** (Box2D-style). Five-second shows need no interaction at frame time, and runtime physics breaks scrubbing and Web parity.
- **No 3D engine.** Depth is already convincing through parallax layers, defocus and orbs; a 3D scene graph would multiply Web cost.
- **No per-effect Metal shaders.** Shaders belong to reusable post passes and materials, never to one effect.
