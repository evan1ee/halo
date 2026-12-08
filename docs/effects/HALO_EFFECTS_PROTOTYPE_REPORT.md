# Halo Effects — Isolated Technical Prototype Report

**Date:** 2026-12-08  
**Methodology:** All prototypes were implemented in isolated scratch scripts (`scratch/oss_prototypes/run_prototypes.mjs` and `run_proto_r2.mjs`) without modifying any production files. Each prototype was rendered side-by-side against unmodified production Halo across Dark and Light Mode via headless Chromium Canvas 2D and benchmarked over 120 frames at `390×844` phone resolution.

---

## 1. Prototype Summary & Decisions

### Prototype A — Dual-Harmonic Organic Sway & Bob (Sparkle-Inspired)
- **Algorithm:** Replaces single-sine `sway * sin(r*t + p)` with closed-form `sway * (0.74 * sin(r*t + p) + 0.26 * sin(r*1.87*t + p*1.63 + 1.1))` (and `0.76/0.24` with `1.79` ratio for `bob`).
- **Representative effects tested:** `snow`, `cherry_blossom`, `fireflies`, `dandelion_wishes` (`proto_A_organic_motion.png`).
- **Visual & motion finding:** Breaks synchronized pendulum alignment across drifting snow crystals, petals, and dandelion seeds while keeping exact bounded amplitude (`<= 1.0 × sway`) and zero frame-rate dependence.
- **Performance (120-frame avg, 390×844):**
  - `snow`: `0.401 ms` → `0.323 ms` (`-0.078 ms`, within noise)
  - `cherry_blossom`: `0.108 ms` → `0.106 ms` (`-0.002 ms`)
  - `fireflies`: `0.052 ms` → `0.050 ms` (`-0.002 ms`)
  - `dandelion_wishes`: `0.098 ms` → `0.096 ms` (`-0.002 ms`)
- **Decision:** **ADAPT**

### Prototype B — Keplerian Angular-Momentum Inward Vortex Spiral (Gnist-Inspired)
- **Algorithm:** For inward `.orbital` particles (`radialVelocity < -25 && startRadius > 4`), replaces linear radius clamping (`max(0, r0 + vr*t)`) and constant `ω` with exponential infall `r(t) = r0 * exp(-k*t)` (`k = min(2.2, |vr|/r0)`) and the exact analytical integral of `ω(r) ∝ r^-0.65`: `theta(t) = phase + angularVelocity * (exp(0.65*k*t) - 1) / (0.65*k)`.
- **Representative effects tested:** `black_hole`, `portal` (`proto_B_vortex_spiral.png`).
- **Visual & motion finding:** **Clear visual win.** In `black_hole`, sparse uniformly spaced outer streaks transformed into a dense, accelerating relativistic accretion swirl tightly hugging the photon ring, and never snap abruptly at `r = 0`.
- **Performance (120-frame avg, 390×844):**
  - `black_hole`: `0.068 ms` → `0.063 ms` (`-0.005 ms`)
  - `portal`: `0.054 ms` → `0.052 ms` (`-0.003 ms`)
- **Decision:** **ADAPT**

### Prototype C1 — Smooth Incandescent Thermal Spark Cooling (Vortex / Gnist-Inspired)
- **Algorithm:** Replaces the abrupt `age < 0.07 ? WHITE : p.color` snap on `.spark`/`.comet` with a smooth quadratic cooling envelope over the first 18% of life (`heat = max(0, 1 - progress / 0.18); cool = heat * heat`), overlaying an incandescent white core of radius `headRadius * (0.65 + 0.35 * cool)` at opacity `alpha * cool`.
- **Representative effects tested:** `fireworks`, `campfire`, `fired_up` (`proto_C_aurora_thermal.png`).
- **Visual finding:** Produces smoother, more luminous firework burst cores and ember ignitions with zero visual pop at `70 ms`.
- **Performance (120-frame avg, 390×844):**
  - `fireworks` (686 particles): `0.364 ms` → `0.346 ms` (`-0.018 ms`)
  - `campfire` (124 particles): `0.104 ms` → `0.099 ms` (`-0.005 ms`)
  - `fired_up` (144 particles): `0.110 ms` → `0.108 ms` (`-0.002 ms`)
- **Decision:** **ADAPT**

### Prototype C2 — Vertical Shimmering Polar Aurora Curtains (Sparkle-Inspired)
- **Round 1 finding (failure caught by visual inspection):** First prototype layered faint vertical columns (`alpha * 0.48 * shimmer^2`) over the full horizontal ribbon, and an unanchored string match failed to hit the `ribbon` branch — rendered output looked identical to original Halo.
- **Round 2 refinement (`proto_R2_aurora_maple.png`):** Replaced the flat horizontal ribbon fill (strictly when `twinkle == true`) with a soft undulating curtain wash (`alpha * 0.24`) plus 44 overlapping vertical shimmering Gaussian-folded columns featuring a bright lower emission edge fading upward into deep violet (`rgb(0.42, 0.14, 0.88)`).
- **Visual finding:** **Dramatic visual win.** Transformed `aurora` from stacked wavy horizontal hills into unmistakable shimmering Northern Lights curtains in both Dark and Light Mode. Round 2 also proved that `ocean_wave` must NOT share the vertical curtain path, validating strict `particle.twinkle == true` gating.
- **Performance (120-frame avg, 390×844):**
  - `aurora`: `0.071 ms` → `0.376 ms` (`+0.305 ms/frame` — still only 2.3% of a 16.6ms 60fps budget).
- **Decision:** **ADAPT** (strictly gated on `particle.twinkle == true` in `aurora` only).

### Prototype D — 3-Species Botanical Leaf Primitives with Veins (Sparkle-Inspired)
- **Round 1 finding (defect caught by visual inspection):** A 360°-symmetric 5-point maple polygon read slightly star-like at small scale in `tropical_bloom` and `wind_gust`.
- **Round 2 refinement (`proto_R2_aurora_maple.png`):** Replaced with an upright asymmetric 5-lobe botanical maple silhouette (tall crown lobe, 2 wide upper lobes, 2 basal lobes + petiole stem + palmate veins) alongside an oval broadleaf with 3 pairs of curved lateral veins and a slender pointed birch leaf, deterministically keyed by `Int(abs(phase * 100)) % 3`.
- **Visual finding:** **Clear visual win.** `autumn_leaves` and `wind_gust` immediately read as rich multi-species botanical foliage with zero star confusion.
- **Performance (120-frame avg, 390×844):**
  - `autumn_leaves`: `0.067 ms` → `0.083 ms` (`+0.016 ms/frame`)
  - `wind_gust`: `0.057 ms` → `0.058 ms` (`+0.001 ms/frame`)
- **Decision:** **ADAPT**

---

## 2. Rejected Experiments & Reasons

| Candidate | Source | Reason Rejected |
|---|---|---|
| Stateful `tick(dt)` / `update(dt)` loops | Sparkle, Vortex, Gnist | Breaks Halo's O(1) closed-form determinism, timeline scrubbing, and exact audio/haptic synchronization. |
| `Turbulence.js` trig hash | Gnist | Source inspection showed discontinuous frame-to-frame white noise (`sin(t * 43758.5453)`), producing jitter rather than smooth wind. |
| `VortexView` `CATransform3D` / `colorMultiply` filters | Vortex | Per-particle offscreen SwiftUI Canvas filter passes hurt mobile GPU performance and have zero Web parity. |
| Raster `circle.png` presets & Sparkle butterfly/fire/snow geometry | Vortex, Sparkle | Halo's existing vector primitives (3 snow crystals + feathered tufts, asymmetric S-swaying flames, veined/spotted butterflies) are visually superior. |
| `stretchFactor` velocity bounding-box stretch | Vortex | Halo's closed-form motion trails (`position(at: age - trail)`) already curve naturally along particle trajectories. |
