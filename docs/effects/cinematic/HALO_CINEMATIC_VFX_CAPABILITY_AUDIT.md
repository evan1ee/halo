# Halo Effects: Cinematic VFX Capability Audit

Status: architecture audit. No effects were added or changed for it.
Branch: `feat/effect-modules`, built on the effect diversity audit (`docs/effects/audit/`) and the Multi-Engine work in progress.

Tags used throughout:
- **[V]** verified from code (with a path);
- **[M]** measured on device, from the effect audit's iPhone 16 runs;
- **[R]** recommendation;
- **[U]** unverified, needs a measurement or a check.

Companion documents:

| Document | Contents |
|---|---|
| [Engine Mapping](HALO_CINEMATIC_VFX_ENGINE_MAPPING.md) | VFX category to engine, compositions |
| [iOS Rendering Strategy](HALO_IOS_CINEMATIC_RENDERING_STRATEGY.md) | GPU/CPU split, tiers, scaling |
| [Recipe Specification](HALO_CINEMATIC_RECIPE_SPECIFICATION.md) | Recipe schema, timeline, native boundary |
| [Roadmap](HALO_CINEMATIC_VFX_ROADMAP.md) | Order of work and validation |

Paths below are relative to `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/` unless they start with another root.

---

## 1. What exists today

### 1.1 Rendering

**One CPU renderer [V].** `EffectPlayer.swift:77-78` draws each frame with `TimelineView(.animation)` around `Canvas(rendersAsynchronously: true)`, and `EffectRenderer.draw` fills paths and gradients with SwiftUI's `GraphicsContext`.

**No GPU code anywhere in the iOS app [V].** A search of `ios/` finds:
- no `.metal` files;
- no `ShaderLibrary`, `layerEffect`, `distortionEffect` or `colorEffect`;
- no `MTLDevice`, MetalKit, SpriteKit, SceneKit or `CAEmitterLayer`.

**Draw order [V]** (`EffectRenderer.swift:22-104`):
1. Backdrop veil: a flat colour in Dark, a radial "night window" in Light.
2. Full-screen flashes.
3. Camera shake: a translate of the scene context.
4. Back layer.
5. Light layer with `.plusLighter` blending.
6. Front layer.
7. Vignettes.
8. Text particles.

**Placement [V].** The effect runs in a sibling overlay above the chat: `TimelineView.swift:646` applies `.overlay { EffectsOverlay(…) }` (path under `Sources/FeatureTimeline/`). The effect's pixels are composited over the timeline, and nothing in the effect can read or bend the timeline's pixels.

**Platform [V].** `Package.swift:10` targets iOS 26 and macOS 26. SwiftUI's Metal shader modifiers (iOS 17 and later) are therefore available on every supported device.

### 1.2 Simulation model

| Capability | State | Evidence |
|---|---|---|
| Closed-form particle motion: ballistic with drag, orbital (including exponential infall with spin-up), homing, bounce, spring, figure-eight, bézier, wave, glide, gust | Exists | `EffectScript.swift:81-190` |
| **Baked tracks**: any motion simulated at build time, replayed with Catmull-Rom | **New, Multi-Engine** | `Modules/EffectCapabilityModule.swift` (`ParticleTrack`, `Motion.track`) |
| **Field & Flow**: curl noise, Rankine vortices with inflow, attractors, wind; spawns like a recipe layer | **New, Multi-Engine** | `Modules/FlowFieldModule.swift` |
| Cost model: peak live particles, peak soft-fill area, track samples; refuses over-budget blocks | **New, Multi-Engine** | `Modules/EffectBudget.swift` |
| Determinism: seeded SplitMix, `frame = f(script, t)` | Exists | `EffectScript.swift:585`, `EffectStage.swift` |
| Rigid bodies, collisions, constraints | Missing | (none) |
| Grid fluids (density or velocity fields) | Missing | (none) |

### 1.3 Appearance vocabulary

| Capability | State | Evidence |
|---|---|---|
| 29 particle kinds, from sparks and comets to aurora ribbons and beams | Exists | `EffectScript.swift:13-28` |
| Sub-shapes hidden behind the `trail` number (confetti 15, orb 7, butterfly 4, pixel 2) | Exists, debt | Effect audit, Multi-Engine §1.3 |
| Materials: combustion, ember (black-body cooling), billow, paper, foil, dust (lit by light cones), defocus | Exists | `EffectAdvanced.swift` |
| Soft-disc sprite cache: one rasterised profile stamped per smoke lobe | Exists | `EffectAdvanced.softDisc` |
| Light cones that light `dust` particles | Exists | `EffectAdvanced.beamIllumination` |
| Procedural lightning: a kinked path with branches | Exists, one-off helper | `boltPath(from:to:kinks:jitter:)`, used in `Library/Express/Magic.swift` (lightning) |
| Strokes along arbitrary point lists, solid or traced | Exists | `drawStroke`, `EffectStage.stroke` |
| Shards (fragment silhouettes) and hex tiles | Exist, as particles only | `drawShard`, `drawHex` |
| Screen washes: flash, vignette, backdrop, shake | Exist | `EffectRenderer.swift:24-74` |
| Per-pixel effects: distortion, refraction, lensing, heat shimmer, bloom, chromatic split, dissolve masks | **Missing** | No shader code |
| Depth: parallax layers, defocus, orbs | Partial (illusion only) | `drawOrb`, `drawBokeh`, defocus material |
| Lighting model: normals, shading, light that falls on drawn shapes | Missing (glows are additive discs) | `drawGlow` |
| Temporal buffers: afterimage, feedback, motion blur | Missing; frames are stateless by design | `EffectRenderer` doc comment |

### 1.4 Quality scaling

| Capability | State | Evidence |
|---|---|---|
| Intensity: `subtle` / `normal` / `epic` scale counts and loudness | Exists | `EffectPlayer.Intensity`, `EffectStage.count(_:)` |
| Low Power Mode keeps 55% of particles | Exists | `EffectPlayer.swift:111` |
| Reduce Motion: no show at all (or the message only) | Exists | `FeatureTimeline/EffectViews.swift:483` |
| Device class, thermal state or ProMotion awareness | **Missing** | (none) |
| Layers that must survive degradation ("identity" layers) | **Missing** | (none) |

### 1.5 Measured performance [M]

On an iPhone 16, offscreen raster at 3×:
- **Median and worst.** The median effect costs 4.7 ms at p95 in Dark; the worst, `genie_lamp`, costs 11.6 ms.
- **What drives cost.** Soft-fill area, not particle count (correlation 0.05). `fireworks`, with 469 live particles, sits at the median.
- **Smoke-sprite change.** It cut 1.4–3.0 ms from the smoke-heavy effects.
- **On-screen pacing is unmeasured [U].** `Canvas(rendersAsynchronously:)` may rasterise differently on screen than the offscreen `ImageRenderer` used in the benchmark.

Sources: Scalability Plan §1.1 and `docs/effects/audit/evidence/`.

---

## 2. Coverage of the cinematic families

The **closest shipped effects** column shows what each family already looks like in Halo. **What's achievable now** shows what the engine can express without new capability.

### A. Portal & dimensional

- **Closest shipped:** `portal` (`ExpandedD.swift`), built from
  - a backdrop and a vignette;
  - one glow;
  - 4 spinning `hex` rings;
  - traced strokes;
  - orbital `shard`s and `spark`s;
  - an opening flash.
- **Achievable now:** rings, spiral-in particles, glow, flash. Field & Flow adds swirling energy that is not a perfect circle.
- **Missing:**
  - spatial warping of what is behind the portal (needs a screen-space distortion pass and a host hook, §3.1);
  - an inside that differs from the outside (needs a masked region);
  - a ring edge with a real profile (an SDF shader, or a stroke stack).

### B. Fire, smoke & explosion

- **Closest shipped:**
  - `campfire`, `volcano` and `phoenix` (combustion, ember, billow);
  - `boom` (`Fun.swift`): two bursts, a ring, flash, shake, drops, smoke;
  - `rocket_launch`, `fired_up`.
- **Achievable now:** convincing flame tongues, cooling embers, rolling smoke puffs, flash and shake. Field & Flow adds curling plumes and turbulence.
- **Missing:**
  - heat distortion (a screen pass);
  - a shockwave that bends the image (a screen pass); today the ring is drawn, not refracted;
  - smoke that reads as a single volume rather than puffs; that needs density accumulation (low-res smoke layer, or grid advection in Tier 3);
  - explosion lighting that falls on the scene (a light & surface pass).

### C. Energy & electricity

- **Closest shipped:** `lightning` (`Magic.swift`: `boltPath` with branches, ring, flash, shake), `thunderstorm`, `shield_up` (hex tiles, arc, shards), `recharge`, `prism_beam`, `ufo_beam`.
- **Achievable now:** branching bolts (one-off), beams, a hex shield, a pulse ring, sparks.
- **Missing:**
  - **Reusable branching:** chain lightning, discharge between points and plasma filaments all need `boltPath` lifted into a reusable branching operator (Shape & Growth).
  - **Shader-based bloom and glow falloff:** today additive discs stand in for it.
  - **EMP:** a screen pass that desaturates or distorts the image.
  - **Plasma ball:** noise inside a disc (a shader, or many strokes).

### D. Fluid & material transformation

- **Closest shipped:** `ocean_wave`, `waterfall`, `honey_drip`, `rainy_window`, `freeze`, `brain_freeze`.
- **Achievable now:** drops and streaks, drawn waves, frost as shards and flakes.
- **Missing:**
  - liquid metal or surface tension: metaballs, i.e. an SDF threshold shader;
  - ink diffusion: grid advection, or a noise-warped texture;
  - melting and freezing *of a shape*: a dissolve or threshold mask;
  - morphing between two shapes: path morph (Shape & Growth).

  None of these is possible without per-pixel work or a shape model.

### E. Disintegration & reconstruction

- **Closest shipped:** `ninja_vanish` (smoke burst), `magic_mirror`, `glitch_rain` (pixel blocks, CRT tear strokes, flash, shake).
- **Achievable now:** particles flying out from a point; pixel blocks.
- **Missing:**
  - **Fragments taken from a real shape:** the glyph, the message text, or a drawn silhouette. Text formation (`EffectTextFormation.swift`) already places particles on text outlines and is the starting point.
  - A dissolve edge (a shader mask).
  - Reverse playback to reassemble. Baked tracks make this trivial: play the track backwards.
  - Afterimage (needs history; see H).

### F. Cosmic & gravitational

- **Closest shipped:** `black_hole` (`ExpandedF.swift`), built from
  - a black orb with a photon ring;
  - spiral infall of shards and sparks through orbital `radialVelocity`;
  - traced accretion strokes;
  - glow and vignette.

  Related effects: `solar_eclipse`, `comet`, `planet_rings`, `constellation`, `star_shower`.
- **Achievable now:** an accretion disc as strokes, infall, stars.
- **Missing:**
  - **Gravitational lensing of the background:** a screen pass bending the stars, and ideally the chat.
  - **Nebula:** noise colour fields, via a shader or many soft sprites.
  - **Galaxy formation:** Field & Flow with a rotating attractor can do it once composed.
  - **Supernova:** shockwave pass plus flash plus debris.

### G. Organic & procedural growth

- **Closest shipped:** `spring_sprout`, `tropical_bloom`, `flower_bouquet`, `crystal_aura`, `zen_lotus`, `coral_reef`, `glow_forest`.
- **Achievable now:** traced strokes along hand-written paths, so growth is authored by hand.
- **Missing:**
  - procedural branching (L-system or space colonisation);
  - crystal facets (convex polygons with shading);
  - cell division (metaballs);
  - DNA helix: closed-form, achievable now with strokes;
  - bioluminescence: pulsed glows, achievable now.

### H. Time & reality

- **Closest shipped:** `time_warp` (dial arcs, rewinding hand, orbital sparks), `slow_sunday`, `freeze`.
- **Achievable now:**
  - **Reversal and slow motion of the effect itself.** Frames are `f(script, t)`, so an effect can remap its own clock. This is the architecture's biggest unused asset for this family.
- **Missing:**
  - **Time remap as a first-class timeline feature:** a `timeScale(t)` curve per act.
  - **Temporal echo or afterimage:** draw the same script at `t − k·Δ` with falling alpha. Closed form makes this possible, but the cost grows with the number of echoes.
  - **Freezing the chat:** needs the host hook, since the effect cannot touch timeline pixels.
  - **Spatial duplication:** a screen pass that offsets copies of the layer.

### I. Atmospheric & environmental

- **Closest shipped:** `aurora` (ribbons), `snow`, `rain`, `thunderstorm`, `wind_gust` and `alpine_gust` (gust motion), `morning_fog` and `lighthouse` (beams with lit dust), `desert_heat`, `ocean_wave`.
- **Achievable now:** precipitation with wind, aurora, lit dust, fog puffs.
- **Missing:**
  - tornado and vortex: Field & Flow vortex with inflow and lift, composable now;
  - blizzard turbulence: Field & Flow curl, composable now;
  - accumulation (snow settling): Environment, baked;
  - atmospheric scattering and god-rays: a light & surface pass;
  - underwater caustics: a shader.

---

## 3. Gaps that cut across the families

1. **No per-pixel stage [V].** Distortion, lensing, heat shimmer, shockwave refraction, bloom, dissolve, metaballs, nebula noise and caustics all need a fragment shader. It is the single largest gap.
   - **Host hook [R].** Because the effect is a sibling overlay (`TimelineView.swift:646`), bending *the chat* needs a hook on the timeline container. The effect layer alone can only bend its own pixels.
   - **Shader availability [V].** SwiftUI's `distortionEffect` and `layerEffect` apply to the view they modify, and are available at the iOS 26 target.
2. **No shared timeline [V].**
   - **Today:** acts are literal `delay` numbers spread through each choreography (Multi-Engine §3.2).
   - **Needed for cinematic sequences:**
     - named acts: open → stabilise → close;
     - parameter curves for shader uniforms;
     - time remap.
3. **No shape model [V].** Geometry is hand-written point lists and 29 fixed kinds.
   - **Missing:** procedural branching, fragmentation of a silhouette, morphing, metaballs and polygon facets.
   - **Starting points:** `boltPath` and text formation already prove the idea in two places.
4. **No shared noise [V].** Curl noise now lives in `FlowFieldModule`. Turbulence in shaders, Shape & Growth and future Web ports must use **the same** noise to keep the look consistent.
5. **No device-aware quality [V].** The only scaling is Low Power at 55% and intensity. There are no tiers, no thermal response, and no notion of which layers carry an effect's identity.
6. **No temporal state [V, by design].** Frames are stateless, so feedback effects (smear, trails accumulated over frames) are not possible. Closed-form echoes are; see H.

### What already works in the architecture's favour [V]

- **Determinism and scrubbing.** Any effect can be rendered at any `t`. That gives reversal, slow motion, echoes, goldens and census for free.
- **Build-time baking.** Tracks plus the Field & Flow module turn non-closed-form motion into playback, without frame-time state.
- **Additive light layer** with `.plusLighter`: a cheap, correct-looking emission model.
- **Materials as opt-in shading.** These carry over cleanly as shader materials.

---

## 4. Evidence index

Effect sources are under `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`:

| Claim | File |
|---|---|
| Renderer pipeline and layers | `Engine/EffectRenderer.swift` (1,582 lines) |
| Player: Canvas, Low Power density, 5 s cap | `Engine/EffectPlayer.swift` |
| Motion models | `Engine/EffectScript.swift` |
| Materials, soft-disc sprite, light cones | `Engine/EffectAdvanced.swift` |
| Recipes, including the new `fields` key | `Engine/EffectRecipe.swift`, `Resources/EffectRecipes.json` |
| Module contract, tracks, budget, Field & Flow | `Modules/*.swift` |
| `portal`, `time_warp`, `glitch_rain`, `phoenix` | `Library/Express/ExpandedD.swift` |
| `black_hole`, `shield_up` | `Library/Express/ExpandedF.swift` |
| `lightning`, `boltPath` | `Library/Express/Magic.swift` |
| `boom` | `Library/Express/Fun.swift` |

Other evidence:
- **Overlay placement:** `ios/Packages/HaloApple/Sources/FeatureTimeline/TimelineView.swift:646`.
- **Deployment target:** `ios/Packages/HaloApple/Package.swift:10`.
- **Naming clash:** `HaloDomain` already has a public `EffectModule` (`ios/Packages/HaloCore/Sources/HaloDomain/Interactive/EffectModule.swift`). The Multi-Engine protocol is therefore named `EffectCapabilityModule` [R], applied in this branch.
