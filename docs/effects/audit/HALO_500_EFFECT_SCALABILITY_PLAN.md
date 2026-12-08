# Halo Effects — Scalability Plan (175 → 200 → 500+)

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08. Baseline `41bf96de`.

Labels: **[V]** verified in source or measured; **[O]** observation; **[R]** recommendation.

## 1. Where the platform stands

| Fact | Value | Source |
|---|---|---|
| Effects on iOS | 175 (119 original + 9 Wave A Swift + 47 Wave B recipes) | `EffectRegistry.ids` [V] |
| Effects on Web | 119, frozen until iOS reaches 500 | `web/src/domain/interactive/effect.ts`, expansion plan §0 [V] |
| Hand-written choreography | 128 functions, ~7,000 lines Swift; Web twin ~12,500 lines TS for 119 | `Library/**`, `web/src/features/effects/library/**` [V] |
| Recipe effects | 47, 19,241 lines of JSON (≈ 410 lines per effect) | `Resources/EffectRecipes.json` [V] |
| Engine core | ~4,800 lines Swift; Web twin ~6,900 lines TS | [V] |
| Frame budget evidence | Web headless only, 14 effects; iOS device **PENDING** | [perf report](../advanced/HALO_ADVANCED_EFFECTS_PERFORMANCE_REPORT.md) [V] |
| Census | opt-in iOS test, 175×175 matrix, both themes | `EffectSimilarityCensusTests` [V] |

## 2. Strengths to keep [O]

1. **One pure script model.** Picture, audio and haptics read one `EffectScript`; nothing drifts out of sync. This is the right foundation and should not be replaced.
2. **Determinism by construction.** Seeded `SplitMix`, documented draw order (20 per recipe particle), scrubbable frames.
3. **Self-validating recipes.** `EffectRecipe.problems` refuses unknown names and kind/layer mismatches; a typo fails a test instead of shipping an empty layer.
4. **Sensory guard rails in tests.** Flash cap, calm-effect checks, Low Power thinning that keeps timing.
5. **Evidence culture.** Contact-sheet renders and a rendered similarity census exist and are wired into the workflow.

## 3. Technical debt and risks

| # | Debt / risk | Evidence | Impact at 500 |
|---|---|---|---|
| T1 | Shape vocabulary hidden in `trail` integers (confetti 15 shapes, orb 7, butterfly 4) | `EffectRenderer.swift:538, 815, 1196` [V] | Recipes can't name shapes; Web port must copy magic numbers |
| T2 | Duplicate implementations: every hand-written effect exists twice (Swift + TS) | 7k + 12.5k lines [V]; past drift fix `192bd504` (disco_ball draw order) [V] | 2× authoring and review cost for every non-recipe effect; drift bugs |
| T3 | Recipe format is a flat particle list: no version field, no timeline, no reuse/inheritance; motion subset only (no homing, bezier, bounce, figureEight, gust) | `EffectRecipe.swift` [V] | Recipes either become huge (≈ 410 lines each) or all look alike |
| T4 | Only simulation model is closed-form independent particles | `EffectScript.Particle.position` [V] | Perceptual convergence (see Similarity Report) |
| T5 | Census averages time away; Light gate 0.989 | test source [V] | Motion-only duplicates pass |
| T6 | No device performance numbers | perf report [V] | Unknown headroom; `aurora` is already near 16.7 ms on Web |
| T7 | `EffectRenderer.swift` 1,584 lines, all kinds in one file | [V] | Merge conflicts, review fatigue |
| T8 | Localisation: 3 strings × each effect × each language | expansion plan §5.6 [V] | ~1,500 strings per language at 500 |
| T9 | Picker is a grid of 7–8 categories | expansion plan §5.4 [V] | 500 items are not browsable |
| T10 | Emoji uniqueness rule becomes infeasible near 500 | expansion plan §5.5 [V] | Blocks catalogue growth |
| T11 | Text formation borrows a profile from an existing effect (`text` field), 51 profiles | `EffectRecipe.text`, `EffectTextFormation.profile` [V] | New visual languages inherit old message styling |

## 4. Recommendations by milestone

Ordering principle: incremental, golden-protected refactors; no effect ID, show or validated look changes.

### 4.1 Required before 150 effects — **already passed (175)**

The catalogue crossed 150 in Wave B without these. They are now overdue and are folded into §4.2 as first items:

- Physical-device p95 for the heaviest 10 effects (by alive-count peak in the [catalogue](HALO_EFFECT_CATALOG_119.md)) — T6.
- Diversity guidelines applied retroactively to Wave B (see [Similarity Report §3](HALO_VISUAL_SIMILARITY_REPORT.md)).

### 4.2 Required before 200 effects (i.e. before the 25 `seasons` effects ship)

| # | Change | Fixes | Size | Safety net |
|---|---|---|---|---|
| 1 | Device perf run (real iPhone) for top-10 heaviest + all of Wave B; record in perf report | T6 | S | — |
| 2 | Named `Shape` enum; map legacy `(kind, trail)` → shape in the builder | T1 | M | All goldens unchanged |
| 3 | Recipe `schema: 1` field, required; interpreter rejects unknown versions | T3 | S | Recipe tests |
| 4 | Recipe gains the five missing motions (homing, bezier, bounce, figureEight, gust) and named shapes | T3 | M | Draw-order contract: new fields consume *new* draws appended after the 20, keeping old recipes bit-identical |
| 5 | Census Gate B (temporal) and Gate C (structural) from the [guidelines](HALO_EFFECT_DIVERSITY_GUIDELINES.md) | T5 | M | Re-run on 175; record baseline |
| 6 | Act on Wave B findings: redesign the R2 cases listed in the Similarity Report before adding `seasons` | — | M | Census |
| 7 | Split `EffectRenderer.swift` by shape family | T7 | S | Goldens |

### 4.3 Recommended for 200 → 500

| # | Change | Why |
|---|---|---|
| 1 | Timeline/acts in the script model and recipes (`acts`, `beats`, labelled cue binding) | Rhythm becomes authorable and checkable (D6); shrinks recipes |
| 2 | Recipe composition: `use: "<fragment>"` with overrides; a library of fragments (rain sheet, confetti cannon, sunrise backdrop, firework shell) | Cuts ~410 lines/effect; variation lives in what's composed, not in copied numbers |
| 3 | Baked-simulation track playback (Multi-Engine §2.2) | Unlocks fluid, flocking, growth, accumulation without losing determinism |
| 4 | Modules in order of diversity payoff: **Field & Flow** → **Shape & Growth** → **Environment** → **Light & Surface** | Each adds a column that today has zero effects |
| 5 | Variant field on the wire (palette/intensity presets, ≤ 5 per effect, not counted) | Gives users colour variations without catalogue inflation |
| 6 | Catalogue shape 10 × 50 and picker search, recents, seasonal surfacing | T9 |
| 7 | Emoji rule relaxed as in expansion plan §5.5 | T10 |
| 8 | Text formation decoupled from "borrow an existing effect": recipes declare a text style block | T11 |
| 9 | CI sharding: census and goldens per wave; structural gate on every PR, rendered gates nightly | CI time grows linearly |
| 10 | Translation budget per wave | T8 |

### 4.4 Required before the Web implementation

| # | Change | Why |
|---|---|---|
| 1 | Freeze recipe schema version and publish a schema JSON + conformance corpus (recipe → expected per-particle hash at seed 7) | A TS interpreter can be proven correct against iOS without screenshots |
| 2 | Each module ships a TS twin with a shared golden fixture (`effectAdvanced.ts` is the precedent) | Parity |
| 3 | Baked-simulation modules: fixed-step float order documented; fallback = iOS exports tracks as fixtures | Bit parity for non-closed-form maths |
| 4 | Post passes (Light & Surface) declare a Canvas-2D fallback; parity gate excludes post passes or uses a looser threshold for them | WebGL availability varies |
| 5 | Decide the fate of the 119 hand-written TS choreographies: keep as headline effects, or migrate the recipe-expressible ones (tier A in the catalogue) to recipes and delete TS code | T2 |
| 6 | Re-run census, perf and the full parity sweep on Web for all 500 | Expansion plan §5.8 |

## 5. Authoring economics at 500

Rough per-effect authoring artefacts today [V: counted from Wave A/B commits]: one catalogue line, label/summary/sentence strings ×  languages (Wave B: 940 xcstrings lines for 47 effects ≈ 20 per effect), a golden hash entry, a choreography (Swift ~50–70 lines) or recipe (~410 JSON lines).

[O] With fragments and timelines (§4.3 #1–2) a typical recipe should fall to ~60–120 lines, which is the difference between 325 more effects being reviewable or not. The authoring time saved should be reinvested in renders and human A/B review (Gate D), which are what actually protect diversity.

## 6. Target authoring mix at 500 [R]

| Tier | Share at 500 | What |
|---|---|---|
| A. Standard recipe | ~60% (~300) | Existing capabilities composed; fragments + timeline |
| B. Advanced recipe | ~30% (~150) | Uses one or more modules (field, growth, environment, light) |
| C. Native extension | ~10% (~50) | Headline effects; each must leave a reusable module or shape behind |

Every tier-C effect must produce a reusable capability (module, shape family, material or post pass) that later tier-A/B recipes can use. A native effect that leaves nothing reusable is the wrong kind of debt.
