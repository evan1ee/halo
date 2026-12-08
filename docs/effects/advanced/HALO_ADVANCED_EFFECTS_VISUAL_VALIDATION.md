# Halo Advanced Effects — Visual Validation

Sections 1–4 are **Web** measurements; §5 covers the iOS Simulator. All numbers below come from the final code, re-measured on 2026-12-08 with the [lab harness](HALO_ADVANCED_EFFECTS_PROTOTYPE_REPORT.md#harness). The baseline is the frozen engine at `3f69258a`. Seed 42, stage 390×844.

## 1. Pixel regression — all 119 effects × 3 times (0.5, 1.2, 2.0 s) × 2 themes

`mode=diff`: mean absolute channel difference (0–255), baseline vs current.

| Result | Dark | Light |
|---|---|---|
| Pixel-identical | **107 / 119** | **107 / 119** |
| Changed | 12 | 12 |

The changed set is the same in both themes and is exactly the set of effects that opted in:

| Effect | Max diff Dark | Max diff Light | Cause |
|---|---:|---:|---|
| snow | 7.13 | 7.27 | depth, defocus, gust, tumble |
| fired_up | 3.99 | 3.99 | combustion + embers |
| cherry_blossom | 3.78 | 3.78 | petal glide |
| autumn_leaves | 2.65 | 2.65 | leaf glide |
| volcano | 2.00 | 2.06 | combustion + embers |
| campfire | 0.81 | 0.87 | combustion + embers + billow |
| make_it_rain | 0.51 | 0.51 | paper/foil |
| celebration | 0.39 | 0.39 | paper/foil |
| victory | 0.32 | 0.33 | paper/foil |
| champagne | 0.23 | 0.23 | paper/foil |
| spotlight | 0.21 | 0.21 | beam-lit dust |
| golden_rain | 0.06 | 0.07 | foil |

All protected Tier-A effects are **pixel-identical**: aurora, prism_beam, disco_ball, black_hole, rain, wind_gust and ocean_wave.

## 2. Script census — determinism

`mode=census` compares, for every effect, a fingerprint of each particle's seeded values (origin, velocity, delay, life, size, phase), plus duration, cues, flashes, shakes and haptics.

| Effect | Differences |
|---|---|
| snow | particles 129 → 137. The first 129 are byte-identical; 8 defocus flakes are appended |
| red_alert | adds cue `zap @ 1.55` |
| volcano | adds cue `bassDrop @ 1.02` |
| glitch_rain | cue `zap` moved from 0.55 to 0.45 |
| other 115 | identical |

So no change disturbed the seeded stream of any effect.

## 3. Identity — similarity

`mode=sim` builds, per effect, the show averaged over 8 timestamps, downsampled to 26×56 RGB, and compares effects by mean-centred cosine similarity. The guard is that changes must not make distinct effects converge.

| Effect | Nearest neighbour (unchanged in both themes) | NN sim Dark base → now | NN sim Light base → now | Largest pairwise rise (pair) |
|---|---|---|---|---|
| autumn_leaves | cherry_blossom / sunshine | 0.674 → 0.675 | 0.526 → 0.533 | +0.039 Light (cherry_blossom) |
| cherry_blossom | autumn_leaves | 0.674 → 0.675 | 0.486 → 0.525 | +0.041 Dark (wind_gust) |
| campfire | rose_petals / sky_lanterns | 0.671 → 0.693 | 0.902 → 0.905 | +0.032 Dark (fired_up) |
| fired_up | popcorn_pop | 0.559 → 0.545 | 0.517 → 0.529 | +0.048 Dark (volcano) |
| volcano | campfire / golden_rain | 0.650 → 0.638 | 0.874 → 0.875 | +0.048 Dark (fired_up) |
| snow | rain / freeze | 0.635 → 0.650 | 0.871 → 0.871 | +0.027 Dark |
| celebration | full_moon / standing_ovation | 0.709 → 0.730 | 0.250 → 0.221 | +0.046 Light (ocean_wave) |
| spotlight | slow_dance | 0.718 → 0.720 | 0.864 → 0.865 | +0.012 |
| champagne, golden_rain, victory, make_it_rain | unchanged | Δ ≤ 0.005 | Δ ≤ 0.003 | ≤ +0.016 |

No effect changed its nearest neighbour, and no pair rose by more than 0.05. The largest rise, fired_up ↔ volcano (+0.048 Dark), is expected because both now use the combustion flame; both still have a different nearest neighbour. Leaf/petal convergence was +0.044 with shared parameters; splitting the `leaf`/`petal` plates brought it to +0.039 Light / +0.001 Dark.

## 4. Light and Dark Mode

Every integrated technique was inspected in both themes.

- Smoke uses a theme-aware tone: lit grey on Dark (luma ≥ 0.55), ink grey on Light (luma ≤ 0.44).
- Billow density is 0.13 on Dark and 0.15 on Light.
- Defocus flakes peak at α 0.2 on Dark and 0.26 on Light.
- Evidence: `evidence/fire_campfire_dark.png` and `fire_campfire_light.png` (top row baseline, bottom row current), plus `smoke_billow_light.png`.

## 5. iOS / Web parity

**Method**

- `EffectRenderEvidenceTests` renders the Swift `EffectRenderer` through `ImageRenderer` on the iPhone 17 Simulator.
- It is opt-in. Set `TEST_RUNNER_HALO_EFFECT_RENDER_DIR`; optionally also `…_EFFECTS`, `…_THEMES` and `…_TIMES`.
- **Baseline:** rendered from a worktree at `3f69258a`, with the same test file copied in.
- **Current:** rendered from this branch.
- **Comparison:** the same 13 effects × 2 themes × t = 0.8 / 1.6 / 2.4 s, against Web sheets at the same times.

**Mean absolute difference, Web vs iOS (0–255)**

| Effect | Dark base / current | Light base / current |
|---|---|---|
| campfire | 1.2–1.7 / 1.2–1.7 | 1.5–1.8 / 1.5–1.9 |
| fired_up | 1.5–1.9 / 1.4–1.8 | 2.0–2.5 / 2.0–2.5 |
| volcano | 3.0–4.0 / 3.0–4.0 | 3.2–3.9 / 3.2–3.9 |
| snow | 1.0–1.6 / 1.0–1.5 | 0.6–0.7 / 0.6–0.7 |
| autumn_leaves | 0.7–1.1 / 0.7–1.1 | 0.8–1.2 / 0.8–1.2 |
| spotlight | 2.5–2.9 / 2.5–2.9 | 2.4–2.8 / 2.4–2.8 |
| rain, wind_gust, prism_beam, ufo_beam, disco_ball (controls) | 0.1–2.9, unchanged | 0.1–2.2, unchanged |

**What this shows**

- The integration did **not widen** any cross-platform gap: every per-frame value moved by at most 0.1.
- Each adopted technique reads the same on both platforms by eye:
  - campfire flames, embers and smoke
  - snow depth and defocus
  - leaf glide
  - spotlight beam-lit dust
  - celebration and champagne foil glints
- Committed samples: `evidence/parity_ios_web_campfire.png` and `evidence/platform_{campfire_light,snow_light,volcano_dark,disco_ball_dark}.png`. Each platform sheet has four rows: Web baseline, iOS baseline, Web current, iOS current.

**Differences found (all pre-existing)**

- **disco_ball:** the floating dots sit at different positions on the two platforms. This is a parity gap that predates Phase 2.
- **volcano:** the iOS backdrop edge glow is warmer and the late ash plume is fainter.
- **Beams and emoji:** small anti-aliasing and glyph-raster differences.
- Details are in [Baseline §3](HALO_ADVANCED_EFFECTS_BASELINE.md).
- One parity bug was found and fixed during integration: iOS coin and banknote shading.

**Limits**

- `ImageRenderer` output in the Simulator is not equivalent to on-screen rendering on a device GPU.
- Physical-device checks are **PENDING** ([Final Acceptance](HALO_ADVANCED_EFFECTS_FINAL_ACCEPTANCE.md)).
