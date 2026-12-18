# Halo Effects — Diversity Guidelines and Review Process

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08.

These rules govern every effect proposed after the baseline (`41bf96de`, 175 effects on iOS). They replace rule 3 ("Distinct identity") of the [expansion plan](../expansion/HALO_EFFECTS_EXPANSION_PLAN.md) with a broader gate; rules 1, 2 and 4–6 of that plan (emoji, ID, determinism, sensory, performance) stay as they are.

> Principle: **technical reuse is free; perceptual repetition is not.** An effect may reuse every module in the engine and still pass. It fails only if a viewer would describe it the same way as an existing effect.

## 1. The six identity dimensions

Every proposal is described, and every review scores, along the six dimensions from the audit. Each has a measurable proxy where the engine allows one.

| # | Dimension | Question for the reviewer | Measurable proxy (source) |
|---|---|---|---|
| D1 | Visual identity | What is the hero object, and could you draw it in one stroke? | Hero kind/shape; hero is a drawn shape or an emoji glyph (script) |
| D2 | Motion signature | What verb describes the motion? (fall, burst, orbit, sweep, grow, pour, flock, assemble…) | Motion-model mix; dominant velocity direction (audit harness `dir`) |
| D3 | Simulation model | What drives it: a path, a force, a field, growth, a state change? | Motion enum + module used |
| D4 | Composition | Where is the weight: centre hero, edge frame, full-field, horizon band, diagonal? | Spawn position mean/spread (`x`, `y` stats) |
| D5 | Colour language | Name the palette in three words and the backdrop. | Hue histogram (12 bins), grey share, backdrop opacity |
| D6 | Temporal rhythm | Draw the energy curve: build, peak, release, linger? | Alive-count curve over 20 samples; onset histogram; cue times |

## 2. Duplicate-risk classes

| Class | Definition | Outcome |
|---|---|---|
| **R0 Distinct** | Differs from its nearest neighbour in ≥ 4 of D1–D6 | Proceed |
| **R1 Sibling** | Differs in 3 dimensions; shares a recognisable family (e.g. two different weather systems) | Proceed if the rationale names the difference |
| **R2 Variant** | Differs in 2 dimensions, typically hero + colour | Needs a design change on D2, D3 or D6 before build, or merge into the existing effect as an intensity/theme variant |
| **R3 Re-skin** | Differs only in D1 hero glyph and/or D5 palette | Reject as a new effect. Offer as a *variant* of the existing one (see §6) |

D1 and D5 alone never move a proposal out of R3: swapping the emoji and the palette is precisely the parameter-variation trap.

## 3. Automated gates (CI)

### 3.1 Gate A: rendered census (exists, keep)

`EffectSimilarityCensusTests` (opt-in, `TEST_RUNNER_HALO_EFFECT_CENSUS=1`). Fingerprint: 8 frames averaged, 26×56 RGB, distance from theme background, Pearson correlation. Ceiling = the most alike pair among the original 119 (Dark 0.914 `cheers`↔`gold_star`; Light 0.989).

Known blind spots [V, from the test source]:

1. **Time is averaged away.** Eight frames are summed into one fingerprint, so a burst and a slow fall that cover the same pixels score alike, and two effects that use different pixels for the same motion score different.
2. **Light Mode gate is too weak.** A 0.989 ceiling admits almost anything.
3. **Ceilings are relative.** If the original catalogue already contains near-duplicates, the ceiling inherits them.

### 3.2 Gate B: temporal fingerprint [R]

Add a second, motion-aware fingerprint to the census:

- 16 frames, each 13×28, *not* averaged; plus the per-frame difference images (motion energy).
- Compare by mean per-frame correlation after allowing a ±2-frame time shift.
- Ceiling: the 99th percentile of the original 119's pairwise scores, not the max (so one historic near-duplicate does not set the bar).

### 3.3 Gate C: structural fingerprint [R]

A vector from the script itself (no rendering; runs in milliseconds): counts per kind/shape, motion mix, material mix, layer mix, hue histogram, spawn position stats, dominant direction, alive-count curve, cue kinds. The audit harness that produced the [catalogue](HALO_EFFECT_CATALOG_119.md) computes exactly this. Use it to *flag* (not fail) any proposal whose nearest structural neighbour is closer than the 95th percentile of original pairs, and print that neighbour in the PR.

### 3.4 Gate D: human A/B [R]

Automated gates catch re-skins; they cannot judge charm. For each wave:

1. Render the proposal and its two nearest neighbours (by Gate B) side by side at 4 times, Dark and Light (`EffectRenderEvidenceTests` already does this given `HALO_EFFECT_RENDER_EFFECTS`).
2. A reviewer who did not author it writes one sentence describing each. If the sentences match, the proposal is R2 or worse.

## 4. Review checklist (per proposal)

Copy into the PR description.

```
Effect: <id>  Emoji: <e>  Category: <c>
Nearest by Gate B: <id> (<score>)   Nearest by Gate C: <id> (<score>)

D1 Hero:        <drawn shape | emoji> — <one line>
D2 Motion verb: <verb>                  differs from nearest? y/n
D3 Driver:      <path | force | field | growth | state>   module(s): <…>
D4 Composition: <centre | edge | field | band | diagonal>
D5 Palette:     <3 words>, backdrop <none | veil colour>
D6 Rhythm:      <build/peak/release shape>; peak at <s>

Concept originality      1–5
Visual distinction       1–5
Motion uniqueness        1–5
Simulation novelty       1–5  (reuse is fine; score what it *adds*)
Composition novelty      1–5
Artistic quality         1–5  (from renders, both themes)
Technical feasibility    tier A recipe | B advanced recipe | C native
Performance impact       EffectCost: particles / tracks / post passes; p95 if measured, else "unmeasured"
Risk class               R0 | R1 | R2 | R3
```

Pass: R0 or R1, artistic quality ≥ 3, no 1s anywhere, all objective gates green.

## 5. Catalogue-level balance rules

Per-effect gates cannot stop slow drift. Check these at each wave boundary with the structural fingerprint:

1. **Hero mix.** At most 40% of effects in a wave may use an emoji glyph as their hero. (Wave B: see [Similarity Report §3](HALO_VISUAL_SIMILARITY_REPORT.md) — the recipe wave leans heavily on glyph heroes.)
2. **Motion mix.** No single motion model may drive more than 60% of a wave's particles (ballistic currently dominates).
3. **Composition mix.** Each wave includes at least two effects whose weight is not centre-screen.
4. **Rhythm mix.** Each wave includes at least one sustained/ambient effect, one build-and-release, one rhythmic/repeating and one single-impact effect.
5. **New capability per wave.** Each wave of ≥ 20 effects must introduce at least one capability not used before (a new module, shape family, or motion). This is the mechanism that keeps the platform growing rather than permuting.

## 6. Variations are allowed, but they are not new effects

Useful artistic variation (a pink snowfall for a birthday, a gold-only fireworks) should exist without inflating the catalogue or the review load. [R] Add a `variant` field on the wire (`express.effect` root) that selects a palette/intensity preset of an existing effect, degrading to the base effect in older clients (consistent with AGENTS.md invariant 4). Variants:

- skip Gates B–D,
- are not counted toward 200/500,
- are capped at 5 per effect.

## 7. What these rules deliberately do not do

- They do not forbid two effects from sharing an engine module, a material or a motion.
- They do not impose category quotas; balance is enforced on D1–D6 mix, not on themes.
- They do not use names, emoji or descriptions as evidence of similarity. Only renders and scripts count.
