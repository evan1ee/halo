# Halo Advanced Effects — Integration Report

Architecture decision: **no architectural change.** Every technique is a closed-form function of `(particle, t)` added to the existing script/renderer pair, so determinism, scrubbing, Low Power thinning, and iOS/Web lockstep are preserved. New primitives live in one file per platform:

- Web: `web/src/features/effects/effectAdvanced.ts`
- iOS: `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/Engine/EffectAdvanced.swift`

**Scope control.** Shared kinds (`spark`, `smoke`, `flame`, `confetti`, `flake`, `star`) are used by up to 64 effects. Adopted looks are therefore opt-in through one optional per-particle field, `material` (`combustion | ember | billow | paper | foil | dust | defocus`). It is assigned in a post-pass that makes **no RNG draws**, so every other particle in an effect keeps its seeded values. New cues are appended at the **end** of a choreography, because `cue()` draws from the seeded stream. The census proves only intended fields changed ([Visual Validation](HALO_ADVANCED_EFFECTS_VISUAL_VALIDATION.md)).

**Evidence platforms.**

| Evidence | Platform | Scope |
|---|---|---|
| Pixel diff, census, similarity, perf | Web | All 119 effects |
| Rendered frames | Web **and** iOS Simulator, baseline and current | All adopted techniques: campfire, fired_up, volcano, snow, autumn_leaves, spotlight, celebration, champagne. Also rendered: rain, wind_gust, prism_beam, ufo_beam and disco_ball |
| Golden-value unit tests | Both | Shared maths |

cherry_blossom was rendered on iOS **current** only. golden_rain, victory and make_it_rain were **not rendered on iOS**; for them, the iOS evidence is the shared sheet-material code path (verified on celebration and champagne) plus the unit tests.

Dependencies added: **none**. External code copied: **none** (see [Research](HALO_ADVANCED_EFFECTS_RESEARCH.md)).

---

## 1. Combustion flame — adopted

| | |
|---|---|
| Limitation | Flames rendered as separate teardrops with white, clipped cores (`evidence/fire_campfire_*.png`, top rows) |
| Hypothesis | Three nested, feathered tongues sharing one root, plus harmonic flicker and late-life necking, read as one living fire |
| Evidence | `fire` prototype; integrated campfire (both themes); iOS/Web parity sheet `evidence/parity_ios_web_campfire.png` |
| Rationale | Biggest visible defect in the catalogue; renderer-only, O(1) |
| Implementation | `drawCombustionFlame` / `EffectAdvanced.drawCombustionFlame`; dispatched for `material == combustion` in `effectRenderer.ts` / `EffectRenderer.swift`. Opt-in: campfire (`expandedE`), fired_up (`express` / `Mood.swift`), volcano (`expandedD`) |
| Validation | Pixel diff limited to those effects; similarity nearest neighbours unchanged |
| Perf | campfire p95 +0.8 ms Dark / +0.8 ms Light; fired_up and volcano within noise ([Performance](HALO_ADVANCED_EFFECTS_PERFORMANCE_REPORT.md)) |
| Limitations | Still a 2D silhouette. No heat distortion. The other 7 flame users are intentionally unchanged (not opted in) |

## 2. Black-body ember cooling — adopted

| | |
|---|---|
| Limitation | Sparks kept their spawn colour and size until they faded |
| Hypothesis | `heat = (1−p)^1.6` mapped onto a white→yellow→orange→red→dark ramp, with radius ×(0.5+0.5·heat), reads as cooling embers |
| Implementation | `emberColor`, `emberHeat`; spark branch for `material == ember`; assigned by `isWarmEmber` colour test in campfire, fired_up and volcano |
| Validation | `effectAdvanced.test.ts` / `EffectAdvancedTests.swift`: ramp endpoints and monotonic cooling |
| Perf | none measurable |
| Limitations | The colour test means a warm-coloured spark in an unrelated effect is only affected if that effect opts in |

## 3. Billow smoke — adopted for campfire, **rejected for volcano**

| | |
|---|---|
| Limitation | Smoke was invisible on Dark and a featureless disc on Light |
| Hypothesis | Five seeded lobes with √t growth, upward shear, solid-body roll and theme-aware tone read as a plume |
| Implementation | `drawBillowSmoke`, `smokeTone`; `material == billow` in the back and front paths |
| Evidence | `evidence/smoke_billow_light.png` |
| Rejection | Volcano has many large ash puffs. Billow doubled its p95 (8.6 → 16.9 ms Dark) and made the ash a bright mass. Reverted for volcano (comment in `expandedD.ts` / `ExpandedD.swift`); volcano is back at baseline cost |
| Validation | Scope test pins billow to `campfire` only |
| Limitations | Five gradient fills per puff. Kept off high-count effects for that reason |

## 4. Snow depth, defocus, gust and tumble — adopted

| | |
|---|---|
| Limitation | Snow was a single flat plane with independent sway and no wind |
| Hypothesis | Aerial perspective, a near-lens defocus layer, one shared gust front with parallax, and 3D crystal tumble give depth and weather |
| Implementation | New closed-form motion `gust` (`particlePosition` / `Particle.position`); defocus branch `drawDefocusFlake`; far layer α 0.62; crystal flip; 8 defocus flakes appended at the end of `snow` (`classics.ts`, `Snow.swift`) |
| Validation | Golden-value test for `gust` (x = 220.9060929317884) on both platforms; census shows snow's first 129 particles are byte-identical, plus 8 appended |
| Perf | Unchanged within noise |
| Limitations | The gust is one front for the whole scene, not a turbulent field. Rain, fog, freeze and alpine_gust were reviewed and not changed |

## 5. Falling-plate glide — adopted

| | |
|---|---|
| Limitation | Leaves and petals only swayed left and right at constant fall speed |
| Hypothesis | Falling-plate kinematics — fast through the swing centre, stall at the ends, bank with the swing — read as real leaves |
| Implementation | Motion `glide`; `fallingPlate(flutter, plate)` with `leaf` and `petal` presets; autumn_leaves (`express.ts` / `Nature.swift`), cherry_blossom (`classics.ts` / `CherryBlossom.swift`); confetti renderer applies bank and foreshortening |
| Evidence | `evidence/motion_leaf_glide_paths.png` |
| Validation | Golden values: glide position (100.3510499725365, 131.24842616352325); preset parameters for leaf and petal |
| Perf | Unchanged |
| Limitations | Kinematic, not aerodynamic. rose_petals and other falling-sheet effects were not opted in |

## 6. Beam-lit dust — adopted

| | |
|---|---|
| Limitation | Dust motes were as bright outside spotlight beams as inside |
| Hypothesis | Motes lit by an analytic cone make the light visibly occupy space |
| Implementation | `LightCone` (origin, angle, spin, spread, reach, start, life) on `EffectScript.lights`; `beamIllumination`; spark `material == dust` scales α and size; spotlight declares 2 cones |
| Evidence | `evidence/light_spotlight_dust_dark.png` |
| Validation | Beam test: lit > 0.3 on-axis at t = 0.5 and near zero off-axis |
| Perf | spotlight p95 +0.4 ms Dark, −0.2 ms Light (noise) |
| Limitations | No occlusion or shadowing. ufo_beam was not opted in (no `LightCone` declared), so it renders exactly as before |

## 7. Paper / foil sheet shading — adopted

| | |
|---|---|
| Limitation | Paper, foil and coins shared one flat fill |
| Hypothesis | Flip-angle diffuse shading for paper and a sharp specular glint for metallic colours separate materials without a material engine |
| Implementation | `flipShade`; `assignSheetMaterials()` over sheet shapes 0, 1, 2, 6, 7; celebration, champagne, golden_rain, victory, make_it_rain |
| Parity fix found here | iOS coin (6) and banknote (7) shapes ignored the computed sheet colour. Fixed with a shared `sheetColor` computed before the shape switch |
| Validation | Scope test pins foil/paper to exactly those 5 effects |
| Perf | Unchanged |
| Limitations | Glint direction is fixed (one virtual light). The gold_star opt-in was removed because shape 13 has its own gradient |

## 8. Sensory fixes — adopted

There are three timeline-only fixes: glitch_rain zap at 0.45 s, a red_alert third-beat zap, and a volcano aftershock bassDrop. Details are in the [Sensory Report](HALO_ADVANCED_EFFECTS_SENSORY_REPORT.md).

## Rejected (brief)

| Technique | Reason |
|---|---|
| Stateful curl-noise / fluid advection (tsParticles path generator) | Not evaluable at arbitrary t; breaks scrubbing and parity |
| Heat-distortion shimmer | Needs pixel readback on Canvas 2D or a Metal shader with no Web twin |
| General material engine | One optional descriptor covers every observed defect |
| Billow smoke for volcano | p95 doubled and the ash read worse |
| Foil for gold_star | No-op, because the star shape has its own gradient |
| Curl-noise wander for fireflies/butterflies | No rendered deficiency |
