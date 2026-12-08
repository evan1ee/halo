# Halo Advanced Effects — Performance Report

## Method

- **Environment:** [lab harness](HALO_ADVANCED_EFFECTS_PROTOTYPE_REPORT.md#harness), `mode=perf` with 240 frames per effect. Headless Chromium on an Apple Silicon Mac; stage 390×844; seed 42.
- **What a frame time covers:** a full `drawEffectScript`, followed by a 1-pixel `getImageData` that forces the raster to complete.
- **Comparison:** the baseline is the frozen engine at `3f69258a`. Baseline and current run in the same page and process, so the delta is meaningful.
- **Caveat on absolute values:** they include readback and headless overhead, so they are not on-screen frame cost and must not be compared with older acceptance numbers.
- **Noise:** run-to-run noise is about ±0.5 ms at p95.
- **Run date:** 2026-12-08, on the final code.

## Web Results (ms per frame)

| Effect | Particles | Dark p50 base → now | Dark p95 base → now | Light p50 base → now | Light p95 base → now |
|---|---:|---|---|---|---|
| campfire | 124 | 3.1 → 3.5 | 4.5 → 5.3 | 4.7 → 5.0 | 6.0 → 6.8 |
| fired_up | 144 | 3.4 → 3.5 | 4.5 → 4.6 | 4.7 → 4.5 | 5.8 → 5.6 |
| volcano | 145 | 5.3 → 5.2 | 8.1 → 7.7 | 6.8 → 6.6 | 9.4 → 9.8 |
| snow | 129 → 137 | 3.1 → 3.1 | 3.8 → 3.8 | 4.8 → 4.8 | 6.3 → 5.6 |
| autumn_leaves | 85 | 2.0 → 2.1 | 2.7 → 2.3 | 2.1 → 2.1 | 2.4 → 2.4 |
| cherry_blossom | 99 | 2.0 → 2.0 | 2.3 → 2.3 | 2.1 → 2.0 | 2.4 → 2.3 |
| spotlight | 48 | 4.6 → 4.8 | 4.9 → 5.3 | 6.1 → 5.9 | 6.4 → 6.2 |
| celebration | 195 | 0.7 → 0.8 | 1.0 → 1.0 | 0.7 → 0.7 | 1.0 → 1.0 |
| champagne | 190 | 2.0 → 2.0 | 2.5 → 2.5 | 1.8 → 1.8 | 2.2 → 2.3 |
| golden_rain | 167 | 5.7 → 5.7 | 6.1 → 6.2 | 7.2 → 7.4 | 7.6 → 7.8 |
| victory | 152 | 5.7 → 5.7 | 6.2 → 6.1 | 7.3 → 7.3 | 7.9 → 7.9 |
| make_it_rain | 140 | 2.5 → 2.5 | 3.0 → 3.0 | 2.7 → 2.6 | 3.3 → 3.4 |
| *fireworks (control, unchanged)* | 686 | 1.9 → 1.9 | 6.2 → 6.4 | 3.4 → 3.6 | 7.9 → 7.5 |
| *aurora (control, Tier-A)* | 92 | 12.9 → 13.0 | 15.7 → 15.7 | 14.0 → 14.4 | 16.7 → 17.3 |

### Reading the results

- **Campfire is the only real cost.** p95 rises by +0.8 ms in both themes, coming from five-lobe billow smoke plus three-layer flames. It stays far below the 16.7 ms frame budget, so it is accepted.
- **Every other change is within noise.** The two control effects, which have no code changes, move by as much as ±0.6 ms.
- **Volcano billow was rejected because of cost.** The earlier measurement with billow enabled was p95 8.6 → 16.9 ms on Dark. The adopted version measures 8.1 → 7.7 ms.

## Prototype-stage cost (isolated primitives)

| Primitive | Cost |
|---|---|
| Combustion flame | +0.5 ms p50 / +0.8 ms p95 over the teardrop, on the `fire` scene |
| Billow smoke | p50 0.7 → 1.5 ms on the 40-puff `smoke` scene. This is why billow is confined to low-count use |
| Glide, gust, defocus, beam light, flip shading | not distinguishable from noise. All are O(1) scalar maths per particle with no extra draw calls, except the defocus layer's 8 radial-gradient discs |

## Memory and allocation

- **No new per-frame allocations on Web.** The module-level `frame` record is reused. Gradients are created per draw, as the existing primitives already did.
- **No new per-frame allocations on iOS.** `FrameEnv` is a stack value.
- **Script size:** `lights` adds two small structs for spotlight. `material` adds one optional field per particle.

## Low Power Mode

- **Thinning is preserved.** Low Power index-hash thinning (`density < 1`) still drops particles, and the survivors keep their `material`. The scope test checks this on both platforms with campfire at density 0.55: fewer embers, but more than zero, and the same duration.
- **No new primitive bypasses thinning.**

## iOS

- **Simulator runs only.** iOS was exercised in the Simulator (unit tests and `ImageRenderer` evidence renders). These runs are not performance measurements.
- **Device profiling is PENDING.** Physical-device GPU and frame-pacing profiling has not been done; see [Final Acceptance](HALO_ADVANCED_EFFECTS_FINAL_ACCEPTANCE.md).
