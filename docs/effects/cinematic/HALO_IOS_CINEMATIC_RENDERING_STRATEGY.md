# Halo Effects: iOS Cinematic Rendering Strategy

Tags: **[V]** verified from code, **[M]** measured on device, **[R]** recommendation, **[U]** unverified. Unless marked [M], no number here is a device measurement.

## 1. Principle: keep the renderer, add one GPU stage

**Today [V]:** every frame is drawn by a CPU `Canvas` (`EffectPlayer.swift:77-78`) from a pure script. Measured cost is driven by the **area of soft fills**, not particle count [M] (correlation 0.05 across 175 effects). `fireworks` animates 469 live particles at the median cost.

**Strategy [R]:**

1. **Particles stay on the CPU Canvas.**
   - Closed-form or baked motion costs a few multiplications per particle.
   - Particles are not the bottleneck, so a GPU particle system (compute plus instancing) has no evidence behind it.
   - It would also fork the renderer and the Web parity path.
2. **Per-pixel work moves to one GPU stage: Light & Surface passes.**
   - Implemented as SwiftUI Metal *stitchable* shaders through `.colorEffect`, `.distortionEffect` and `.layerEffect`.
   - Available at the iOS 26 target [V: `Package.swift:10`].
   - No MetalKit view, no render loop of our own, no new dependency (Metal ships with iOS).
3. **Simulation stays at build time on the CPU.**
   - Field & Flow bakes tracks today [V].
   - Metal compute is reserved for a Tier-3 grid-fluid native extension, and only after a CPU bake of the same grid is measured and found too slow.
4. **Soft volumes get a GPU option:** fog, nebula, plasma and caustics drawn as **one procedural shader pass** instead of dozens of CPU gradient discs.
   - This is the one place the GPU could also *reduce* today's cost.
   - It must be measured against the smoke-sprite and low-res smoke paths before adoption [U].

## 2. GPU / CPU responsibilities

| Work | Where | Approach | Why |
|---|---|---|---|
| Particle motion (closed-form) | CPU, frame time | `Particle.position(at:)` [V] | O(1) per particle; scrubbable |
| Non-closed-form motion (fields, flocking, fragments) | CPU, build time | Bake to `ParticleTrack` [V] | Deterministic; ≤ 80 ms build budget (Multi-Engine §2.5) |
| Particle drawing | CPU Canvas | Paths, gradients, sprite stamps [V] | Already tuned; portable to Web Canvas 2D |
| Distortion: portal warp, lensing, heat shimmer, shockwave refraction, ripple | GPU | `distortionEffect` (returns a source offset per pixel) | Per-pixel by nature |
| Dissolve and threshold: digital dissolve, melting, freezing edge, metaballs | GPU | `layerEffect` (samples the layer and thresholds a noise or SDF field) | Per-pixel; needs a layer sample |
| Colour work: EMP desaturate, colour grade, time-freeze tint, chromatic split | GPU | `colorEffect` (and `layerEffect` for split offsets) | Cheapest pass type |
| Bloom | GPU, Tier 2 | `layerEffect` with a small sample kernel (≤ 9 taps), on the light layer only | A full separable blur is two passes, so Tier 3 |
| Procedural volumes: fog, nebula, plasma, caustics, aurora sheen | GPU pass, or CPU sprites | `colorEffect` on a shape the size of the volume, using `EffectNoise` in Metal | Replaces N soft fills with one pass [U: measure] |
| Ring and portal edges, glow falloff | GPU (SDF) or CPU strokes | SDF in the shader for crisp, resolution-free edges; CPU strokes at Tier 1 | Both preserve the shape's identity |
| Grid fluid (ink, liquid vortex) | CPU bake first; Metal compute only at Tier 3 | Stable-fluids style on a coarse grid (for example 64×112), baked into a texture sequence or density tracks | Compute only once a CPU bake is measured too slow [U] |

### 2.1 The host hook for screen-space effects

**Constraint [V].** The effect runs in a sibling overlay (`FeatureTimeline/TimelineView.swift:646`). A SwiftUI shader modifier only reads the pixels of the view it is attached to.

**Tier 1.** Passes apply to the **effect layer only**: lensing bends the effect's own stars and disc, and heat shimmer bends the effect's own flames. No change outside `HaloDesignSystem`.

**Tier 2 host hook [R]:**
- `EffectsOverlay` publishes the current `EffectScreenPass`: kind, centre, radius, strength and time, read from the script at `t`.
- `TimelineView` applies `.distortionEffect(EffectScreenPass.shader(at: t), maxSampleOffset:)` to its scroll content.
- The pass is a pure value, so the boundary stays clean:
  - `HaloDesignSystem` owns the shader;
  - `FeatureTimeline` only attaches it.
- Risk [U]: distorting the timeline forces its content to render offscreen every frame while the effect plays. Measure on device before enabling; it is a Tier-2 feature for this reason.

### 2.2 Technique choices: the simplest approach that holds the look

| Technique | Use for | Not for |
|---|---|---|
| Procedural illusion (closed-form particles, strokes, washes) | Most of every family at Tier 1 [V] | Anything that must bend or threshold pixels |
| Precomputed / baked | Flow, growth, fragments, accumulation, fluid grids | Per-pixel detail |
| GPU approximation (shader passes) | Distortion, dissolve, volumes, bloom, lensing | Particle motion |
| Physically accurate simulation | Nothing at phone scale and a 5 s budget | No real-time physics (Multi-Engine §4) |
| Signed distance fields | Portal rings, shields, metaballs, crystal facets, dissolve masks | CPU-side shapes (keep `Path`) |
| Texture atlases | Already in spirit: the soft-disc sprite cache [V]. Extend to a small atlas of soft profiles (disc, billow, streak, flare) | Large baked flipbooks: memory, and no seed variation |
| Instanced rendering (`MTKView` + instances) | Only if a Tier-3 effect needs more than 2,000 small particles and the Canvas is measured too slow | Default path |

## 3. Performance tiers

A tier is chosen **per device and per moment**, not per effect. Every cinematic effect declares what it uses at each tier ([Recipe Specification §6](HALO_CINEMATIC_RECIPE_SPECIFICATION.md)).

| | Tier 1: Mobile real-time | Tier 2: High quality | Tier 3: Experimental |
|---|---|---|---|
| Rendering | CPU Canvas + at most 1 `colorEffect` or `distortionEffect` on the effect layer | Canvas + up to 2 passes, `layerEffect` allowed; host hook (chat distortion) allowed | Canvas + up to 3 passes; compute-baked fluids; optional MTKView instancing |
| Particles (peak live) | Budget × 0.6 | Budget × 1.0 | Budget × 1.4 |
| Soft fill (peak) | `EffectBudget.standard` × 0.6 | × 1.0 | × 1.2, or replaced by a volume pass |
| Shader cost | ≤ 32 ALU ops/pixel, ≤ 1 texture sample | ≤ 9 layer samples | No fixed cap; measured per effect |
| Build (bake) | ≤ 40 ms | ≤ 80 ms | ≤ 150 ms, with a progress-free fallback to Tier 2 |
| Frame target (p95, on screen) | ≤ 8 ms at 60 Hz | ≤ 8 ms at 120 Hz on ProMotion | ≤ 12 ms; never in Low Power |

All targets are **[R] proposals to calibrate** with the device harness (`docs/effects/audit/evidence/EffectDevicePerfBenchmark.swift.txt`) plus an on-screen `XCTHitchMetric` run.

### 3.1 Device capability scaling [R]

There is no fixed maximum particle count. The tier comes from:

1. **GPU family**, via `MTLCreateSystemDefaultDevice()?.supportsFamily(_:)`:
   - `.apple9` and later (A17 Pro, A18): Tier 2 default, Tier 3 allowed;
   - `.apple7`–`.apple8` (A14–A16): Tier 2 default;
   - older devices that iOS 26 supports [U: confirm the supported-device floor]: Tier 1.
2. **Thermal state** (`ProcessInfo.thermalState`, observed through its notification):
   - `.fair` drops one tier;
   - `.serious` forces Tier 1;
   - `.critical` plays the Reduce Motion fallback (message only).
3. **Low Power Mode** forces Tier 1 and keeps today's 0.55 density [V: `EffectPlayer.swift:111`].
4. **Display:** ProMotion targets 120 Hz frame time at Tier 2. Otherwise target 60 Hz.

The tier is resolved **once per show at build time** and stored in the script, so a show never changes tier mid-play. Only a thermal escalation to `.critical` stops a show early.

### 3.2 Degradation that keeps identity

Each effect marks some layers and passes as **identity**: the portal's ring and its warp; the black hole's dark core and disc; the explosion's flash, shockwave and debris. Degradation removes things in a fixed order:

1. Tier-3 extras: fluid bake, instancing, third pass.
2. Secondary passes: bloom, chromatic split.
3. Non-identity layers' density, down to their declared minimum (for example ambient dust, then secondary sparks).
4. Identity passes switch to their declared **Tier-1 substitute**: distortion → drawn refraction rings, lensing → arc strokes, dissolve → particle-only burst.
5. Identity layers keep their declared minimum count; they are never removed.

**Validation [R].** Identity is checked by rendering each tier and requiring:
- census similarity to the Tier-2 render ≥ a calibrated threshold;
- similarity across seeds ≥ the effect's own floor.

The similarity census already exists (`EffectSimilarityCensusTests`).

## 4. Platform constraints and how they are handled

| Constraint | Handling |
|---|---|
| GPU fill rate and bandwidth | One stage, ≤ 1–3 passes; passes on the effect's bounding region where possible (`maxSampleOffset` small) |
| CPU raster cost (today's bottleneck [M]) | Soft-fill budget in `EffectBudget` [V]; sprite stamping [V]; volume passes replace soft-fill stacks [U] |
| Thermal throttling | Tier from thermal state; 5 s cap [V]; no sustained loops |
| Battery | Shows are short and user-initiated; Low Power → Tier 1 |
| Memory | Track budget (`EffectBudget.trackSamples` [V]); no flipbooks; fluid grid ≤ 1.5 MB per script (Multi-Engine §2.5) |
| Resolution | Volume and fluid passes may render at ½ scale and upsample (they are soft); sharp edges (SDF rings) at full scale |
| Device compatibility | Shaders use only the stitchable subset SwiftUI supports; no Metal feature gating beyond tier choice |
| Determinism | Shaders are pure functions of `(position, t, uniforms)`; uniforms come from the script; noise is `EffectNoise`, ported to Metal bit-for-bit where possible (float32 everywhere) |

## 5. Open measurements [U]

1. On-screen frame time (`Canvas(rendersAsynchronously:)`) against the offscreen benchmark, using `XCTHitchMetric`.
2. Cost of one full-screen `colorEffect`, `distortionEffect` and `layerEffect` on the effect layer: iPhone 16 (A18) and one older device.
3. The host hook: cost of `distortionEffect` on the timeline's scroll content while it scrolls.
4. Fog or nebula as one shader pass against `morning_fog`'s current CPU smoke.
5. CPU bake of a 64×112 grid fluid × 150 steps against the 80 ms build budget.
