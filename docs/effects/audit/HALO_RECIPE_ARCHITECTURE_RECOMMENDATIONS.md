# Halo Effects — Recipe Architecture Recommendations

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08. Baseline `41bf96de`.

Labels: **[V]** verified in source; **[O]** observation; **[R]** recommendation.

## 1. The current recipe format [V]

`Engine/EffectRecipe.swift` (391 lines) interprets `Resources/EffectRecipes.json` (47 recipes, 19,241 lines). A recipe is:

```
{ id, space, text, glyphs?, backdrop?, vignettes?, flashes?, shakes?,
  layers: [ { kind, layer, count, colors, x/y | at, vx/vy | speed/angle, delay, life, size,
              trail?, spin?, flip?, sway?, gravity?, drag?, wave?, glide?, orbit?, spring?,
              beam reach/lit?, stroke points?, material? … } ],
  cues, motifs?, haptics }
```

Strengths worth keeping:

- **Determinism contract.** 20 random draws per particle in a fixed order, used or not (`EffectStage.sample`). A Web interpreter that keeps the order reproduces iOS.
- **Self-validation.** `problems` rejects unknown names and kind-on-wrong-layer; `EffectRecipeTests` fails on any.
- **Platform-neutral units.** Positions as screen fractions, sizes in design points, times in seconds.

Limits found:

| # | Limit | Consequence observed |
|---|---|---|
| L1 | **No schema version** | A future field whose meaning changes can't be detected by an older interpreter or by the Web port |
| L2 | **Flat particle layers only.** No timeline, acts, beats or labels | Wave B rhythm: 70% swell-release ([Similarity §3.2](HALO_VISUAL_SIMILARITY_REPORT.md)) |
| L3 | **Motion subset**: ballistic, wave, glide, orbit, spring. Missing homing, bezier, bounce, figureEight, gust | 46 of the original 119 can't be expressed (tier B below) |
| L4 | **No named shapes.** Drawn sub-shapes are reachable only through a numeric `trail` on the right kind | Wave B used emoji glyphs in all 47 recipes |
| L5 | **No composition or reuse.** No fragments, no inheritance, no parameters | ≈ 410 JSON lines per effect; repetition is copy-paste |
| L6 | **No generators.** Computed geometry (catenary garlands, frost dendrites, ECG trace, lemniscate, arcs) must be pre-baked into `points` by hand | Effects whose identity is a shape can't be authored as recipes |
| L7 | **Text style borrowed by ID** (`text: "<existing effect>"`) | New visual languages inherit old message styling |
| L8 | **No module blocks** for capabilities that don't exist yet (fields, growth, post passes) | — |

## 2. Three tiers

| Tier | Definition | Authoring | Web cost |
|---|---|---|---|
| **A. Standard recipe** | Composes existing capabilities: kinds, shapes, motions, materials, washes, cues | JSON (schema v2) | Free once the interpreter is ported |
| **B. Advanced recipe** | Needs one of: generators, timeline/acts, fragments, extra motions, or a capability module (field, growth, environment, light) | JSON + module blocks | Free once the interpreter *and the modules it names* are ported |
| **C. Native extension** | Headline effects whose quality depends on bespoke engine code, measured cost, or a GPU pass | Swift (+ Metal), with a TypeScript twin | Hand port; must leave a reusable module behind |

[R] Do not force everything into JSON: tier C exists so a headline effect can push the engine forward. The rule is that tier-C work lands as a **module** that later tier-B recipes can use, never as one-off code inside a choreography.

## 3. Per-effect assessment (128 hand-written effects)

Method [V]: for each choreography, the audit checked (a) which `Particle.Motion` cases its script uses, from the harness, and (b) whether its source computes path geometry (`append(CGPoint…)`, point `map`s, `stride` loops feeding `points`). Tier A = neither; tier B = either; tier C = a named headline/perf reason. Wave B's 47 are recipes already.

Totals for the original 119: **A 62 · B 46 · C 11**. Wave A (9): A 7 · B 1 · C 1.

[O] 62 of the original 119 could be migrated to today's format without new fields, and 108 of 119 once schema v2 lands. Migration is **optional** (see §6): it pays off mainly by deleting the TypeScript twin at the Web port.

| # | Effect | Tier | Rationale (from source) | Choreography lines |
|---|---|---|---|---:|
| 0 | `fireworks` | C | highest particle count (686); shell library is reusable | 28 |
| 1 | `firecrackers` | A | expressible with today's recipe fields | 42 |
| 2 | `celebration` | A | expressible with today's recipe fields | 52 |
| 3 | `balloons` | A | expressible with today's recipe fields | 34 |
| 4 | `sparkles` | B | procedural path geometry | 40 |
| 5 | `heart` | A | expressible with today's recipe fields | 45 |
| 6 | `heart_rain` | A | expressible with today's recipe fields | 40 |
| 7 | `hug` | B | procedural path geometry | 69 |
| 8 | `star_shower` | A | expressible with today's recipe fields | 59 |
| 9 | `cherry_blossom` | B | procedural path geometry | 42 |
| 10 | `snow` | B | motions: gust | 58 |
| 11 | `champagne` | A | expressible with today's recipe fields | 55 |
| 12 | `golden_rain` | A | expressible with today's recipe fields | 42 |
| 13 | `victory` | A | expressible with today's recipe fields | 50 |
| 14 | `heartbeat` | B | procedural path geometry | 40 |
| 15 | `rose_petals` | A | expressible with today's recipe fields | 35 |
| 16 | `love_bubbles` | A | expressible with today's recipe fields | 44 |
| 17 | `lol` | B | motions: bounce | 41 |
| 18 | `boom` | A | expressible with today's recipe fields | 47 |
| 19 | `slap` | B | procedural path geometry | 52 |
| 20 | `sunshine` | A | expressible with today's recipe fields | 37 |
| 21 | `rain` | A | expressible with today's recipe fields | 31 |
| 22 | `good_night` | A | expressible with today's recipe fields | 32 |
| 23 | `fired_up` | C | combustion flame wall; heat shimmer post pass | 62 |
| 24 | `mind_blown` | A | expressible with today's recipe fields | 51 |
| 25 | `autumn_leaves` | A | expressible with today's recipe fields | 28 |
| 26 | `butterflies` | B | motions: bezier, figureEight | 52 |
| 27 | `fireflies` | B | motions: figureEight | 25 |
| 28 | `lightning` | A | expressible with today's recipe fields | 47 |
| 29 | `aurora` | C | heaviest measured (Web p95 15.7–17.3 ms); curtain shading is a shader candidate | 39 |
| 30 | `high_five` | B | procedural path geometry | 42 |
| 31 | `thank_you` | A | expressible with today's recipe fields | 32 |
| 32 | `you_got_this` | A | expressible with today's recipe fields | 37 |
| 33 | `birthday_cake` | A | expressible with today's recipe fields | 62 |
| 34 | `sky_lanterns` | A | expressible with today's recipe fields | 45 |
| 35 | `red_envelopes` | A | expressible with today's recipe fields | 55 |
| 36 | `disco_ball` | A | expressible with today's recipe fields | 45 |
| 37 | `flying_kisses` | B | motions: bezier | 45 |
| 38 | `love_letter` | B | procedural path geometry | 53 |
| 39 | `ring_sparkle` | A | expressible with today's recipe fields | 49 |
| 40 | `ghost_boo` | B | motions: bezier | 49 |
| 41 | `popcorn_pop` | B | motions: bounce | 46 |
| 42 | `make_it_rain` | A | expressible with today's recipe fields | 50 |
| 43 | `silly_honk` | B | motions: bounce; procedural path geometry | 47 |
| 44 | `freeze` | C | dendritic frost growth (Shape & Growth module) | 71 |
| 45 | `wind_gust` | B | procedural path geometry | 52 |
| 46 | `rainbow` | B | procedural path geometry | 43 |
| 47 | `cozy_steam` | B | procedural path geometry | 46 |
| 48 | `sleepy_zzz` | A | expressible with today's recipe fields | 36 |
| 49 | `steam_puff` | A | expressible with today's recipe fields | 38 |
| 50 | `ocean_wave` | C | needs a height-field/wave module to go beyond layered ribbons | 46 |
| 51 | `dandelion_wishes` | B | motions: bezier | 30 |
| 52 | `lucky_clovers` | A | expressible with today's recipe fields | 36 |
| 53 | `spooky_bats` | B | motions: bezier | 42 |
| 54 | `holiday_lights` | A | expressible with today's recipe fields | 51 |
| 55 | `crystal_aura` | B | procedural path geometry | 53 |
| 56 | `magic_wand` | B | motions: bezier | 56 |
| 57 | `ufo_beam` | A | expressible with today's recipe fields | 56 |
| 58 | `comet` | B | procedural path geometry | 45 |
| 59 | `standing_ovation` | A | expressible with today's recipe fields | 44 |
| 60 | `flower_bouquet` | A | expressible with today's recipe fields | 39 |
| 61 | `get_well_soon` | A | expressible with today's recipe fields | 34 |
| 62 | `graduation_caps` | B | procedural path geometry | 52 |
| 63 | `cheers` | A | expressible with today's recipe fields | 54 |
| 64 | `pinata` | B | motions: bounce | 49 |
| 65 | `diwali_lamps` | A | expressible with today's recipe fields | 43 |
| 66 | `full_moon` | A | expressible with today's recipe fields | 33 |
| 67 | `cupid_arrow` | B | motions: bezier; procedural path geometry | 56 |
| 68 | `blush` | A | expressible with today's recipe fields | 35 |
| 69 | `red_thread` | B | motions: homing; procedural path geometry | 49 |
| 70 | `slow_dance` | B | motions: figureEight | 44 |
| 71 | `mic_drop` | B | motions: bounce | 40 |
| 72 | `chefs_kiss` | A | expressible with today's recipe fields | 46 |
| 73 | `ninja_vanish` | A | expressible with today's recipe fields | 57 |
| 74 | `red_alert` | A | expressible with today's recipe fields | 39 |
| 75 | `music_vibe` | B | procedural path geometry | 51 |
| 76 | `zen_lotus` | A | expressible with today's recipe fields | 31 |
| 77 | `recharge` | B | motions: homing | 44 |
| 78 | `sunset_glow` | A | expressible with today's recipe fields | 42 |
| 79 | `jellyfish` | A | expressible with today's recipe fields | 47 |
| 80 | `tropical_bloom` | A | expressible with today's recipe fields | 42 |
| 81 | `spring_sprout` | A | expressible with today's recipe fields | 49 |
| 82 | `volcano` | C | combustion, billow rejected for cost; heat/ash field | 64 |
| 83 | `portal` | B | procedural path geometry | 54 |
| 84 | `phoenix` | B | procedural path geometry | 73 |
| 85 | `time_warp` | B | procedural path geometry | 56 |
| 86 | `glitch_rain` | C | scanline/RGB-split post pass | 46 |
| 87 | `fist_bump` | B | motions: homing | 45 |
| 88 | `rocket_launch` | B | motions: bezier; procedural path geometry | 70 |
| 89 | `warm_bowl` | B | procedural path geometry | 47 |
| 90 | `gold_star` | A | expressible with today's recipe fields | 38 |
| 91 | `wedding_bells` | A | expressible with today's recipe fields | 41 |
| 92 | `ribbon_cut` | B | procedural path geometry | 44 |
| 93 | `pizza_party` | B | motions: bounce | 34 |
| 94 | `crown_royalty` | A | expressible with today's recipe fields | 45 |
| 95 | `love_lock` | A | expressible with today's recipe fields | 49 |
| 96 | `cuddle_bear` | A | expressible with today's recipe fields | 34 |
| 97 | `starry_kiss` | B | motions: bezier; procedural path geometry | 61 |
| 98 | `forever_infinity` | B | motions: figureEight; procedural path geometry | 43 |
| 99 | `drumroll` | A | expressible with today's recipe fields | 37 |
| 100 | `level_up` | A | expressible with today's recipe fields | 47 |
| 101 | `facepalm` | A | expressible with today's recipe fields | 37 |
| 102 | `duck_parade` | A | expressible with today's recipe fields | 32 |
| 103 | `brain_freeze` | B | procedural path geometry | 46 |
| 104 | `spotlight` | A | expressible with today's recipe fields | 39 |
| 105 | `bubble_tea` | A | expressible with today's recipe fields | 39 |
| 106 | `campfire` | C | combustion + billow + ember stack; perf-sensitive | 66 |
| 107 | `solar_eclipse` | C | corona/diamond-ring optics | 38 |
| 108 | `sakura_night` | A | expressible with today's recipe fields | 36 |
| 109 | `coral_reef` | A | expressible with today's recipe fields | 40 |
| 110 | `alpine_gust` | B | procedural path geometry | 43 |
| 111 | `dragon_flight` | B | motions: bezier; procedural path geometry | 60 |
| 112 | `prism_beam` | C | refraction/dispersion optics module | 54 |
| 113 | `spellbook` | B | procedural path geometry | 50 |
| 114 | `black_hole` | C | gravitational-lens distortion is a post-pass candidate | 59 |
| 115 | `shield_up` | A | expressible with today's recipe fields | 46 |
| 116 | `housewarming` | A | expressible with today's recipe fields | 38 |
| 117 | `first_place` | A | expressible with today's recipe fields | 52 |
| 118 | `new_journey` | B | procedural path geometry | 49 |
| 119 | `blow_candles` | A | expressible with today's recipe fields | 68 |
| 120 | `baby_arrival` | A | expressible with today's recipe fields | 48 |
| 121 | `paper_cranes` | A | expressible with today's recipe fields | 34 |
| 122 | `sun_after_rain` | A | expressible with today's recipe fields | 53 |
| 123 | `morning_fog` | A | expressible with today's recipe fields | 43 |
| 124 | `genie_lamp` | B | procedural path geometry | 73 |
| 125 | `lighthouse` | C | beam-lit dust + light cones (Light module) | 68 |
| 126 | `umbrella` | A | expressible with today's recipe fields | 50 |
| 127 | `puzzle_piece` | A | expressible with today's recipe fields | 43 |

## 4. Schema v2 proposal [R]

Backward compatible: every v1 recipe is a valid v2 recipe with `schema: 1` and produces bit-identical scripts.

```jsonc
{
  "schema": 2,
  "id": "kite_festival",
  "seed": { "draws": "v2" },                 // v1 = 20 draws/particle; v2 appends new draws AFTER the 20
  "timeline": {                              // L2
    "acts": [ { "name": "gust", "at": 0.0, "for": 1.2 },
              { "name": "climb", "at": 1.2, "for": 2.4 },
              { "name": "settle", "at": 3.6, "for": 1.2 } ],
    "beats": [ { "name": "lift", "at": 1.25 } ]
  },
  "use": [ { "fragment": "sky/hazy_day", "with": { "sun": [0.8, 0.12] } } ],   // L5
  "layers": [
    { "shape": "kite", "layer": "front", "count": 7,              // L4 named shape
      "act": "climb",                                               // delays relative to the act
      "motion": { "bezier": { "c1": [0.3, 0.5], "c2": [0.6, 0.2], "to": [0.9, 0.15] } },   // L3
      "tail": { "generator": "ribbon", "segments": 8 } },           // L6
    { "module": "field", "type": "curlNoise", "strength": 40, "scale": 0.2,   // L8
      "affects": ["confetti"], "act": "gust" }
  ],
  "text": { "style": "ribbonScript" },                               // L7
  "cues": [ { "beat": "lift", "kind": "swoosh", "x": 0.5 } ],       // cue bound to a beat, not seconds
  "haptics": [ { "beat": "lift", "kind": "swell", "intensity": 0.4 } ]
}
```

Rules:

1. **Versioned.** `schema` is required from v2; interpreters refuse unknown majors. Modules carry their own `schemaVersion` ([Multi-Engine §2.4](HALO_MULTI_ENGINE_ARCHITECTURE.md)).
2. **Seeds.** v1 draw order is frozen. v2 features draw *after* the 20 v1 draws, so adding a v2 field never shifts a v1 particle. Modules draw from a **sub-stream** seeded from `(seed, layer index)`, so a module change can't shift unrelated layers.
3. **Behaviour, not parameters.** Fragments and generators express *what happens* (a gust, a ribbon tail, a sky); numbers tune them. A recipe that is only numbers on a v1 layer should be the exception.
4. **Composition.** `use` merges fragments in order; later keys win; fragments can't use fragments more than 2 deep (review-ability).
5. **Validation grows with the schema.** `problems` checks: act/beat names resolve, shapes exist in the `ShapeRegistry`, module blocks validate against their module, `EffectCost` within budget.
6. **Platform independence.** No Swift- or Canvas-specific names in the schema; shapes, generators and modules are names both platforms register.

## 5. Native extensions [R]

- Live in `Engine/Modules/<Name>/` (Swift) and `web/src/features/effects/modules/<name>/` (TS), each with one golden fixture shared by both test suites.
- Expose recipe blocks; never referenced by effect ID.
- Declare `webFallback`: `exact` (bit parity), `baked` (iOS exports tracks; Web plays them) or `approximate` (post passes; parity gate excluded or loosened).
- Metal is allowed only for post passes and materials (Light & Surface module), never for per-effect logic.

## 6. Migration policy [R]

| Group | Action | When |
|---|---|---|
| New effects | Tier A/B recipes by default; tier C needs an architecture note naming the module it adds | From Wave C (`seasons`) |
| Wave B (47 recipes) | Add `schema: 1`; no other change | Before 200 |
| Original tier A (62) | Leave in Swift until the Web port; then migrate to recipes *instead of* hand-porting the TS twin, gated by the census/timeline/review check below | At Web port |
| Original tier B (46) | Same, after schema v2 adds the missing motions/generators | At Web port |
| Tier C (12 incl. Wave A) | Keep native; extract their reusable parts into modules as those modules are built | Ongoing |

Effect IDs and validated looks never change in a migration. A recipe draws random numbers in a different order from its Swift choreography, so a migrated effect **cannot** reproduce the old golden hash; instead it must (a) correlate ≥ 0.98 with the original in the rendered census, Dark and Light (a proposed threshold: calibrate it on the first five migrations, since two random draws of the same design never correlate at 1.0), (b) match its cue and haptic timeline exactly, and (c) pass a side-by-side human review. It then gets a new golden. Consequence to accept: for one release, an older iOS client and a newer one can place particles differently for the same seed. That is invisible to users (each device plays its own show) and only matters for iOS/Web parity, which is measured after the port anyway.
