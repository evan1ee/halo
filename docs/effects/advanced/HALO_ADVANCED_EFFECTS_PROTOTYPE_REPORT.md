# Halo Advanced Effects — Prototype Report

**Platform: Web only.** Prototypes ran in the Canvas 2D lab; the Swift renderer was not prototyped. Every adopted technique was then rendered on the iOS Simulator after integration (see [Visual Validation §5](HALO_ADVANCED_EFFECTS_VISUAL_VALIDATION.md#5-ios--web-parity)).

Every roadmap item was prototyped *before* integration, on identical seeded particles, rendering the old primitive and the candidate side by side. Only candidates that beat the baseline in rendered frames (both themes) and stayed within budget were integrated (see [Integration Report](HALO_ADVANCED_EFFECTS_INTEGRATION_REPORT.md)).

## Harness

Dev-only lab in `web/effects-lab/` (not shipped; served by the normal Vite dev server, outputs git-ignored):

| File | Role |
|---|---|
| `index.html`, `main.ts` | Lab page. Modes via query string: `sheet` (contact sheets), `proto` (prototype scenes), `perf` (frame timing), `census` (per-effect particle/cue fingerprint), `diff` (pixel diff), `sim` (similarity fingerprint) |
| `prototypes.ts` | Six scenes — `fire`, `smoke`, `snow`, `leaf`, `light`, `material` — each draws the same particles with the baseline primitive (top) and the candidate (bottom) |
| `capture.mjs` | Playwright driver: `node effects-lab/capture.mjs <out.png or -> "<query>"`; prints `window.__perf` JSON |
| `zoom.py` | Crops/zooms sheets into the evidence images |
| `.baseline/` | Frozen copy of the engine at `3f69258a` (`git archive`), imported as the `baseline` implementation so every comparison is against the pre-Phase-2 code, not a moving target |

Run (Node 22 required by Vite's bundler): `npm run dev` in `web/`, then e.g.
`node effects-lab/capture.mjs out/fire.png "mode=proto&name=fire&theme=dark&times=0.4,1.0,1.8&bench=1"`.

Timing note: lab timings are headless Chromium on Apple Silicon and include a `getImageData` flush per frame to force the raster work to complete, so absolute values are higher than on-screen frame cost and not comparable to earlier acceptance numbers. Only the baseline-vs-candidate *delta* is used.

## Results

| Prototype (Web) | Hypothesis | Iterations (what failed) | Outcome | Bench (p50 / p95, ms, Dark) | Evidence |
|---|---|---|---|---|---|
| `fire` | Layered feathered tongues + harmonic flicker + black-body embers read as one fire instead of stickers | v1 tongues too thin → dull red drops; fixed by wider tongues, envelope fading with progress, orange shed flamelet, taller base | **Adopt** | +0.5 / +0.8 | `evidence/fire_campfire_dark.png`, `fire_campfire_light.png` |
| `smoke` | Five-lobe sheared billow with √t growth reads as a plume, visible on both themes | v1 density too high (volcano ash = white blob) → density 0.13 Dark / 0.15 Light, Dark tone target luma 0.55 | **Adopt (campfire only)** — volcano rejected on cost, see Integration | 0.7 → 1.5 (prototype scene, 40 puffs) | `evidence/smoke_billow_light.png` |
| `snow` | Depth layers + defocus + shared gust + tumble give space and weather | v1 defocus flakes had a rim → read as grey bubbles; made edge-less and fainter (peak α 0.2 Dark / 0.26 Light) | **Adopt** | ≈ unchanged | `evidence/snow_depth_dark.png` |
| `leaf` | Falling-plate glide (fast swing centre, stall at extremes, bank) beats pure sway | v1 shared params made leaves and petals converge (similarity +0.044) → split `leaf`/`petal` plates | **Adopt** | ≈ unchanged | `evidence/motion_leaf_glide_paths.png` |
| `light` | Dust lit by the cone makes light occupy space | v1 beam invisible (static cone, wrong aim) → spotlight-style phase-aimed sweeping cone; added `spin` to `LightCone` | **Adopt** | ≈ unchanged | `evidence/light_spotlight_dust_dark.png` |
| `material` | Flip-angle diffuse + foil glint separates paper from metal | gold-star opt-in turned out a no-op (shape 13 has its own gradient) → dropped from sheet shapes | **Adopt (sheet shapes 0,1,2,6,7)** | ≈ unchanged | `evidence/material_foil_paper.png` |
| `sensory` | Peaks without transients exist and can be fixed by timeline edits only | First pass over-flagged fireworks (haptics are derived from boom cues) → triaged | **Adopt 3 fixes** | n/a | [Sensory Report](HALO_ADVANCED_EFFECTS_SENSORY_REPORT.md) |

Rejected during prototyping: heat-distortion shimmer (no Canvas 2D displacement without per-frame pixel readback; no SwiftUI twin without a Metal shader) and curl-noise displacement for fireflies/butterflies (no confirmed deficiency) — see [Research](HALO_ADVANCED_EFFECTS_RESEARCH.md).
