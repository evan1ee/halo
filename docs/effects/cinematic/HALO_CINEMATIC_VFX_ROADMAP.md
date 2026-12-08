# Halo Effects: Cinematic VFX Roadmap

Tags: **[V]** verified from code, **[R]** recommendation, **[U]** unverified.

**Order rule:** build capabilities that unlock the most families first, and validate existing effects after every step.

**Scope:**
- iOS only (Web follows after 500 effects, per the iOS-first plan).
- No step rewrites a working engine.

## 1. Priority classification

| Priority | Capability | Unlocks (families) | Status |
|---|---|---|---|
| **P0** | Module contract, baked tracks, cost budget | All (foundation) | **Built [V]:** `Modules/EffectCapabilityModule.swift`, `Modules/EffectBudget.swift` |
| **P0** | Field & Flow (curl, vortex, attractor, wind) | B, E, F, I; parts of A, D | **Built [V]:** `Modules/FlowFieldModule.swift`; no shipped effect uses it yet |
| **P0** | Rename `EffectModule` → `EffectCapabilityModule` (clash with `HaloDomain.EffectModule`) | — | Done in this branch |
| **P1** | Choreography: timeline acts, beats, curves, time remap | A, E, H; all sequencing | **Built [V]:** `Modules/EffectChoreography.swift` |
| **P1** | `EffectNoise` shared service (extract from Field & Flow; Metal twin) | B, D, F, I + all passes | **Built [V]:** `Modules/EffectNoise.swift` (Metal twin in `Shaders/EffectPasses.metal`) |
| **P1** | Quality service: tier resolution, identity, degrade order | All | **Built [V]:** `Modules/EffectQuality.swift` |
| **P1** | Light & Surface passes on the effect layer (distort, threshold, color, volume) | A, B, C, D, E, F, I | **Built, inert [V]:** shaders compile only with the Metal Toolchain installed; substitutes play meanwhile |
| **P2** | Shape & Growth: ring/disc SDF, branch, fragments, morph | A, C, E, G; parts of D, F | **Built [V]:** `Modules/ShapeGrowthModule.swift` |
| **P2** | Host hook: timeline distortion (Tier 2) | A, F, H (bending the chat) | API built, not wired (UIKit-backed `List`) |
| **P2** | Environment: accumulation, frost, sky ramps | I; parts of D | **Built [V]:** `Modules/EnvironmentModule.swift` |
| **P3** | Native grid fluid (CPU bake; compute only if measured necessary) | D (ink, liquid vortex), B (volumetric smoke) | Missing |
| **P3** | Bloom (two-pass) and instancing | Tier-3 polish | Missing |

## 2. Incremental implementation order

Each step lands on its own, keeps every existing golden, and ends with the validation listed under it.

1. **Foundation hardening (P0).**
   - Rename the protocol.
   - Add recipe `schema`.
   - Run the module tests, all effect suites, lint and boundaries.
   - *Validate:* goldens unchanged; `EffectModuleTests` green; the catalogue fits `EffectBudget.standard`.
2. **Choreography (P1).**
   - `Timeline` type in the script.
   - Time references and curves in recipes.
   - Time remap in the player.
   - Convert one Swift choreography (`portal`) to labelled acts *without changing its output*.
   - *Validate:* `portal`'s golden unchanged; a remapped test show reverses exactly (frame at `t` equals the frame at `T − t` of the reversed show).
3. **EffectNoise + Quality service (P1).**
   - Extract the noise; Field & Flow output must be bit-identical.
   - Tier resolution (GPU family, thermal state, Low Power) stored per show.
   - *Validate:* Field & Flow golden unchanged; a unit test drives tier selection with injected device facts (no real device needed).
4. **Light & Surface, first pass (P1).**
   - One `distortionEffect` (swirl / lens / shockwave) and one `colorEffect` (volume fog), both on the effect layer.
   - Uniforms come from the script at `t`.
   - *Validate:*
     - existing effects are pixel-identical (no pass means no change);
     - device harness: pass cost on the iPhone 16 and one older device;
     - frame p95 within the Tier budget.
5. **Volume pass versus CPU smoke (P1, measured).**
   - Render `morning_fog`'s fog as one volume pass behind a switch.
   - *Validate:* look reviewed side by side (with the user); device p95. Adopt only if it is cheaper **and** approved.
6. **Shape & Growth (P2).**
   - `ring` SDF (shader with a stroke substitute), `branch` (lift `boltPath`; `lightning`'s golden must be unchanged), `fragments` from glyph or text targets, `morph`.
   - *Validate:* `lightning` golden unchanged; fragment Voronoi deterministic; branch cost within budget.
7. **Reference compositions (P2).**
   - Build portal, explosion, black hole and disintegration *as recipes in a test-only book* to prove the composition model end to end at each tier.
   - Whether they replace shipped effects is a separate product decision.
   - *Validate:*
     - each holds identity across 8 seeds (census self-similarity ≥ floor);
     - Tier-1 render ≥ the similarity threshold to Tier 2;
     - device p95 per tier.
8. **Host hook (P2).**
   - `EffectScreenPass` published by `EffectsOverlay`, applied by `TimelineView`.
   - *Validate:* timeline scroll hitch rate with and without the pass (`XCTHitchMetric`, on device). Enable only at Tier 2.
9. **Environment (P2), then native grid fluid (P3).**
   - Fluid: CPU bake first; Metal compute only if the bake breaks the 150 ms Tier-3 budget.

## 3. Validation criteria (every step)

| Check | Tool | Pass |
|---|---|---|
| Existing effects unchanged | Goldens (`EffectScriptTests`, `EffectExpansionTests`, recipe tests) | Byte-identical hashes |
| Visual diversity | `EffectSimilarityCensusTests` | No regression from baseline |
| Budget | `EffectBudget.standard` over the catalogue | No violations |
| Device performance | Perf host harness (offscreen p95) + `XCTHitchMetric` (on screen) | Within the tier targets of the [rendering strategy](HALO_IOS_CINEMATIC_RENDERING_STRATEGY.md) |
| Identity across seeds and tiers | Census self-similarity | ≥ calibrated floor |
| Determinism | Same seed, same script (hash); scrub frame equals played frame | Exact |
| Repository gates | `swiftlint --strict`, `scripts/check-boundaries.sh`, HaloCore `swift test` | Green |

## 4. Missing measurements before committing to the GPU path [U]

1. Cost of a full-screen pass on the effect layer, by type.
2. Host-hook cost on a scrolling timeline.
3. On-screen versus offscreen frame time.
4. Volume pass versus CPU smoke.
5. CPU grid-fluid bake time.

Each is a single harness run; the roadmap's P1 step 4 gates on items 1 and 3.
