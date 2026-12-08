# Halo Effects: Cinematic VFX Engine Mapping

Tags: **[V]** verified from code, **[R]** recommendation, **[U]** unverified.

This document extends [Multi-Engine Architecture §2](../audit/HALO_MULTI_ENGINE_ARCHITECTURE.md). It does not replace it. That document's decision stands: **one script model, one renderer contract, a small set of capability modules**. The cinematic brief lists ten engine families. Below, each is placed into that structure. None becomes a parallel framework.

## 1. The ten families, classified

| Brief's engine | Classification | Home in Multi-Engine | Why not a separate engine |
|---|---|---|---|
| 1. Particle Engine | **Independent engine (exists)** | Core Particle: `EffectScript`, `EffectRenderer` [V] | It is the engine |
| 2. Shader Engine | **Rendering passes** | Light & Surface: screen passes and shader materials | Shaders have no state or timeline of their own; they are passes driven by script uniforms |
| 3. Fluid Simulation | **Shared simulation service**, Tier 2–3 | Field & Flow: particle advection now [V]; grid advection later as a native extension | Fluids at 5 s and phone scale are approximations of fields; same inputs and baking as Field & Flow |
| 4. Physics / Motion | **Reusable engine modules** | Core motions [V]; Field & Flow for forces [V]; a small rigid-fragment solver baked in Shape & Growth | No runtime physics (Multi-Engine §4); everything bakes |
| 5. Geometry / Mesh | **Reusable engine module** | Shape & Growth | One shape model serves portal rings, fragments, branching, crystals and morph |
| 6. Noise / Procedural Field | **Shared simulation service** | `EffectNoise`, one implementation used by Flow, Growth, shaders and the Web port | Noise is a function, not an engine; it must be identical everywhere |
| 7. Lighting / Compositing | **Rendering passes** plus existing materials | Light & Surface | Glow, bloom, light cones and grade are passes or materials on the one renderer |
| 8. Distortion / Screen-space | **Rendering passes** | Light & Surface, plus a timeline **host hook** | Same Metal stage as 7; only the host hook is new |
| 9. Timeline / Animation | **Independent module (data)** | Choreography | It coordinates the others; it draws nothing |
| 10. Environment / Weather | **Composable behaviours** over Flow + Particle + passes | Environment: baked state (accumulation, frost, sky ramps) | Weather is a composition of wind fields, precipitation and passes |

The result is the six modules of Multi-Engine §2.3, refined:

```mermaid
flowchart LR
  subgraph Build["Build time (off main thread)"]
    CH[Choreography<br/>acts · beats · curves · time remap]
    FF[Field & Flow<br/>curl · vortex · attract · grid-lite]
    SG[Shape & Growth<br/>SDF shapes · branching · fragments · morph]
    EN[Environment<br/>accumulation · frost · sky ramps]
    NZ((EffectNoise))
    RNG((SplitMix))
  end
  subgraph Script["EffectScript (pure data)"]
    P[particles + tracks]
    W[washes]
    U[pass uniforms + curves]
  end
  subgraph Frame["Frame time"]
    CP[Core Particle renderer<br/>CPU Canvas]
    LS[Light & Surface passes<br/>Metal stitchable shaders]
    HH[Host hook<br/>timeline distortion]
  end
  CH --> Script
  FF --> P
  SG --> P
  EN --> P
  NZ -.-> FF & SG & LS
  RNG -.-> FF & SG & EN
  P --> CP
  W --> CP
  U --> LS
  CP --> LS
  U --> HH
```

**Shared services:**
- `SplitMix`, the random source;
- `EffectNoise`;
- `EffectCost` / `EffectBudget`, already built: `Modules/EffectBudget.swift` [V];
- a **Quality service**: tier, thermal state, and which layers carry identity.

## 2. Category → engine matrix

● = primary, ○ = supporting, · = not needed. "Tier" is the lowest tier at which the effect keeps its identity (see the [rendering strategy](HALO_IOS_CINEMATIC_RENDERING_STRATEGY.md)).

| Family | Core Particle | Field & Flow | Shape & Growth | Light & Surface | Environment | Choreography | Tier |
|---|---|---|---|---|---|---|---|
| A Portal / dimensional | ● | ○ | ● (ring SDF, rift edge) | ● (warp, mask) | · | ● | 1, without the background warp |
| B Fire / smoke / explosion | ● | ● (plume turbulence) | ○ (debris) | ● (heat, shockwave, flash light) | · | ● | 1 |
| C Energy / electricity | ● | ○ | ● (branching) | ● (bloom, EMP) | · | ● | 1 |
| D Fluid / material | ○ | ● (advection, Tier 3 grid) | ● (metaballs, morph) | ● (threshold, refraction) | · | ○ | 2 |
| E Disintegration | ● | ● (dispersion) | ● (fragments from glyph or text) | ● (dissolve edge) | · | ● (reverse) | 1 |
| F Cosmic / gravity | ● | ● (accretion, galaxy) | ○ (disc) | ● (lensing, nebula) | · | ● | 1, lensing own layer only |
| G Growth | ○ | ○ | ● (branching, facets) | ○ (bioluminescence glow) | · | ● | 1 |
| H Time / reality | ○ | · | · | ● (duplication, freeze tint) | · | ● (time remap, echo) | 1 |
| I Atmosphere / weather | ● | ● (wind, vortex) | · | ● (scattering, caustics) | ● (accumulation) | ○ | 1 |

## 3. Shared behaviours: where each lives

These are the brief's §8 behaviours. Rule [R]:
- a behaviour that **moves** things is a **Field & Flow operator** or a **Core motion**;
- one that **makes geometry** is a **Shape & Growth operator**;
- one that **changes pixels** is a **Light & Surface pass**;
- one that **orders** things is **Choreography**.

Each is one reusable operator, never per-effect code.

| Behaviour | Home | Form |
|---|---|---|
| Expansion / implosion | Core motion (radial ballistic / orbital infall) [V] + Choreography | `radialVelocity` sign; act curves |
| Attraction / repulsion | Field & Flow `attractors` (negative repels) [V] | Field term |
| Turbulence | Field & Flow `curl` [V] + `EffectNoise` | Field term; shader noise for pixels |
| Vortex motion | Field & Flow `vortices` with `inflow` [V] | Field term |
| Flow | Field & Flow [V] | Field |
| Oscillation / pulsation | Core motion `sway`/`bob`/`wave` [V]; Choreography curves for pass uniforms | Curve |
| Branching | Shape & Growth operator (generalised `boltPath`) | Geometry → strokes |
| Fragmentation | Shape & Growth: Voronoi fragments of a silhouette → particles with tracks | Geometry → particles |
| Reconstruction | Choreography reverse playback of baked tracks | Time remap |
| Dissipation | Core material fade + Field & Flow drag/diffusion | Particle |
| Morphing | Shape & Growth path morph (resampled, equal point count) | Geometry, closed-form |
| Distortion | Light & Surface `distort` pass | Pass |
| Accumulation | Environment (baked settle onto lines or glyph edges) | Baked track end state |
| Eruption | Choreography act + Core emitter burst + Field & Flow lift | Composition |
| Shockwave propagation | Light & Surface `shockwave` pass (refraction ring) + Core ring kind [V] + Field & Flow impulse | Composition |

## 4. Composition diagrams

Each is written as recipe blocks ([Recipe Specification](HALO_CINEMATIC_RECIPE_SPECIFICATION.md)) on one timeline.

### Portal

```mermaid
sequenceDiagram
  participant T as Choreography
  participant G as Shape & Growth
  participant P as Core Particle
  participant F as Field & Flow
  participant L as Light & Surface
  T->>G: act "open" 0.0–0.6 s: ring SDF radius 0→R (ease-out-back)
  T->>L: pass distort(kind: swirl, centre, radius←ring, strength curve 0→1→0.6)
  T->>F: vortex at centre, inflow 0.3 (energy wisps)
  F->>P: 120 sparks baked on tracks (spiral in)
  T->>L: glow + flash at "open" beat
  T->>G: act "stabilise" 0.6–3.6 s: ring breathes (pulsation curve)
  T->>G: act "close" 3.6–4.4 s: ring radius R→0, distort strength→0, implosion flash
```

### Explosion

```mermaid
sequenceDiagram
  participant T as Choreography
  participant P as Core Particle
  participant F as Field & Flow
  participant L as Light & Surface
  T->>L: beat "detonate" t=0.3: flash (wash) + light falloff pass
  T->>L: shockwave pass: ring radius v·(t−0.3), refraction amplitude decays
  T->>P: debris (shards, gravity, drag), sparks (ember material)
  T->>F: smoke puffs advected by curl + radial impulse (billow material)
  T->>L: heat shimmer pass over the fireball region, 0.3–2.0 s
  T->>P: camera shake (existing) at "detonate"
```

### Black hole

```mermaid
sequenceDiagram
  participant T as Choreography
  participant L as Light & Surface
  participant G as Shape & Growth
  participant F as Field & Flow
  participant P as Core Particle
  T->>L: lensing pass (radial distortion 1/r around centre, own layer at Tier 1, chat at Tier 2)
  T->>G: accretion disc (ellipse strokes, Doppler-brightened side)
  T->>F: attractor + vortex(inflow) → dust spirals in
  F->>P: dust on tracks, ember cooling as it falls
  T->>L: intensity curve rises then settles; photon ring glow
```

### Disintegration

```mermaid
sequenceDiagram
  participant T as Choreography
  participant G as Shape & Growth
  participant F as Field & Flow
  participant P as Core Particle
  participant L as Light & Surface
  T->>G: fragments from the glyph or message outline (text formation targets, Voronoi)
  T->>L: dissolve pass: noise threshold sweeps across the glyph, glowing edge
  G->>F: fragments released as the threshold passes them
  F->>P: wind + curl disperse fragments (tracks)
  T->>T: act "reconstruct": same tracks played backwards (time remap)
```

## 5. Does the current architecture support these compositions?

| Requirement | Status | What is missing |
|---|---|---|
| Several modules in one show | **Yes [V]:** modules compose onto the same `EffectStage`; recipe `layers` then `fields` | Other modules' blocks |
| Deterministic, scrubbable | **Yes [V]:** tracks are baked; passes are pure functions of `(pixel, t, uniforms)` [R] | Pass uniforms stored in the script |
| Coordinated timing | **Partial:** literal `delay`s [V] | Choreography: labelled acts, beats, curves; modules referencing labels |
| Per-pixel stage | **No [V]** | Light & Surface passes on the effect layer |
| Bending the chat behind | **No [V]:** sibling overlay | Host hook: `EffectsOverlay` publishes an `EffectScreenPass`; `TimelineView` applies `.distortionEffect` to its content |
| Shapes as sources (fragments from a glyph) | **Partial:** text formation places particles on text [V] | Shape & Growth: silhouettes → fragments |
| Budgets across modules | **Yes [V]:** `EffectCost` adds per block; `EffectBudget` refuses | Pass costs (count, area) once passes exist |
| Graceful degradation | **No** | Quality service: identity layers, degrade order |

**Verdict:** the composition model (one stage, modules writing one script, one renderer) fits all four reference compositions. The gaps are three additions, not a rework:
1. Choreography;
2. Light & Surface passes, plus the host hook;
3. Shape & Growth.

The quality service is the fourth, and it is a policy rather than an engine.
