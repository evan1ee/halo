# Halo Effects — Diversity and Creative Architecture Audit

Date: 2026-12-08. Baseline commit `41bf96de` (`feat/halo-web`). Scope: iOS effects engine (`ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`), its recipes, its tests, and the Web twin for portability only.

This is an audit, not an implementation. No production code, effect, dependency or Web code was changed.

## Documents

| Document | Contents |
|---|---|
| [HALO_EFFECT_CATALOG_119.md](HALO_EFFECT_CATALOG_119.md) | Every one of the 119 original effects (plus the 56 added since), measured from its script and its rendered frames |
| [HALO_VISUAL_SIMILARITY_REPORT.md](HALO_VISUAL_SIMILARITY_REPORT.md) | Perceptual vs technical similarity, repetition clusters, overused techniques, gaps, Wave A/B review |
| [HALO_MULTI_ENGINE_ARCHITECTURE.md](HALO_MULTI_ENGINE_ARCHITECTURE.md) | Today's single engine, capability map, five proposed modules, interfaces and budgets |
| [HALO_RECIPE_ARCHITECTURE_RECOMMENDATIONS.md](HALO_RECIPE_ARCHITECTURE_RECOMMENDATIONS.md) | Recipe limits, tiers A/B/C, per-effect assessment of 128 hand-written effects, schema v2 |
| [HALO_EFFECT_DIVERSITY_GUIDELINES.md](HALO_EFFECT_DIVERSITY_GUIDELINES.md) | Six identity dimensions, risk classes R0–R3, gates A–D, review checklist, balance rules |
| [HALO_EFFECT_ROADMAP_120_200.md](HALO_EFFECT_ROADMAP_120_200.md) | Design passes for the 56 built, 25 redesigned `seasons` effects, seeds for 200 → 500 |
| [HALO_500_EFFECT_SCALABILITY_PLAN.md](HALO_500_EFFECT_SCALABILITY_PLAN.md) | Strengths, debt, recommendations before 200 / 200 → 500 / before Web |

## 1. Scope correction: the catalogue is at 175, not 119

The brief describes 119 effects and 81 to come. The repository holds **175 on iOS** [V: `EffectRegistry.ids`]: the original 119, Wave A (9, Swift) and Wave B (47, JSON recipes), both committed on 2026-12-08. Web stays at 119 by decision. The audit therefore:

- inventories all 119 originals as asked, and the 56 newer effects with the same measurements (catalogue §3);
- evaluates Wave A/B retroactively against the new governance;
- plans the remaining 25 (`seasons`) instead of 81.

## 2. Method and evidence

| Evidence | Coverage | Status |
|---|---|---|
| Source reading: engine (script, stage, renderer, advanced materials, recipe interpreter, registry, player), every choreography's location and size | all | [V] |
| Script feature dump (temporary test harness, seed 42, 390×844) | 175 / 175 effects | [V] |
| Rendered contact sheets (production `EffectRenderer`, 4 frames each) | 175 × Dark, 175 × Light; every Dark sheet inspected by eye, Light spot-checked (30 effects) | [V] renders; [O] descriptions |
| Rendered similarity census (`EffectSimilarityCensusTests`) | 175 × 175, both themes | [V] |
| Structural similarity (cosine over script features) | 175 × 175 | [V] |
| Performance | iPhone 16, all 175 effects × 2 themes, 24 frames each, offscreen raster at 3× ([Scalability Plan §1.1](HALO_500_EFFECT_SCALABILITY_PLAN.md)). On-screen pacing/hitches not measured | [V] offscreen; **unverified** on-screen |
| Audio and haptics quality | cue/haptic *schedules* read from scripts; nothing was listened to or felt | **Unverified** |
| Motion quality between frames | inferred from 4 frames per effect plus motion models; no video review | Partly verified |

Simulator runs used a private simulator in an isolated worktree, so no other session's simulator or checkout was touched. The harness file was deleted before commit.

Labels used throughout: **[V] verified**, **[O] observation**, **[R] recommendation**.

## 3. Key findings

### 3.1 Architecture [V]

1. **One engine, one simulation model.** Every effect is a list of independent particles with closed-form trajectories, drawn on a CPU SwiftUI `Canvas` in three layers (back, additive light, front). 29 kinds, 10 motions, 7 materials, flashes/shakes/vignettes/veil, 52 synthesised sound cues, 5 haptic kinds, 5-second cap.
2. **That model is a strength** (determinism, scrubbable frames, cheap frames, easy Web parity) **and the root cause of sameness**: there is no field, fluid, growth, collision, accumulation, camera or post pass, so concepts that need them collapse into "particles around a glyph".
3. **Hidden vocabulary.** 28 drawn sub-shapes are selected by a numeric `trail` on unrelated kinds (confetti alone has 15). Recipes can't name them.
4. **Duplicate implementations.** Every hand-written effect exists in Swift and TypeScript (~7k + ~12.5k lines); a parity drift fix already shipped (`192bd504`).
5. **Recipes (v1)** are deterministic and self-validating but have no version, no timeline, no reuse, five of ten motions, and no named shapes; ~410 JSON lines per effect.

### 3.2 Diversity [V/O]

1. **The Centre-glyph halo template** (emoji centre + radial glow + spray + fade) is **45 of the original 119 (38%)** and **66 of 175**. The census confirms it: 13 of the 15 most alike original pairs (Dark) are inside it.
2. **Overused framing:** edge vignettes in 71% of originals, backdrop veil in 56%, upward drift is the main direction in 40%, 84% of particles are ballistic, warm hues are 53% of colour (green 6%).
3. **No original is a pure recolour** (no R3). The tightest pairs (`cheers`↔`gold_star` 0.914, `cheers`↔`fist_bump` 0.898) are R2 variants.
4. **Technical ≠ perceptual.** Effects built from the same parts often look different (`silly_honk`↔`pizza_party`: structural 0.978, rendered 0.14); effects built differently can look alike (`lightning`↔`alpine_gust`: 0.80 vs 0.90). Governance must use both.
5. **The current gate has blind spots:** it averages time away, and in Light Mode it measures the shared navy "night window" veil rather than the effect (top Light pairs are a comet, a blizzard, a wand trail and a rocket).
6. **Wave B** passes the gate but: all 47 are emoji-led, 17 are halo effects, median peak particles fell from 73 to 53, 70% share one swell-release rhythm, and several concepts don't survive the format (`jackpot` reels don't spin; `waterfall` reads as rain; `in_the_zone` has no blur). One R2 pair (`care_package`↔`study_buddy`). Possible render artefact in `thunderstorm`/`stormy` (**unverified**).

## 4. Most important architectural risks

| # | Risk | Why it matters | Mitigation |
|---|---|---|---|
| 1 | **Template lock-in through recipes** | v1 recipes make the halo template the cheapest thing to author; at 500 the catalogue would be majority halo | Named shapes, timeline, fragments (schema v2); balance rules in the guidelines |
| 2 | **No simulation beyond closed-form particles** | Caps the number of *genuinely* different effects that can exist | Bake-at-build modules (Field & Flow, Shape & Growth, Environment, Light & Surface) |
| 3 | **Identity gate blind to motion and weak in Light** | Lets motion-only and veil-only duplicates through | Temporal (Gate B) and structural (Gate C) fingerprints, human A/B (Gate D) |
| 4 | **Soft fills are the cost, and the new modules add soft fills** | iPhone 16: 8 effects above 8 ms per frame (max `genie_lamp` 11.6 ms), driven by smoke/fog/beam/ribbon area, not particle count (r = 0.05); three of the top three are Wave A | Soft-fill budget in the validator; on-screen hitch run for the 8. Cheaper smoke path done: p95 −1.4 to −3.0 ms on the smoke effects, same pixels ([Scalability Plan §1.1](HALO_500_EFFECT_SCALABILITY_PLAN.md)) |
| 5 | **Double implementation for Web** | 2× cost and drift risk per hand-written effect | Recipe-first authoring; migrate tier A/B at the Web port rather than hand-porting TS |
| 6 | **Hidden `trail` shape codes** | Unportable, undiscoverable, blocks recipe heroes | `Shape` enum + registry, legacy mapping keeps goldens |

## 5. Biggest creative opportunities

1. **Liquids and surfaces** (pour, splash, wet glass, shoreline, cloth): zero today.
2. **Growth and transformation** (bloom, crack, freeze over, knit, tessellate): two effects today.
3. **Collective motion** (flocks, crowds, murmurations): zero today.
4. **Optics** (caustics, refraction, distortion, lensing): drawn approximations only.
5. **Camera and composition** (pan, focus pull, edge frames, screen split): shake only.
6. **Rhythm as identity** (beat-synced, pulsed, builds): one dominant curve today.
7. **Light-Mode-native design**, instead of a dark veil laid over white.
8. **Palette range**: greens, teals, earth tones, deep blues.

The [roadmap](HALO_EFFECT_ROADMAP_120_200.md) turns the 25 remaining `seasons` slots into one effect per capability above, and proposes design passes for the weakest Wave B effects.

## 6. Recommended next actions (in order)

1. **On-screen hitch run** (`XCTHitchMetric`, test account) for the 8 effects above 8 ms on the iPhone 16, and a **soft-fill budget** in the recipe validator. (Offscreen device numbers are done: §1.1 of the Scalability Plan.)
2. **Check `thunderstorm`/`stormy`** for the disc artefact on device.
3. **Adopt the guidelines**: add Gate C (structural) to every PR, and Gate B (temporal census) to the opt-in census; use the PR checklist from Wave C on.
4. **Schema v2 groundwork**: `schema` field, named shapes (legacy `trail` mapped, goldens unchanged), timeline/beats, the five missing motions.
5. **Design passes on Wave B R2 effects** (`study_buddy`, `magic_mirror`, `jackpot`, `golden_ticket`, `promotion`, `proud_of_you`, `chocolate_box`, `in_the_zone`).
6. **Build the first module (Shape & Growth or Field & Flow) with bake-at-build tracks**, proving determinism and Web portability on one effect before scaling.
7. **Ship Wave C in sub-waves C1–C4** as the modules land; accept a later 200 rather than 25 more halo effects.

## 7. Acceptance criteria

| Criterion (from the brief) | Status | Where |
|---|---|---|
| All 119 existing effects inventoried | Done, plus the 56 newer ones | Catalogue §2–3 |
| Visual diversity and repetition risks evaluated | Done, from renders and census | Similarity Report §1–3 |
| Implementation patterns classified | Done: families, kinds, motions, materials, layers, tiers | Catalogue §1.3, Recipe §3 |
| Recipe suitability assessed individually | Done for all 128 hand-written effects (Wave B already recipes) | Recipe §3 |
| Multi-engine recommendations documented | Done | Multi-Engine |
| Diversity governance established | Done | Guidelines |
| Remaining effects have a justified roadmap | Done for the remaining 25 (the other 56 already exist and have design-pass items) | Roadmap |
| Credible path to 500+ | Done | Scalability Plan |

### Not verified (explicitly)

- On-screen frame pacing and hitches, memory and battery on device (offscreen raster cost on iPhone 16 *is* measured).
- Audio and haptic quality (only their schedules were read).
- Whether the `thunderstorm`/`stormy` discs are bugs.
- In-between-frame motion quality (4 frames per effect were inspected, not video).
- Light Mode was spot-checked on 30 effects, not all 175.
